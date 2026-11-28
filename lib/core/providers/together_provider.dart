import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../content/question_catalog.dart';
import '../models/daily_question.dart';
import '../models/model_json.dart';
import '../services/analytics_service.dart';
import '../services/couple_data_store.dart';
import '../services/local_store.dart';
import '../services/synced_list.dart';
import 'couple_bound_provider.dart';

/// Question catalog, the current user's answers and the partner's answers.
///
/// Answers live in `answers`, `quiz` and `whoMore` documents of the couple
/// space, one field per partner uid, so each side sees the other's answer.
class TogetherProvider extends ChangeNotifier with CoupleBoundProvider {
  static const _stateKey = '${LocalStore.keyPrefix}together_state';

  static List<Map<String, String>> get _dailyCatalog => QuestionCatalog.daily;
  static Iterable<QuizQuestion> get _quizCatalog => QuestionCatalog.quizPacks.expand((p) => p.items);
  static Iterable<WhoMoreQuestion> get _whoMoreCatalog => QuestionCatalog.whoMorePacks.expand((p) => p.items);

  TogetherProvider({CoupleDataStore? store})
      : dataStore = store ?? FirestoreCoupleDataStore.instance {
    _watchlist = SyncedList(
      collection: 'watchlist',
      fromJson: WatchlistItemJson.fromJson,
      toJson: (w) => w.toJson(),
      idOf: (w) => w.id,
      onChanged: notifyListeners,
    );
    _rebuild();
    ready = _load();
  }

  @override
  final CoupleDataStore dataStore;
  @override
  late final Future<void> ready;

  late final SyncedList<WatchlistItem> _watchlist;

  late DailyQuestion _todaysQuestion;
  final List<QuizQuestion> _coupleQuiz = [];
  final List<WhoMoreQuestion> _whoMoreList = [];

  // The current user's answers (persisted locally and mirrored remotely).
  final Map<String, String> _dailyAnswers = {}; // "dq_id@yyyy-mm-dd" -> answer
  final Map<String, int> _quizAnswers = {};
  final Map<String, String> _whoMoreVotes = {}; // 'me' | 'partner' from my point of view

  // Partner answers from the couple space.
  final Map<String, String> _partnerDaily = {};
  final Map<String, int> _partnerQuiz = {};
  final Map<String, String> _partnerWhoMore = {}; // from the partner's point of view

  // UTC day ('yyyy-mm-dd') each quiz / who-more question was last answered by
  // either partner, from the `day_<uid>` fields of the answer documents.
  final Map<String, String> _quizDays = {};
  final Map<String, String> _whoMoreDays = {};

  // Daily question chosen for each UTC day ('yyyy-mm-dd' -> question id),
  // shared in the `dailyPicks` collection so both phones show the same
  // question even if their catalogs (app versions) differ.
  static const picksCollection = 'dailyPicks';
  final Map<String, String> _dailyPicks = {};
  bool _picksLoaded = false;

  final List<StreamSubscription> _answerSubs = [];
  bool _isLoaded = false;

  @override
  Iterable<SyncedList> get syncedLists => [_watchlist];

  /// Today's question. Both partners get the same question at the same
  /// moment: the day is counted in UTC, whatever their time zones are.
  DailyQuestion get todaysQuestion {
    if (!DateUtils.isSameDay(_todaysQuestion.date, _utcToday())) {
      _rebuild();
      _ensureTodaysPick();
    }
    return _todaysQuestion;
  }

  static DateTime _utcToday() {
    final now = DateTime.now().toUtc();
    return DateTime.utc(now.year, now.month, now.day);
  }

