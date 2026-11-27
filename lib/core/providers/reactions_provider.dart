import 'dart:async';
import 'package:flutter/foundation.dart';
import '../services/analytics_service.dart';
import '../services/couple_data_store.dart';
import '../services/synced_list.dart';
import 'couple_bound_provider.dart';

/// What a reaction belongs to.
enum ReactionTarget { memory, note, answer }

/// One partner's reaction: an emoji and/or a short comment.
@immutable
class Reaction {
  final String? emoji;
  final String? comment;

  const Reaction({this.emoji, this.comment});

  bool get isEmpty => emoji == null && (comment == null || comment!.isEmpty);

  static Reaction? fromJson(Object? v) {
    if (v is! Map) return null;
    final emoji = v['emoji'];
    final comment = v['comment'];
    final r = Reaction(
      emoji: emoji is String && ReactionsProvider.emojis.contains(emoji) ? emoji : null,
      comment: comment is String && comment.trim().isNotEmpty ? comment.trim() : null,
    );
    return r.isEmpty ? null : r;
  }
}

/// Partner reactions (emoji + short comment) on memories, love notes and
/// daily question answers, plus "read" receipts for love notes.
///
/// Stored in `couples/{id}/reactions/{target}_{id}`:
/// `{ <uid>: { emoji, comment, at }, seen_<uid>: iso }`. Each partner only
/// writes their own keys (merge), the server pushes new reactions.
class ReactionsProvider extends ChangeNotifier with CoupleBoundProvider {
  ReactionsProvider({CoupleDataStore? store}) : dataStore = store ?? FirestoreCoupleDataStore.instance;

  static const collection = 'reactions';
  static const emojis = ['❤️', '😂', '🥹', '😍', '🔥'];
  static const commentMax = 140;
  static const _seenPrefix = 'seen_';

  @override
  final CoupleDataStore dataStore;
  @override
  final Future<void> ready = Future.value();
  @override
  Iterable<SyncedList> get syncedLists => const [];

  final Map<String, Map<String, dynamic>> _docs = {};
  StreamSubscription? _sub;
  String? _coupleId;

  static String keyFor(ReactionTarget target, String id) => '${target.name}_$id';

  @override
  void onCoupleBound(String? coupleId) {
    if (coupleId == _coupleId && _sub != null) return;
    _sub?.cancel();
    _sub = null;
    _coupleId = coupleId;
    _docs.clear();
    notifyListeners();
    if (coupleId == null) return;
    _sub = dataStore.listen(coupleId, collection, (docs) {
      if (coupleId != _coupleId) return;
      _docs
        ..clear()
        ..addAll({for (final d in docs) d['id'] as String: Map<String, dynamic>.from(d)});
      notifyListeners();
    });
  }

  @override
  Future<void> onCoupleDataReset() async {
    _docs.clear();
  }

  String? get _myUid => dataStore.currentUid;

  Reaction? mine(ReactionTarget target, String id) {
    final uid = _myUid;
    return uid == null ? null : Reaction.fromJson(_docs[keyFor(target, id)]?[uid]);
  }

  /// The partner's reaction (any member key that is not mine).
  Reaction? partners(ReactionTarget target, String id) {
    final doc = _docs[keyFor(target, id)];
    if (doc == null) return null;
    for (final entry in doc.entries) {
      if (entry.key == _myUid || entry.key == 'id' || entry.key.startsWith(_seenPrefix)) continue;
      final r = Reaction.fromJson(entry.value);
      if (r != null) return r;
    }
    return null;
  }

  void _write(ReactionTarget target, String id, Map<String, dynamic> fields) {
    final coupleId = _coupleId;
    final uid = _myUid;
    if (coupleId == null || uid == null) return;
    final key = keyFor(target, id);
    final doc = _docs.putIfAbsent(key, () => {'id': key});
    final current = Map<String, dynamic>.from(doc[uid] as Map? ?? const {});
    final value = {...current, ...fields, 'at': DateTime.now().toUtc().toIso8601String()};
    doc[uid] = value;
    notifyListeners();
    unawaited(dataStore.merge(coupleId, collection, key, {uid: value}));
  }

  /// Sets [emoji]; tapping the current emoji again removes it.
  void toggleEmoji(ReactionTarget target, String id, String emoji) {
    if (!emojis.contains(emoji)) return;
    final same = mine(target, id)?.emoji == emoji;
    _write(target, id, {'emoji': same ? null : emoji});
    if (!same) unawaited(AnalyticsService.log('reaction_added', {'target': target.name}));
  }

  /// Saves (or with an empty [text], removes) this user's comment.
  void setComment(ReactionTarget target, String id, String text) {
    var trimmed = text.trim();
    if (trimmed.length > commentMax) trimmed = trimmed.substring(0, commentMax);
    _write(target, id, {'comment': trimmed.isEmpty ? null : trimmed});
  }

  /// Whether the partner opened love note [noteId].
  bool seenByPartner(String noteId) {
    final doc = _docs[keyFor(ReactionTarget.note, noteId)];
    if (doc == null) return false;
    return doc.keys.any((k) => k.startsWith(_seenPrefix) && k != '$_seenPrefix$_myUid');
  }

  /// Records that this user read love note [noteId] (once).
  void markSeen(String noteId) {
    final coupleId = _coupleId;
    final uid = _myUid;
    if (coupleId == null || uid == null) return;
    final key = keyFor(ReactionTarget.note, noteId);
    final doc = _docs.putIfAbsent(key, () => {'id': key});
    if (doc.containsKey('$_seenPrefix$uid')) return;
    final now = DateTime.now().toUtc().toIso8601String();
    doc['$_seenPrefix$uid'] = now;
    unawaited(dataStore.merge(coupleId, collection, key, {'$_seenPrefix$uid': now}));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
