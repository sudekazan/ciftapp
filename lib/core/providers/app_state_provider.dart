import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show FieldValue, Timestamp;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../localization/app_localizations.dart';
import '../models/notification_prefs.dart';
import '../models/pulse_kind.dart';
import '../models/relationship_mode.dart';
import '../premium/limits.dart';
import '../models/user_model.dart';
import '../services/analytics_service.dart';
import '../services/couple_data_store.dart';
import '../services/couple_sync_service.dart';
import '../services/local_store.dart';
import '../services/notification_service.dart';
import '../services/photo_storage.dart';
import '../services/purchase_service.dart';
import '../services/time_zone_service.dart';
import '../services/widget_sync_service.dart';

/// Outcome of [AppStateProvider.deleteAccount].
enum DeleteAccountResult {
  deleted,

  /// The user cancelled the Apple / Google confirmation; nothing was deleted.
  cancelled,

  /// Nothing was deleted (no connection or the couple could not be read).
  failed,

  /// The data was deleted but the sign-in record could not be removed.
  partial,
}

class AppStateProvider extends ChangeNotifier with WidgetsBindingObserver {
  final CoupleSyncService _sync;
  final CoupleDataStore _data;
  final PurchaseGateway _purchases;
  StreamSubscription<PremiumStatus>? _premiumSubscription;
  PremiumStatus? _subscription;
  bool _purchasesLoggedIn = false;
  late UserModel _currentUser;
  String _currentLanguage = 'tr';
  ThemeMode _themeMode = ThemeMode.light;
  bool _isLoading = true;
  bool _hasCompletedSetup = false;
  String? _coupleId;
  StreamSubscription? _coupleSubscription;
  bool _inviteEnsured = false;

  /// 'user1' or 'user2': which name field of the couple document is mine.
  String? _mySeat;

  /// Set when the partner left: nobody can join this space until this user
  /// decides whether a new partner may see the old content.
  bool _invitePaused = false;
  bool get invitePaused => _invitePaused && !_currentUser.isPaired;

  // Profile photos (download URLs) shared through `couples/{id}.photos`.
  String? _myPhotoUrl;
  String? _partnerPhotoUrl;
  String? get myPhotoUrl => _myPhotoUrl;
  String? get partnerPhotoUrl => _currentUser.isPaired ? _partnerPhotoUrl : null;

  // Notification preferences and birthdays live in `couples/{id}` under this
  // user's own key (`notifPrefs.{uid}`, `birthdays.{uid}`); the backend reads them.
  NotificationPrefs _notifPrefs = const NotificationPrefs();
  NotificationPrefs get notificationPrefs => _notifPrefs;
  DateTime? _myBirthday;
  DateTime? _partnerBirthday;
  DateTime? get myBirthday => _myBirthday;
  DateTime? get partnerBirthday => _currentUser.isPaired ? _partnerBirthday : null;

  UserModel get currentUser => _currentUser;
  String get currentLanguage => _currentLanguage;
  ThemeMode get themeMode => _themeMode;
  bool get isLoading => _isLoading;
  bool get isDarkMode => switch (_themeMode) {
        ThemeMode.dark => true,
        ThemeMode.light => false,
        ThemeMode.system => _platformIsDark,
      };

  static bool get _platformIsDark {
    try {
      return WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
    } catch (_) {
      return false;
    }
  }

  /// First launch: the device language when it is English, otherwise Turkish.
  static String get _deviceLanguage {
    try {
      final code = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
      return code == 'en' ? 'en' : 'tr';
    } catch (_) {
      return 'tr';
    }
  }
  bool get hasCompletedSetup => _hasCompletedSetup;
  String? get coupleId => _coupleId;

  /// When the current pairing was made (from the couple document).
  DateTime? _pairedSince;
  DateTime? get pairedSince => _currentUser.isPaired ? _pairedSince : null;

  /// The user's own store subscription (plan, renewal date, manage link).
  PremiumStatus? get subscription => _subscription;

  // Premium = own subscription OR the couple's shared premium, which the
  // backend writes to couples/{id}.premiumUntil when either partner pays.
  bool _ownPremium = false;
  DateTime? _couplePremiumUntil;
  String? _couplePremiumOwner;

  bool get _couplePremiumActive =>
      _couplePremiumUntil != null && _couplePremiumUntil!.isAfter(DateTime.now());

  /// Until when the couple's shared premium is valid, if any.
  DateTime? get couplePremiumUntil => _couplePremiumActive ? _couplePremiumUntil : null;

  /// Premium unlocked by the partner's subscription ("1 subscription = 2 users").
  bool get isPremiumFromPartner =>
      !_ownPremium && _couplePremiumActive && _couplePremiumOwner != _sync.currentUid;

  static DateTime? _parseTime(Object? value) => switch (value) {
        Timestamp t => t.toDate(),
        DateTime d => d,
        int ms => DateTime.fromMillisecondsSinceEpoch(ms),
        String s => DateTime.tryParse(s),
        _ => null,
      };

  void _refreshPremiumFlag() {
    final premium = _ownPremium || _couplePremiumActive;
    if (premium != _currentUser.isPremium) {
      _currentUser = _currentUser.copyWith(isPremium: premium);
      notifyListeners();
    }
  }

  /// Incremented when the user leaves a couple or deletes the account, telling
  /// content providers to drop their cache instead of carrying it over.
  int _dataGeneration = 0;
  int get dataGeneration => _dataGeneration;

  // Partner time zone: published automatically by the partner's device as an
  // IANA name (DST-safe). The manual offset is only a fallback for partners on
  // older app versions.
  String? _partnerTimeZoneName;
  int? _partnerPublishedOffset;
  int? _partnerUtcOffsetMinutes;