  /// Answered questions of the last [days] days, newest first (today excluded).
  List<DailyQuestion> archive(int days) {
    final today = _utcToday();
    return [
      for (var i = 1; i <= days; i++) _questionFor(today.subtract(Duration(days: i))),
    ].where((q) => q.isMyAnswered || q.isPartnerAnswered).toList();
  }
  /// Days in a row (UTC) on which both partners answered the daily question.
  /// Today counts once both answered; until then the streak up to yesterday
  /// is kept, so it only breaks after a day nobody finished.
  int get answerStreak {
    String day(String key) => key.substring(key.indexOf('@') + 1);
    final both = _dailyAnswers.keys.map(day).toSet().intersection(_partnerDaily.keys.map(day).toSet());
    var d = _utcToday();
    if (!both.contains(_dayKey(d))) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (both.contains(_dayKey(d))) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  List<WatchlistItem> get watchlist => _watchlist.items;
  List<QuizQuestion> get coupleQuiz => List.unmodifiable(_coupleQuiz);
  List<WhoMoreQuestion> get whoMoreList => List.unmodifiable(_whoMoreList);

  List<QuestionPack<QuizQuestion>> get quizPacks => QuestionCatalog.quizPacks;
  List<QuestionPack<WhoMoreQuestion>> get whoMorePacks => QuestionCatalog.whoMorePacks;

  /// Questions of quiz pack [packId] with both partners' answers.
  List<QuizQuestion> quizIn(String packId) {
    final ids = quizPacks.firstWhere((p) => p.id == packId).items.map((q) => q.id).toSet();
    return _coupleQuiz.where((q) => ids.contains(q.id)).toList();
  }

  /// "Who is more" questions of pack [packId] with both partners' votes.
  List<WhoMoreQuestion> whoMoreIn(String packId) {
    final ids = whoMorePacks.firstWhere((p) => p.id == packId).items.map((q) => q.id).toSet();
    return _whoMoreList.where((q) => ids.contains(q.id)).toList();
  }
  bool get isLoaded => _isLoaded;

  // --- One question a day per game ---
  //
  // Each game shows one question a day, the same for both partners. It stays
  // (also on the next days) until both have answered; the day after that the
  // next one comes. Free couples get the starter pack, premium couples all
  // packs, mixed. Questions both answered move to the "completed" list.

  static String _utcDayKey() => _dayKey(_utcToday());

  /// Takes one question of every pack in turn: starter, deep, future, ...
  static List<T> _mixed<T>(List<QuestionPack<T>> packs) {
    final result = <T>[];
    final longest = packs.fold<int>(0, (m, p) => p.items.length > m ? p.items.length : m);
    for (var i = 0; i < longest; i++) {
      for (final pack in packs) {
        if (i < pack.items.length) result.add(pack.items[i]);
      }
    }
    return result;
  }

  List<String> _queueIds<T>(List<QuestionPack<T>> packs, String Function(T) idOf, {required bool premium}) {
    final allowed = premium ? packs : packs.where((p) => !p.isPremium).toList();
    return _mixed(allowed).map(idOf).toList();
  }

  T? _todays<T>(List<T> all, List<String> queue, bool Function(T) done, String Function(T) idOf, Map<String, String> days) {
    final byId = {for (final q in all) idOf(q): q};
    final today = _utcDayKey();
    // Finished today: it stays on screen (revealed) until tomorrow.
    for (final id in queue) {
      final q = byId[id];
      if (q != null && done(q) && days[id] == today) return q;
    }
    for (final id in queue) {
      final q = byId[id];
      if (q != null && !done(q)) return q;
    }
    return null;
  }

  /// Today's "How well do you know me?" question, or `null` when all done.
  QuizQuestion? todaysQuiz({required bool premium}) => _todays<QuizQuestion>(
        _coupleQuiz,
        _queueIds(quizPacks, (q) => q.id, premium: premium),
        (q) => q.isBothAnswered,
        (q) => q.id,
        _quizDays,
      );

  /// Today's "Who is more...?" question, or `null` when all done.
  WhoMoreQuestion? todaysWhoMore({required bool premium}) => _todays<WhoMoreQuestion>(
        _whoMoreList,
        _queueIds(whoMorePacks, (q) => q.id, premium: premium),
        (q) => q.isBothVoted,
        (q) => q.id,
        _whoMoreDays,
      );

  /// Questions both partners answered, newest first (today's excluded).
  List<QuizQuestion> completedQuiz({required bool premium}) {
    final today = todaysQuiz(premium: premium)?.id;
    return _completed(_coupleQuiz.where((q) => q.isBothAnswered && q.id != today), (q) => q.id, _quizDays);
  }

  List<WhoMoreQuestion> completedWhoMore({required bool premium}) {
    final today = todaysWhoMore(premium: premium)?.id;
    return _completed(_whoMoreList.where((q) => q.isBothVoted && q.id != today), (q) => q.id, _whoMoreDays);
  }

  static List<T> _completed<T>(Iterable<T> items, String Function(T) idOf, Map<String, String> days) =>
      items.toList()..sort((a, b) => (days[idOf(b)] ?? '').compareTo(days[idOf(a)] ?? ''));

  /// Name of the pack [questionId] belongs to.
  String? packTitleOf(String questionId, String lang) {
    for (final pack in [...quizPacks, ...whoMorePacks]) {
      if (pack.items.any((q) => (q is QuizQuestion ? q.id : (q as WhoMoreQuestion).id) == questionId)) {
        return pack.getTitle(lang);
      }
    }
    return null;
  }

  int get quizMatchCount => _coupleQuiz.where((q) => q.isMatch).length;
  int get whoMoreAgreementCount => _whoMoreList.where((q) => q.isAgreed).length;

  static String _dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  DailyQuestion _questionFor(DateTime day) {
    final dateKey = _dayKey(day);
    // A day that already has answers keeps its question even if the catalog
    // (and therefore the rotation) changed since.
    final answeredKey = [..._dailyAnswers.keys, ..._partnerDaily.keys]
        .where((k) => k.endsWith('@$dateKey'))
        .firstOrNull;
    final answeredId = answeredKey?.substring(0, answeredKey.indexOf('@'));
    final dayIndex = DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    Map<String, String>? byId(String? id) => id == null ? null : _dailyCatalog.where((c) => c['id'] == id).firstOrNull;
    final q = byId(answeredId) ?? byId(_dailyPicks[dateKey]) ?? _dailyCatalog[dayIndex % _dailyCatalog.length];
    final key = '${q['id']}@$dateKey';
    final answer = _dailyAnswers[key];
    final partnerAnswer = _partnerDaily[key];
    return DailyQuestion(
      id: key,
      questionTr: q['tr']!,
      questionEn: q['en']!,
      date: day,
      myAnswer: answer,
      isMyAnswered: answer != null,
      partnerAnswer: partnerAnswer,
      isPartnerAnswered: partnerAnswer != null,
    );
  }

  /// The partner's vote converted to my point of view.
  static String? _flipVote(String? vote) => switch (vote) {
        'me' => 'partner',
        'partner' => 'me',
        _ => null,
      };

  void _rebuild() {
    _todaysQuestion = _questionFor(_utcToday());

    _coupleQuiz
      ..clear()
      ..addAll(_quizCatalog.map((q) => QuizQuestion(
            id: q.id,
            questionTr: q.questionTr,
            questionEn: q.questionEn,
            optionsTr: q.optionsTr,
            optionsEn: q.optionsEn,
            mySelectedIndex: _quizAnswers[q.id],
            partnerSelectedIndex: _partnerQuiz[q.id],
          )));

    _whoMoreList
      ..clear()
      ..addAll(_whoMoreCatalog.map((q) => WhoMoreQuestion(
            id: q.id,
            questionTr: q.questionTr,
            questionEn: q.questionEn,
            myVote: _whoMoreVotes[q.id],
            partnerVote: _flipVote(_partnerWhoMore[q.id]),
          )));
  }

  Future<void> _load() async {
    final legacyWatchlist = <Map<String, dynamic>>[];
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_stateKey);
      if (raw != null && raw.isNotEmpty) {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        _dailyAnswers.addAll(Map<String, String>.from(json['daily'] as Map? ?? {}));
        _quizAnswers.addAll(Map<String, int>.from(json['quiz'] as Map? ?? {}));
        _whoMoreVotes.addAll(Map<String, String>.from(json['whoMore'] as Map? ?? {}));
        for (final w in (json['watchlist'] as List? ?? [])) {
          legacyWatchlist.add(Map<String, dynamic>.from(w as Map));
        }
      }
    } catch (e) {
      debugPrint('TogetherProvider: failed to load state: $e');
    }
    await _watchlist.loadLocal();
    // Older versions stored the watchlist inside the state blob.
    if (legacyWatchlist.isNotEmpty && _watchlist.items.isEmpty) {
      for (final w in legacyWatchlist) {
        try {
          _watchlist.put(WatchlistItemJson.fromJson(w));
        } catch (e) {
          debugPrint('TogetherProvider: skipped legacy watchlist item: $e');
        }
      }
      await _save();
    }
    _rebuild();
    _isLoaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _stateKey,
        jsonEncode({
          'daily': _dailyAnswers,
          'quiz': _quizAnswers,
          'whoMore': _whoMoreVotes,
        }),
      );
    } catch (e) {
      debugPrint('TogetherProvider: failed to save state: $e');
    }
  }

  // --- Couple space sync of answers ---

  static const _metaFields = {'id', 'updatedAt', SyncedList.orderField, SyncedList.authorField};

  /// `day_<uid>`: UTC day the partner answered (quiz / who-more).
  static const dayFieldPrefix = 'day_';

  @override
  void onCoupleBound(String? coupleId) {
    for (final sub in _answerSubs) {
      sub.cancel();
    }
    _answerSubs.clear();
    _partnerDaily.clear();
    _partnerQuiz.clear();
    _partnerWhoMore.clear();
    _dailyPicks.clear();
    _picksLoaded = false;
    _rebuild();
    notifyListeners();
    if (coupleId == null) return;

    final picksSub = dataStore.listen(coupleId, picksCollection, (docs) {
      _dailyPicks
        ..clear()
        ..addEntries([
          for (final d in docs)
            if (d['qid'] is String) MapEntry(d['id'] as String, d['qid'] as String),
        ]);
      _picksLoaded = true;
      _rebuild();
      _ensureTodaysPick();
      notifyListeners();
    });
    if (picksSub != null) _answerSubs.add(picksSub);

    void listen<T>(String collection, Map<String, T> mine, Map<String, T> partner, [Map<String, String>? days]) {
      final sub = dataStore.listen(coupleId, collection, (docs) {
        _onAnswers(coupleId, collection, docs, mine, partner, days);
      });
      if (sub != null) _answerSubs.add(sub);
    }

    listen<String>('answers', _dailyAnswers, _partnerDaily);
    listen<int>('quiz', _quizAnswers, _partnerQuiz, _quizDays);
    listen<String>('whoMore', _whoMoreVotes, _partnerWhoMore, _whoMoreDays);
  }

  Future<void> _onAnswers<T>(
    String coupleId,
    String collection,
    List<Map<String, dynamic>> docs,
    Map<String, T> mine,
    Map<String, T> partner, [
    Map<String, String>? days,
  ]) async {
    final myUid = dataStore.currentUid;
    if (myUid == null) return;
    final remoteMine = <String, T>{};
    partner.clear();
    for (final doc in docs) {
      final id = doc['id'] as String;
      for (final entry in doc.entries) {
        if (entry.key.startsWith(dayFieldPrefix)) {
          final day = entry.value;
          if (days != null && day is String && day.compareTo(days[id] ?? '') > 0) days[id] = day;
          continue;
        }
        if (_metaFields.contains(entry.key) || entry.value is! T) continue;
        if (entry.key == myUid) {
          remoteMine[id] = entry.value as T;
        } else {
          partner[id] = entry.value as T;
        }
      }
    }

    // First contact with this couple space: upload answers given offline or
    // before pairing. Answers already in the cloud (e.g. reinstall) are adopted.
    final prefs = await SharedPreferences.getInstance();
    final marker = 'ciftapp_sync_${collection}_couple';
    if (prefs.getString(marker) != coupleId) {
      for (final entry in mine.entries) {
        if (!remoteMine.containsKey(entry.key)) {
          unawaited(dataStore.merge(coupleId, collection, entry.key, {myUid: entry.value}));
        }
      }
      await prefs.setString(marker, coupleId);
    }
    var adopted = false;
    for (final entry in remoteMine.entries) {
      if (mine[entry.key] != entry.value) {
        mine[entry.key] = entry.value;
        adopted = true;
      }
    }
    if (adopted) await _save();

    _rebuild();
    notifyListeners();
  }

  /// The first phone that opens on a new UTC day writes the day's question;
  /// the other phone then shows that one.
  void _ensureTodaysPick() {
    final coupleId = _watchlist.coupleId;
    if (!_picksLoaded || coupleId == null) return;
    final today = _utcDayKey();
    if (_dailyPicks.containsKey(today)) return;
    final id = _todaysQuestion.id;
    final qid = id.substring(0, id.indexOf('@'));
    _dailyPicks[today] = qid;
    unawaited(dataStore.merge(coupleId, picksCollection, today, {'qid': qid}));
  }

  void _pushAnswer(String collection, String id, Object value, {bool withDay = false}) {
    final coupleId = _watchlist.coupleId;
    final uid = dataStore.currentUid;
    if (coupleId == null || uid == null) return;
    unawaited(dataStore.merge(coupleId, collection, id, {
      uid: value,
      if (withDay) '$dayFieldPrefix$uid': _utcDayKey(),
    }));
  }

  @override
  Future<void> onCoupleDataReset() async {
    await _clearAnswers();
  }

  Future<void> _clearAnswers() async {
    _dailyAnswers.clear();
    _quizAnswers.clear();
    _whoMoreVotes.clear();
    _partnerDaily.clear();
    _partnerQuiz.clear();
    _partnerWhoMore.clear();
    _quizDays.clear();
    _whoMoreDays.clear();
    _rebuild();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_stateKey);
    for (final c in ['answers', 'quiz', 'whoMore']) {
      await prefs.remove('ciftapp_sync_${c}_couple');
    }
  }

  /// Clears all in-memory and persisted data (account deletion).
  Future<void> clearAll() async {
    await _clearAnswers();
    await _watchlist.clearLocal();
    notifyListeners();
  }

  void submitMyAnswer(String answer) {
    todaysQuestion; // refreshes the question after midnight (UTC)
    _dailyAnswers[_todaysQuestion.id] = answer;
    _todaysQuestion = _todaysQuestion.copyWith(myAnswer: answer, isMyAnswered: true);
    notifyListeners();
    _save();
    _pushAnswer('answers', _todaysQuestion.id, answer);
    unawaited(AnalyticsService.log('daily_question_answered', {'partner_answered': _todaysQuestion.isPartnerAnswered ? 1 : 0}));
  }

  void toggleWatchlistItem(String id) {
    final item = _watchlist.byId(id);
    if (item != null) _watchlist.put(item.copyWith(isWatched: !item.isWatched));
  }

  void addWatchlistItem(String title,
      {String type = 'movie', String platform = 'Netflix', String? note, required String addedBy}) {
    _watchlist.put(WatchlistItem(
      id: const Uuid().v4(),
      title: title,
      type: type,
      platform: platform,
      note: note,
      addedBy: addedBy,
    ));
  }

  /// Edits title, type, platform and the shared note of [id].
  void updateWatchlistItem(String id, {required String title, required String type, required String platform, String? note}) {
    final item = _watchlist.byId(id);
    if (item == null) return;
    // copyWith cannot clear the note, so rebuild the item.
    _watchlist.put(WatchlistItem(
      id: item.id,
      title: title,
      type: type,
      platform: platform,
      isWatched: item.isWatched,
      rating: item.rating,
      ratings: item.ratings,
      note: note,
      addedBy: item.addedBy,
    ));
  }

  /// Sets this user's 1–5 star rating of [id]; 0 removes it.
  void rateWatchlistItem(String id, int stars) {
    final item = _watchlist.byId(id);
    final uid = dataStore.currentUid ?? 'me';
    if (item == null) return;
    final ratings = Map<String, int>.from(item.ratings);
    if (stars < 1) {
      ratings.remove(uid);
    } else {
      ratings[uid] = stars.clamp(1, 5);
    }
    _watchlist.put(item.copyWith(ratings: ratings));
  }

  /// This user's rating of [item] (0 = none).
  int myRating(WatchlistItem item) => item.ratings[dataStore.currentUid ?? 'me'] ?? 0;

  /// The partner's rating of [item] (0 = none).
  int partnerRating(WatchlistItem item) {
    final me = dataStore.currentUid ?? 'me';
    return item.ratings.entries.where((e) => e.key != me).map((e) => e.value).firstOrNull ?? 0;
  }

  WatchlistItem? deleteWatchlistItem(String id) => _watchlist.remove(id);
  void restoreWatchlistItem(WatchlistItem w) => _watchlist.put(w);

  void answerQuizQuestion(String questionId, int selectedIndex) {
    final index = _coupleQuiz.indexWhere((q) => q.id == questionId);
    if (index != -1) {
      // Once both answered, the answers are final.
      if (_coupleQuiz[index].isBothAnswered) return;
      _quizAnswers[questionId] = selectedIndex;
      _quizDays[questionId] = _utcDayKey();
      _coupleQuiz[index] = _coupleQuiz[index].copyWith(mySelectedIndex: selectedIndex);
      notifyListeners();
      _save();
      _pushAnswer('quiz', questionId, selectedIndex, withDay: true);
    }
  }

  void voteWhoMore(String questionId, String vote) {
    final index = _whoMoreList.indexWhere((q) => q.id == questionId);
    if (index != -1) {
      if (_whoMoreList[index].isBothVoted) return;
      _whoMoreVotes[questionId] = vote;
      _whoMoreDays[questionId] = _utcDayKey();
      _whoMoreList[index] = _whoMoreList[index].copyWith(myVote: vote);
      notifyListeners();
      _save();
      _pushAnswer('whoMore', questionId, vote, withDay: true);
    }
  }

  @override
  void dispose() {
    for (final sub in _answerSubs) {
      sub.cancel();
    }
    disposeSyncedLists();
    super.dispose();
  }
}