  /// Partner's current UTC offset in minutes (this device's offset if unknown).
  int get partnerUtcOffsetMinutes {
    final name = _partnerTimeZoneName;
    final fromName = name == null ? null : TimeZoneService.offsetMinutesFor(name);
    return fromName ??
        _partnerPublishedOffset ??
        _partnerUtcOffsetMinutes ??
        DateTime.now().timeZoneOffset.inMinutes;
  }

  bool get hasPartnerTimeZone =>
      _partnerTimeZoneName != null || _partnerPublishedOffset != null || _partnerUtcOffsetMinutes != null;

  /// Whether the partner's zone comes from their device (no manual choice needed).
  bool get isPartnerTimeZoneAutomatic =>
      _partnerTimeZoneName != null || _partnerPublishedOffset != null;

  String? get partnerTimeZoneName => _partnerTimeZoneName;

  Future<void> setPartnerUtcOffset(int minutes) async {
    _partnerUtcOffsetMinutes = minutes;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('ciftapp_partner_utc_offset_min', minutes);
  }

  /// Shares this device's time zone with the partner.
  void _publishMyTimeZone() {
    final coupleId = _coupleId;
    final uid = _sync.currentUid;
    if (coupleId == null || uid == null) return;
    unawaited(_sync.updateCouple(coupleId, {
      'tz.$uid': {
        'name': TimeZoneService.localName,
        'offsetMinutes': DateTime.now().timeZoneOffset.inMinutes,
      },
    }));
  }

  /// Stores this device's FCM token and language so the backend can notify
  /// this user in their language.
  void _publishPushTarget() {
    final coupleId = _coupleId;
    final uid = _sync.currentUid;
    if (coupleId == null || uid == null) return;
    final token = NotificationService.instance.fcmToken;
    unawaited(_sync.updateCouple(coupleId, {
      if (token != null) 'tokens.$uid': token,
      'langs.$uid': _currentLanguage,
    }));
  }

  /// Pushes shared couple settings to the partner.
  void _pushCoupleFields(Map<String, dynamic> fields) {
    final coupleId = _coupleId;
    if (coupleId != null) unawaited(_sync.updateCouple(coupleId, fields));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The zone may change while travelling; refresh it when the app returns.
    if (state == AppLifecycleState.resumed) {
      _publishMyTimeZone();
      _refreshPremiumFlag(); // the shared premium may have expired meanwhile
    }
  }

  AppStateProvider({CoupleSyncService? sync, CoupleDataStore? data, PurchaseGateway? purchases})
      : _sync = sync ?? FirestoreCoupleSyncService.instance,
        _data = data ?? FirestoreCoupleDataStore.instance,
        _purchases = purchases ?? PurchaseService.instance {
    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {
      // No binding (plain unit tests): lifecycle refresh is not needed.
    }
    NotificationService.instance.onTokenChanged = (_) => _publishPushTarget();
    _initDefaultUser();
    _loadFromPreferences();
  }

  /// Generates a random invite code such as `CFT-K7M2QX`.
  /// Ambiguous characters (0/O, 1/I) are excluded.
  static String _generateInviteCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    final suffix = List.generate(6, (_) => chars[rnd.nextInt(chars.length)]).join();
    return 'CFT-$suffix';
  }

  static final RegExp _inviteCodePattern = RegExp(r'^CFT-[A-HJ-NP-Z2-9]{6}$');

  /// Returns a localization key describing the problem, or `null` if [raw]
  /// is a valid partner code.
  String? validatePartnerCode(String raw) {
    final code = raw.trim().toUpperCase();
    if (code.isEmpty) return 'setup_enter_code_snack';
    if (!_inviteCodePattern.hasMatch(code)) return 'code_err_format';
    if (code == _currentUser.inviteCode) return 'pair_err_ownCode';
    return null;
  }

  void _initDefaultUser() {
    _currentUser = UserModel(
      id: const Uuid().v4(),
      name: '',
      partnerId: null,
      partnerName: null,
      inviteCode: _generateInviteCode(),
      isPaired: false,
      relationshipStartDate: DateTime.now(),
      mode: RelationshipMode.longDistance,
      isPremium: false,
      myTimeZone: 'Europe/Istanbul',
      partnerTimeZone: 'Europe/London',
      nextReunionDate: null,
      reunionLocation: null,
      lastThinkingOfYou: null,
      lastThinkingSender: null,
    );
  }

  Future<void> _loadFromPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lang = prefs.getString('ciftapp_language') ?? _deviceLanguage;
      // No stored choice: follow the system appearance.
      final isDark = prefs.getBool('ciftapp_dark_mode');
      final modeId = prefs.getString('ciftapp_mode') ?? 'long_distance';
      final isPaired = prefs.getBool('ciftapp_is_paired') ?? false;
      final partnerName = prefs.getString('ciftapp_partner_name');
      final userName = prefs.getString('ciftapp_user_name');
      final isPrem = prefs.getBool('ciftapp_is_premium') ?? false;
      _ownPremium = isPrem;
      _couplePremiumUntil = DateTime.tryParse(prefs.getString('ciftapp_couple_premium_until') ?? '');
      _hasCompletedSetup = prefs.getBool('ciftapp_setup_completed') ?? false;
      _partnerUtcOffsetMinutes = prefs.getInt('ciftapp_partner_utc_offset_min');
      _partnerTimeZoneName = prefs.getString('ciftapp_partner_tz_name');
      _pulseDay = prefs.getString('ciftapp_pulse_day');
      _pulsesToday = prefs.getInt('ciftapp_pulse_count') ?? 0;
      _coupleId = prefs.getString('ciftapp_couple_id');

      var inviteCode = prefs.getString('ciftapp_invite_code');
      if (inviteCode == null || inviteCode.isEmpty) {
        inviteCode = _currentUser.inviteCode;
        await prefs.setString('ciftapp_invite_code', inviteCode);
      }

      final startDateStr = prefs.getString('ciftapp_start_date');
      DateTime? startDate;
      if (startDateStr != null) {
        startDate = DateTime.tryParse(startDateStr);
      }

      final reunionDateStr = prefs.getString('ciftapp_reunion_date');
      final reunionLoc = prefs.getString('ciftapp_reunion_loc');
      DateTime? reunionDate;
      if (reunionDateStr != null) {
        reunionDate = DateTime.tryParse(reunionDateStr);
      }

      _currentLanguage = lang;
      _themeMode = isDark == null ? ThemeMode.system : (isDark ? ThemeMode.dark : ThemeMode.light);
      _myPhotoUrl = prefs.getString('ciftapp_my_photo');
      _partnerPhotoUrl = prefs.getString('ciftapp_partner_photo');
      _myBirthday = Birthday.parse(prefs.getString('ciftapp_my_birthday'));
      _partnerBirthday = Birthday.parse(prefs.getString('ciftapp_partner_birthday'));
      if (prefs.getString('ciftapp_notif_prefs') case final raw?) {
        try {
          _notifPrefs = NotificationPrefs.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
        } catch (_) {}
      }

      _currentUser = _currentUser.copyWith(
        name: userName ?? _currentUser.name,
        inviteCode: inviteCode,
        mode: modeId == 'co_living'
            ? RelationshipMode.coLiving
            : RelationshipMode.longDistance,
        isPaired: isPaired,
        partnerName: partnerName,
        isPremium: isPrem || _couplePremiumActive,
        relationshipStartDate: startDate ?? _currentUser.relationshipStartDate,
        nextReunionDate: reunionDate ?? _currentUser.nextReunionDate,
        reunionLocation: reunionLoc ?? _currentUser.reunionLocation,
      );

      // Initialize live Firestore sync if setup is finished
      if (_hasCompletedSetup) {
        if (_coupleId == null) {
          unawaited(_createOwnSpace());
        } else {
          _startCoupleSync();
        }
      }
    } catch (e) {
      debugPrint('Error loading preferences: $e');
    } finally {
      _isLoading = false;
      notifyListeners();

      if (_purchases.isConfigured) {
        // Renewals, expiry, refunds and purchases made outside the app.
        _premiumSubscription = _purchases.statusChanges.listen(_applyPremiumStatus);
        // On errors the result is null and the last known value is kept, so a
        // network problem never takes premium away from a paying user.
        _purchases.fetchStatus().then((status) {
          if (status != null) _applyPremiumStatus(status);
        });
      }
    }
  }

  /// Creates a fresh couple space for this user (setup without a code, after
  /// leaving a couple, or when an earlier attempt failed while offline).
  Future<void> _createOwnSpace() async {
    final id = await _sync.createCoupleSpace(
      inviteCode: _currentUser.inviteCode,
      userName: _currentUser.name,
      mode: _currentUser.mode.id,
      startDate: _currentUser.relationshipStartDate,
      fcmToken: NotificationService.instance.fcmToken,
    );
    if (id == null) return;
    _coupleId = id;
    _inviteEnsured = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ciftapp_couple_id', id);
    _startCoupleSync();
  }

  /// Starts real-time Firestore listener for live couple updates
  void _startCoupleSync() {
    if (_coupleId == null) return;
    _coupleSubscription?.cancel();

    _coupleSubscription = _sync.listenToCouple(
      coupleId: _coupleId!,
      onUpdate: _onCoupleUpdate,
    );

    _publishMyTimeZone();
    _publishPushTarget();

    final uid = _sync.currentUid;
    unawaited(AnalyticsService.setUserId(uid));
    if (uid != null && !_purchasesLoggedIn && _purchases.isConfigured) {
      _purchasesLoggedIn = true;
      unawaited(_purchases.logIn(uid));
    }
  }

  Future<void> _onCoupleUpdate(Map<String, dynamic> data) async {
    final myUid = _sync.currentUid;
    if (myUid == null) return;
    final members = List<String>.from(data['memberIds'] as List? ?? const []);
    if (!members.contains(myUid)) return;

    _mySeat = data['user1Id'] == myUid ? 'user1' : 'user2';
    final partnerId = members.where((m) => m != myUid).firstOrNull;
    final partnerName = partnerId == null
        ? null
        : (data['user1Id'] == partnerId ? data['user1Name'] : data['user2Name']) as String?;
    final paired = partnerId != null;

    if (paired && !_currentUser.isPaired) {
      // Either side: this user joined, or the partner joined this space.
      unawaited(AnalyticsService.log('pairing_success'));
    }
    if (paired != _currentUser.isPaired ||
        partnerName != _currentUser.partnerName ||
        partnerId != _currentUser.partnerId) {
      _currentUser = paired
          ? _currentUser.copyWith(isPaired: true, partnerId: partnerId, partnerName: partnerName)
          : _currentUser.copyWith(isPaired: false, clearPartner: true);
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('ciftapp_is_paired', paired);
      if (partnerName != null) {
        await prefs.setString('ciftapp_partner_name', partnerName);
      } else {
        await prefs.remove('ciftapp_partner_name');
      }
    }

    final pairedAt = _parseTime(data['pairedAt']);
    if (pairedAt != _pairedSince) {
      _pairedSince = pairedAt;
      notifyListeners();
    }
    await _applySharedSettings(data, partnerId);
    await _applyCouplePremium(data);
    await _applyPhotos(data, myUid, partnerId);
    await _applyPersonalFields(data, myUid, partnerId);
    _applyPulseCount(data, myUid, partnerId);
    _applyNudge(data, myUid);

    final paused = data['invitePaused'] == true;
    if (paused != _invitePaused) {
      _invitePaused = paused;
      notifyListeners();
    }

    // Alone in this space (new user or partner left): keep the invite code
    // pointing here so a partner can join, unless the old content must be
    // dealt with first.
    if (!paired && !_inviteEnsured && !_invitePaused) {
      _inviteEnsured = true;
      unawaited(_sync.ensureInvite(
        inviteCode: _currentUser.inviteCode,
        coupleId: _coupleId!,
        ownerName: _currentUser.name,
      ));
    }

    // Live heartbeat / Thinking of You pulse
    final pulse = data['lastThinkingOfYou'];
    if (pulse is Map) await _handlePulse(Map<String, dynamic>.from(pulse), myUid);

    _syncWidget();
  }

  /// Applies settings the partner may have changed: dates, mode, time zone.
  Future<void> _applySharedSettings(Map<String, dynamic> data, String? partnerId) async {
    final prefs = await SharedPreferences.getInstance();
    var user = _currentUser;

    final startDate = DateTime.tryParse(data['startDate'] as String? ?? '');
    if (startDate != null && startDate != user.relationshipStartDate) {
      user = user.copyWith(relationshipStartDate: startDate);
      await prefs.setString('ciftapp_start_date', startDate.toIso8601String());
    }

    final reunionDate = DateTime.tryParse(data['reunionDate'] as String? ?? '');
    final reunionLocation = data['reunionLocation'] as String?;
    if (reunionDate != null &&
        (reunionDate != user.nextReunionDate || reunionLocation != user.reunionLocation)) {
      user = user.copyWith(nextReunionDate: reunionDate, reunionLocation: reunionLocation);
      await prefs.setString('ciftapp_reunion_date', reunionDate.toIso8601String());
      await prefs.setString('ciftapp_reunion_loc', reunionLocation ?? '');
    } else if (data.containsKey('reunionDate') && data['reunionDate'] == null && user.nextReunionDate != null) {
      // The partner removed the reunion.
      user = user.copyWith(clearReunion: true);
      await prefs.remove('ciftapp_reunion_date');
      await prefs.remove('ciftapp_reunion_loc');
    }

    final modeId = data['mode'] as String?;
    if (modeId != null && modeId != user.mode.id) {
      user = user.copyWith(
        mode: modeId == RelationshipMode.coLiving.id
            ? RelationshipMode.coLiving
            : RelationshipMode.longDistance,
      );
      await prefs.setString('ciftapp_mode', modeId);
    }

    var tzChanged = false;
    final zones = data['tz'];
    final partnerZone = partnerId != null && zones is Map ? zones[partnerId] : null;
    if (partnerZone is Map) {
      final name = partnerZone['name'] as String?;
      final offset = (partnerZone['offsetMinutes'] as num?)?.toInt();
      if (name != _partnerTimeZoneName || offset != _partnerPublishedOffset) {
        _partnerTimeZoneName = name;
        _partnerPublishedOffset = offset;
        tzChanged = true;
        if (name != null) await prefs.setString('ciftapp_partner_tz_name', name);
      }
    }

    if (!identical(user, _currentUser) || tzChanged) {
      _currentUser = user;
      notifyListeners();
    }
  }

  Future<void> _applyPhotos(Map<String, dynamic> data, String myUid, String? partnerId) async {
    final photos = data['photos'] is Map ? Map<String, dynamic>.from(data['photos'] as Map) : const {};
    final mine = photos[myUid] as String?;
    final partner = partnerId == null ? null : photos[partnerId] as String?;
    if (mine == _myPhotoUrl && partner == _partnerPhotoUrl) return;
    _myPhotoUrl = mine;
    _partnerPhotoUrl = partner;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    mine == null ? await prefs.remove('ciftapp_my_photo') : await prefs.setString('ciftapp_my_photo', mine);
    partner == null
        ? await prefs.remove('ciftapp_partner_photo')
        : await prefs.setString('ciftapp_partner_photo', partner);
  }

  /// Sets ([url]) or removes (`null`) this user's profile photo for both partners.
  Future<void> setMyPhoto(String? url) async {
    final uid = _sync.currentUid;
    _myPhotoUrl = url;
    notifyListeners();
    if (uid != null) {
      _pushCoupleFields({'photos.$uid': url ?? FieldValue.delete()});
    }
    final prefs = await SharedPreferences.getInstance();
    url == null ? await prefs.remove('ciftapp_my_photo') : await prefs.setString('ciftapp_my_photo', url);
  }

  /// Birthdays and notification preferences from the couple document. Values
  /// saved before pairing (in the old solo space) are carried over to the new one.
  Future<void> _applyPersonalFields(Map<String, dynamic> data, String myUid, String? partnerId) async {
    final prefs = await SharedPreferences.getInstance();
    var changed = false;

    final birthdays = data['birthdays'] is Map ? Map<String, dynamic>.from(data['birthdays'] as Map) : const {};
    final mine = Birthday.parse(birthdays[myUid]);
    if (mine == null && _myBirthday != null) {
      _pushCoupleFields({'birthdays.$myUid': Birthday.toKey(_myBirthday!)});
    } else if (mine != _myBirthday) {
      _myBirthday = mine;
      changed = true;
      await prefs.setString('ciftapp_my_birthday', Birthday.toKey(mine!));
    }
    final partner = partnerId == null ? null : Birthday.parse(birthdays[partnerId]);
    if (partner != _partnerBirthday) {
      _partnerBirthday = partner;
      changed = true;
      partner == null
          ? await prefs.remove('ciftapp_partner_birthday')
          : await prefs.setString('ciftapp_partner_birthday', Birthday.toKey(partner));
    }

    final allPrefs = data['notifPrefs'];
    final rawPrefs = allPrefs is Map ? allPrefs[myUid] : null;
    if (rawPrefs is Map) {
      final parsed = NotificationPrefs.fromJson(Map<String, dynamic>.from(rawPrefs));
      if (parsed != _notifPrefs) {
        _notifPrefs = parsed;
        changed = true;
        await prefs.setString('ciftapp_notif_prefs', jsonEncode(parsed.toJson()));
      }
    } else if (!_notifPrefs.isDefault) {
      _pushCoupleFields({'notifPrefs.$myUid': _notifPrefs.toJson()});
    }

    if (changed) notifyListeners();
  }

  /// Sets ([date]) or removes (`null`) this user's birthday; the partner sees
  /// it and gets reminded by the backend.
  Future<void> setMyBirthday(DateTime? date) async {
    _myBirthday = date;
    notifyListeners();
    final uid = _sync.currentUid;
    if (uid != null) {
      _pushCoupleFields({'birthdays.$uid': date == null ? FieldValue.delete() : Birthday.toKey(date)});
    }
    final prefs = await SharedPreferences.getInstance();
    date == null
        ? await prefs.remove('ciftapp_my_birthday')
        : await prefs.setString('ciftapp_my_birthday', Birthday.toKey(date));
  }

  Future<void> setNotificationPrefs(NotificationPrefs value) async {
    if (value == _notifPrefs) return;
    _notifPrefs = value;
    notifyListeners();
    final uid = _sync.currentUid;
    if (uid != null) _pushCoupleFields({'notifPrefs.$uid': value.toJson()});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ciftapp_notif_prefs', jsonEncode(value.toJson()));
  }

  /// The pulse counter is mirrored in the couple document so reinstalling the
  /// app does not reset the free daily limit.
  void _applyPulseCount(Map<String, dynamic> data, String myUid, String? partnerId) {
    final counts = data['pulseCount'];
    // How often the partner thought of this user today (their own local day).
    final theirs = counts is Map && partnerId != null ? counts[partnerId] : null;
    final partnerCount = theirs is Map && theirs['day'] == _todayKey() ? (theirs['n'] as num?)?.toInt() ?? 0 : 0;
    if (partnerCount != _partnerPulsesToday) {
      _partnerPulsesToday = partnerCount;
      notifyListeners();
    }
    final mine = counts is Map ? counts[myUid] : null;
    if (mine is! Map) return;
    final day = mine['day'] as String?;
    final n = (mine['n'] as num?)?.toInt() ?? 0;
    if (day == _todayKey() && n > pulsesSentToday) {
      _pulseDay = day;
      _pulsesToday = n;
      notifyListeners();
    }
  }

  /// After the partner left: lets new partners join again. With
  /// [keepContent] `false` the old shared content and photos are deleted first.
  Future<void> resumeInvites({required bool keepContent}) async {
    final coupleId = _coupleId;
    if (coupleId == null) return;
    if (!keepContent) {
      await _data.deleteAll(coupleId);
      await PhotoStorage.deleteCoupleFolder(coupleId);
      await _sync.updateCouple(coupleId, {
        'reunionDate': null,
        'reunionLocation': null,
        'reunionUpdatedBy': FieldValue.delete(),
        'lastThinkingOfYou': FieldValue.delete(),
      });
      _currentUser = _currentUser.copyWith(clearReunion: true);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('ciftapp_reunion_date');
      await prefs.remove('ciftapp_reunion_loc');
    }
    await _sync.updateCouple(coupleId, {'invitePaused': false});
    _invitePaused = false;
    _inviteEnsured = true;
    notifyListeners();
    await _sync.ensureInvite(
      inviteCode: _currentUser.inviteCode,
      coupleId: coupleId,
      ownerName: _currentUser.name,
    );
  }

  static const _lastPulseSeenKey = 'ciftapp_last_pulse_seen';

  /// Shows a partner pulse once. The last seen pulse time is persisted so the
  /// first snapshot after a restart does not replay an old pulse.
  Future<void> _handlePulse(Map<String, dynamic> pulse, String myUid) async {
    final senderId = pulse['senderId'] as String?;
    final pulseTime = DateTime.tryParse(pulse['iso'] as String? ?? '');
    if (senderId == null || senderId == myUid || pulseTime == null) return;
    final kind = PulseKind.fromId(pulse['kind']);

    final prefs = await SharedPreferences.getInstance();
    final lastSeen = DateTime.tryParse(prefs.getString(_lastPulseSeenKey) ?? '');
    if (lastSeen != null && !pulseTime.isAfter(lastSeen)) return;
    await prefs.setString(_lastPulseSeenKey, pulseTime.toIso8601String());

    // Fresh install / first sync: only surface pulses that are still recent.
    if (lastSeen == null && DateTime.now().difference(pulseTime) > const Duration(minutes: 5)) {
      return;
    }
    receivePartnerThinkingOfYou(at: pulseTime.toLocal(), kind: kind);
  }

  // --- "Remind" nudge: once a UTC day, the partner gets a gentle push ---

  String? _myNudgeDay;

  static String _utcDayKey() => DateTime.now().toUtc().toIso8601String().substring(0, 10);

  void _applyNudge(Map<String, dynamic> data, String myUid) {
    final nudges = data['nudges'];
    final mine = nudges is Map ? nudges[myUid] : null;
    final day = mine is Map ? mine['day'] as String? : null;
    // Only a newer day counts (a stale snapshot must not re-enable today).
    if (day != null && day.compareTo(_myNudgeDay ?? '') > 0) {
      _myNudgeDay = day;
      notifyListeners();
    }
  }

  /// Whether this user can still send today's "remind" push.
  bool get canNudgeToday => _currentUser.isPaired && _myNudgeDay != _utcDayKey();

  /// Sends the partner a gentle reminder about today's [kind] question
  /// (`daily`, `quiz` or `whoMore`). Returns `false` when already used today.
  bool sendNudge(String kind) {
    if (!canNudgeToday) return false;
    final uid = _sync.currentUid;
    if (uid == null || _coupleId == null) return false;
    _myNudgeDay = _utcDayKey();
    notifyListeners();
    _pushCoupleFields({
      'nudges.$uid': {'day': _myNudgeDay, 'kind': kind, 'iso': DateTime.now().toUtc().toIso8601String()},
    });
    unawaited(AnalyticsService.log('nudge_sent', {'kind': kind}));
    return true;
  }

  /// Finishes onboarding. When [partnerCode] is given the pairing must succeed:
  /// on failure a [PairingException] is thrown and nothing is persisted, so the
  /// user can fix the code and try again.
  Future<void> completeInitialSetup({
    required String name,
    required RelationshipMode mode,
    String? partnerCode,
    DateTime? startDate,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final isPairingWithCode = partnerCode != null && partnerCode.trim().isNotEmpty;
    String? resolvedPartnerName;

    if (isPairingWithCode) {
      final result = await _pairOrThrow(partnerCode, name);
      _coupleId = result.coupleId;
      resolvedPartnerName = result.partnerName;
    } else {
      // Offline: stays null and is retried on the next launch.
      _coupleId = await _sync.createCoupleSpace(
        inviteCode: _currentUser.inviteCode,
        userName: name,
        mode: mode.id,
        startDate: startDate ?? _currentUser.relationshipStartDate,
        fcmToken: NotificationService.instance.fcmToken,
      );
      _inviteEnsured = _coupleId != null;
    }

    _currentUser = _currentUser.copyWith(
      name: name,
      mode: mode,
      isPaired: isPairingWithCode,
      partnerName: resolvedPartnerName,
      relationshipStartDate: startDate ?? _currentUser.relationshipStartDate,
    );

    _hasCompletedSetup = true;
    notifyListeners();
    unawaited(AnalyticsService.log('setup_completed', {'mode': mode.id, 'with_code': isPairingWithCode ? 1 : 0}));
    _syncWidget();

    await prefs.setBool('ciftapp_setup_completed', true);
    await prefs.setString('ciftapp_user_name', name);
    await prefs.setString('ciftapp_mode', mode.id);
    if (_coupleId != null) {
      await prefs.setString('ciftapp_couple_id', _coupleId!);
    }
    if (startDate != null) {
      await prefs.setString('ciftapp_start_date', startDate.toIso8601String());
    }
    if (isPairingWithCode) {
      await prefs.setBool('ciftapp_is_paired', true);
      if (resolvedPartnerName != null) {
        await prefs.setString('ciftapp_partner_name', resolvedPartnerName);
      }
    }

    _startCoupleSync();
  }

  /// After signing in with Apple/Google on a new device: reconnects to the
  /// user's couple space. Returns `false` when the account has none.
  Future<bool> restoreFromAccount() async {
    final found = await _sync.findMyCouple();
    final uid = _sync.currentUid;
    if (found == null || uid == null) return false;
    final data = found.data;
    final name = (data['user1Id'] == uid ? data['user1Name'] : data['user2Name']) as String? ?? '';
    final inviteCode = await _sync.findMyInviteCode();

    _coupleId = found.coupleId;
    _inviteEnsured = inviteCode != null;
    _hasCompletedSetup = true;
    _currentUser = _currentUser.copyWith(
      name: name,
      inviteCode: inviteCode ?? _currentUser.inviteCode,
    );
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ciftapp_setup_completed', true);
    await prefs.setString('ciftapp_user_name', name);
    await prefs.setString('ciftapp_couple_id', found.coupleId);
    await prefs.setString('ciftapp_invite_code', _currentUser.inviteCode);

    // Partner, dates, mode and shared premium arrive with the first snapshot.
    _startCoupleSync();
    return true;
  }

  String get _defaultName => AppLocalizations(Locale(_currentLanguage)).text('default_my_name');

  /// Pairs via the backend; any failure surfaces as a [PairingException].
  Future<PairingResult> _pairOrThrow(String code, String myName) async {
    try {
      return await _sync.pairWithInviteCode(
        inviteCode: code,
        myName: myName.isEmpty ? _defaultName : myName,
        fcmToken: NotificationService.instance.fcmToken,
      );
    } on PairingException {
      rethrow;
    } catch (e) {
      debugPrint('Pairing error: $e');
      throw const PairingException(PairingError.unavailable);
    }
  }

  Future<void> updateRelationshipStartDate(DateTime date) async {
    _currentUser = _currentUser.copyWith(relationshipStartDate: date);
    notifyListeners();
    _pushCoupleFields({'startDate': date.toIso8601String()});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ciftapp_start_date', date.toIso8601String());
  }

  Future<void> updateUserName(String name) async {
    _currentUser = _currentUser.copyWith(name: name);
    notifyListeners();
    if (_mySeat != null) _pushCoupleFields({'${_mySeat}Name': name});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ciftapp_user_name', name);
  }

  /// Home screen widget: days together and the reunion countdown.
  void _syncWidget() {
    unawaited(WidgetSyncService.sync(
      startDate: _currentUser.relationshipStartDate,
      partnerName: _currentUser.partnerName,
      isPaired: _currentUser.isPaired,
      reunionDate: _currentUser.nextReunionDate,
      reunionLocation: _currentUser.reunionLocation,
      language: _currentLanguage,
    ));
  }

  /// Removes the reunion for both partners.
  Future<void> clearReunion() async {
    _currentUser = _currentUser.copyWith(clearReunion: true);
    notifyListeners();
    _syncWidget();
    final uid = _sync.currentUid;
    _pushCoupleFields({
      'reunionDate': null,
      'reunionLocation': null,
      if (uid != null) 'reunionUpdatedBy': uid,
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('ciftapp_reunion_date');
    await prefs.remove('ciftapp_reunion_loc');
  }

  Future<void> updateReunion({required DateTime date, required String location}) async {
    _currentUser = _currentUser.copyWith(
      nextReunionDate: date,
      reunionLocation: location,
    );
    notifyListeners();
    _syncWidget();
    final uid = _sync.currentUid;
    _pushCoupleFields({
      'reunionDate': date.toIso8601String(),
      'reunionLocation': location,
      // The backend notifies the other partner about the change.
      if (uid != null) 'reunionUpdatedBy': uid,
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ciftapp_reunion_date', date.toIso8601String());
    await prefs.setString('ciftapp_reunion_loc', location);
  }

  Future<void> setLanguage(String langCode) async {
    _currentLanguage = langCode;
    notifyListeners();
    _syncWidget();
    _publishPushTarget();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ciftapp_language', langCode);
  }

  Future<void> toggleTheme() async {
    _themeMode = isDarkMode ? ThemeMode.light : ThemeMode.dark;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ciftapp_dark_mode', _themeMode == ThemeMode.dark);
  }

  Future<void> setRelationshipMode(RelationshipMode mode) async {
    _currentUser = _currentUser.copyWith(mode: mode);
    notifyListeners();
    final uid = _sync.currentUid;
    // The backend tells the partner who changed it.
    _pushCoupleFields({'mode': mode.id, if (uid != null) 'modeUpdatedBy': uid});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ciftapp_mode', mode.id);
  }

  /// Whether the latest pulse came from the partner (not from this user).
  bool _lastPulseFromPartner = false;
  bool get lastPulseFromPartner => _lastPulseFromPartner;

  // "Thinking of you" pulses sent today (free plan has a daily limit).
  int _pulsesToday = 0;
  String? _pulseDay;

  static String _todayKey() => DateTime.now().toIso8601String().substring(0, 10);

  int get pulsesSentToday => _pulseDay == _todayKey() ? _pulsesToday : 0;

  int _partnerPulsesToday = 0;

  /// How many signals the partner sent today ("thought of you N times").
  int get partnerPulsesToday => _partnerPulsesToday;

  PulseKind _lastPulseKind = PulseKind.heart;

  /// Kind of the latest signal (heart or a ready-made one).
  PulseKind get lastPulseKind => _lastPulseKind;

  bool get canSendPulse =>
      Limits.canSendPulse(sentToday: pulsesSentToday, premium: _currentUser.isPremium);

  /// Sends a pulse to the partner. Returns `false` when the free daily limit
  /// is reached (the UI then offers premium).
  Future<bool> triggerThinkingOfYou({PulseKind kind = PulseKind.heart}) async {
    if (!canSendPulse) return false;
    HapticFeedback.heavyImpact();
    final today = _todayKey();
    _pulsesToday = pulsesSentToday + 1;
    _pulseDay = today;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ciftapp_pulse_day', today);
    await prefs.setInt('ciftapp_pulse_count', _pulsesToday);
    final uid = _sync.currentUid;
    if (uid != null) {
      _pushCoupleFields({'pulseCount.$uid': {'day': today, 'n': _pulsesToday}});
    }

    _lastPulseFromPartner = false;
    _lastPulseKind = kind;
    _currentUser = _currentUser.copyWith(
      lastThinkingOfYou: DateTime.now(),
      lastThinkingSender: _currentUser.name,
    );
    notifyListeners();

    if (_coupleId != null) {
      _sync.sendThinkingOfYouPulse(
        _coupleId!,
        _currentUser.name.isEmpty ? _defaultName : _currentUser.name,
        kind: kind.id,
      );
    }
    return true;
  }

  void receivePartnerThinkingOfYou({DateTime? at, PulseKind kind = PulseKind.heart}) {
    HapticFeedback.mediumImpact();
    _lastPulseFromPartner = true;
    _lastPulseKind = kind;
    _currentUser = _currentUser.copyWith(
      lastThinkingOfYou: at ?? DateTime.now(),
      lastThinkingSender: _currentUser.partnerName,
    );
    notifyListeners();
  }

  /// Pairs with a partner's invite code. Throws [PairingException] on failure
  /// and leaves the current (unpaired) state untouched.
  Future<void> pairWithCode(String code) async {
    final ownSpace = _coupleId;
    // Someone may have just joined this user's own space (both partners
    // typing each other's code at once): stay there instead of splitting.
    if (ownSpace != null && (await _sync.memberCount(ownSpace) ?? 0) > 1) {
      throw const PairingException(PairingError.alreadyPaired);
    }
    final result = await _pairOrThrow(code, _currentUser.name);
    _coupleSubscription?.cancel();
    if (ownSpace != null && ownSpace != result.coupleId) {
      // Content moves to the partner's space (memory photos are copied there
      // by MemoriesProvider); the old solo space is purged with the account.
      await _rememberPreviousCouple(ownSpace);
      // The own invite code points to the old space: nobody may join it now.
      await _sync.deleteInvite(_currentUser.inviteCode);
    }
    _coupleId = result.coupleId;
    final resolvedPartner = result.partnerName;

    // The partner's space is the source of truth for the reunion: one set
    // before pairing must not linger on this phone only.
    _currentUser = _currentUser.copyWith(
      isPaired: true,
      partnerId: result.partnerId,
      partnerName: resolvedPartner,
      clearReunion: true,
    );
    notifyListeners();
    _syncWidget();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ciftapp_is_paired', true);
    await prefs.remove('ciftapp_reunion_date');
    await prefs.remove('ciftapp_reunion_loc');
    if (resolvedPartner != null) {
      await prefs.setString('ciftapp_partner_name', resolvedPartner);
    }
    if (_coupleId != null) {
      await prefs.setString('ciftapp_couple_id', _coupleId!);
    }

    _startCoupleSync();
  }

  /// Leaves the current couple. The partner keeps the shared space; this user
  /// starts over in a fresh, empty space with their own invite code.
  /// Throws when leaving fails; the state is then left untouched.
  Future<void> unpairCouple() async {
    final oldCoupleId = _coupleId;
    if (oldCoupleId != null) {
      // A future partner of the one who stays must not see these answers.
      await _deleteMyAnswers(oldCoupleId);
      await _sync.leaveCouple(oldCoupleId);
    }
    _coupleSubscription?.cancel();
    _myPhotoUrl = null;
    _partnerPhotoUrl = null;
    _invitePaused = false;
    _coupleId = null;
    _inviteEnsured = false;
    _dataGeneration++;
    _partnerTimeZoneName = null;
    _partnerPublishedOffset = null;
    _clearCouplePremium();

    _currentUser = _currentUser.copyWith(
      isPaired: false,
      clearPartner: true,
      clearReunion: true, // the reunion belonged to the old couple
    );
    notifyListeners();
    _syncWidget();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ciftapp_is_paired', false);
    await prefs.remove('ciftapp_partner_name');
    await prefs.remove('ciftapp_couple_id');
    await prefs.remove('ciftapp_partner_tz_name');
    await prefs.remove('ciftapp_couple_premium_until');
    await prefs.remove('ciftapp_my_photo');
    await prefs.remove('ciftapp_partner_photo');
    await prefs.remove('ciftapp_partner_birthday');
    await prefs.remove('ciftapp_reunion_date');
    await prefs.remove('ciftapp_reunion_loc');
    _partnerBirthday = null;

    await _createOwnSpace();
  }

  Future<void> _deleteMyAnswers(String coupleId) async {
    final myUid = _sync.currentUid;
    if (myUid == null) return;
    for (final collection in const ['answers', 'quiz', 'whoMore', 'reactions']) {
      try {
        await _data.deleteFieldEverywhere(coupleId, collection, myUid);
        await _data.deleteFieldEverywhere(coupleId, collection, 'day_$myUid');
        if (collection == 'reactions') await _data.deleteFieldEverywhere(coupleId, collection, 'seen_$myUid');
      } catch (e) {
        debugPrint('Delete answers error: $e');
      }
    }
  }

  static const _previousCouplesKey = 'ciftapp_previous_couples';

  Future<void> _rememberPreviousCouple(String coupleId) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_previousCouplesKey) ?? [];
    if (!list.contains(coupleId)) {
      await prefs.setStringList(_previousCouplesKey, [...list, coupleId]);
    }
  }

  /// Deletes a couple space this user is the last member of.
  Future<void> _purgeCoupleSpace(String coupleId) async {
    try {
      await _data.deleteAll(coupleId);
      await PhotoStorage.deleteCoupleFolder(coupleId);
      await _sync.deleteCouple(coupleId);
    } catch (e) {
      debugPrint('Purge couple space $coupleId error: $e');
    }
  }

  Future<void> _applyPremiumStatus(PremiumStatus status) async {
    _subscription = status;
    final changed = status.isActive != _ownPremium;
    _ownPremium = status.isActive;
    _refreshPremiumFlag();
    notifyListeners();
    if (changed) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('ciftapp_is_premium', status.isActive);
    }
  }

  /// Called right after a successful purchase or restore.
  Future<void> upgradeToPremium() async {
    _ownPremium = true;
    _refreshPremiumFlag();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ciftapp_is_premium', true);
  }

  Future<void> _applyCouplePremium(Map<String, dynamic> data) async {
    final until = _parseTime(data['premiumUntil']);
    final owner = data['premiumOwner'] as String?;
    if (until == _couplePremiumUntil && owner == _couplePremiumOwner) return;
    _couplePremiumUntil = until;
    _couplePremiumOwner = owner;
    _refreshPremiumFlag();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (until == null) {
      await prefs.remove('ciftapp_couple_premium_until');
    } else {
      await prefs.setString('ciftapp_couple_premium_until', until.toIso8601String());
    }
  }

  void _clearCouplePremium() {
    _couplePremiumUntil = null;
    _couplePremiumOwner = null;
    _refreshPremiumFlag();
  }

  /// Deletes the account and its cloud data (Apple 5.1.1(v), KVKK).
  ///
  /// - With a partner: this user leaves the couple and their answers are
  ///   removed; the partner keeps the shared memories.
  /// - Alone: the whole couple space (content, photos, document) is deleted.
  /// Finally the invite code, the Firebase Auth user and local data go.
  ///
  /// [reauthenticate] confirms the Apple / Google account first (and revokes
  /// the Apple token), so the sign-in record can really be deleted; nothing is
  /// deleted when it returns `false`.
  Future<DeleteAccountResult> deleteAccount({Future<bool> Function()? reauthenticate}) async {
    if (reauthenticate != null && !await reauthenticate()) return DeleteAccountResult.cancelled;

    final prefs = await SharedPreferences.getInstance();
    final coupleId = _coupleId;

    if (coupleId != null) {
      final members = await _sync.memberCount(coupleId);
      // Unknown: never risk wiping the partner's shared content.
      if (members == null) return DeleteAccountResult.failed;
      if (members > 1) {
        await _deleteMyAnswers(coupleId);
        try {
          await _sync.leaveCouple(coupleId);
        } catch (_) {
          return DeleteAccountResult.failed;
        }
      } else {
        await _purgeCoupleSpace(coupleId);
      }
    }
    _coupleSubscription?.cancel();
    for (final previous in prefs.getStringList(_previousCouplesKey) ?? const <String>[]) {
      if (previous != coupleId) await _purgeCoupleSpace(previous);
    }
    await _sync.deleteInvite(_currentUser.inviteCode);
    await _purchases.logOut();
    _purchasesLoggedIn = false;
    _subscription = null;
    _ownPremium = false;
    _couplePremiumUntil = null;
    _couplePremiumOwner = null;
    final userDeleted = await _sync.deleteCurrentUser();

    _coupleId = null;
    await LocalStore.clearAll();
    await prefs.clear();
    // Like _syncWidget, not awaited: the platform side may never answer
    // (no widget installed, tests).
    unawaited(WidgetSyncService.clear());
    _dataGeneration++;
    _hasCompletedSetup = false;
    _inviteEnsured = false;
    _partnerUtcOffsetMinutes = null;
    _partnerTimeZoneName = null;
    _partnerPublishedOffset = null;
    _mySeat = null;
    _invitePaused = false;
    _myPhotoUrl = null;
    _partnerPhotoUrl = null;
    _initDefaultUser();
    notifyListeners();
    return userDeleted ? DeleteAccountResult.deleted : DeleteAccountResult.partial;
  }

  @override
  void dispose() {
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
    _coupleSubscription?.cancel();
    _premiumSubscription?.cancel();
    super.dispose();
  }
}
