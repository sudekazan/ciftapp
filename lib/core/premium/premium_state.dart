import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/cloud_time.dart';
import '../services/purchase_service.dart';

/// Whether premium is unlocked, and by whom.
///
/// Premium = own subscription OR the couple's shared premium, which the
/// backend writes to `couples/{id}.premiumUntil` when either partner pays.
class PremiumState extends ChangeNotifier {
  PremiumState(this._purchases, {required String? Function() currentUid}) : _currentUid = currentUid;

  static const _ownKey = 'ciftapp_is_premium';
  static const _coupleUntilKey = 'ciftapp_couple_premium_until';

  final PurchaseGateway _purchases;
  final String? Function() _currentUid;
  StreamSubscription<PremiumStatus>? _statusChanges;
  bool _loggedIn = false;

  PremiumStatus? _subscription;
  bool _own = false;
  DateTime? _coupleUntil;
  String? _coupleOwner;

  bool get _coupleActive => _coupleUntil != null && _coupleUntil!.isAfter(DateTime.now());

  bool get isActive => _own || _coupleActive;

  /// The user's own store subscription (plan, renewal date, manage link).
  PremiumStatus? get subscription => _subscription;

  /// Until when the couple's shared premium is valid, if any.
  DateTime? get coupleUntil => _coupleActive ? _coupleUntil : null;

  /// Premium unlocked by the partner's subscription ("1 subscription = 2 users").
  bool get isFromPartner => !_own && _coupleActive && _coupleOwner != _currentUid();

  /// Restores the last known values. Does not notify.
  void load(SharedPreferences prefs) {
    _own = prefs.getBool(_ownKey) ?? false;
    _coupleUntil = DateTime.tryParse(prefs.getString(_coupleUntilKey) ?? '');
  }

  /// Starts following the store.
  void connect() {
    if (!_purchases.isConfigured) return;
    // Renewals, expiry, refunds and purchases made outside the app.
    _statusChanges = _purchases.statusChanges.listen(_applyStatus);
    // On errors the result is null and the last known value is kept, so a
    // network problem never takes premium away from a paying user.
    _purchases.fetchStatus().then((status) {
      if (status != null) _applyStatus(status);
    });
  }

  /// Links the store account to the Firebase user, once per sign-in.
  void logIn(String? uid) {
    if (uid == null || _loggedIn || !_purchases.isConfigured) return;
    _loggedIn = true;
    unawaited(_purchases.logIn(uid));
  }

  /// Account deleted: forgets everything. Does not notify; the caller resets
  /// the rest of the app state together with this.
  Future<void> logOut() async {
    await _purchases.logOut();
    _loggedIn = false;
    _subscription = null;
    _own = false;
    _coupleUntil = null;
    _coupleOwner = null;
  }

  Future<void> _applyStatus(PremiumStatus status) async {
    _subscription = status;
    final changed = status.isActive != _own;
    _own = status.isActive;
    notifyListeners();
    if (changed) await _storeOwn();
  }

  /// Called right after a successful purchase or restore.
  Future<void> markPurchased() async {
    _own = true;
    notifyListeners();
    await _storeOwn();
  }

  Future<void> _storeOwn() async {
    final own = _own;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_ownKey, own);
  }

  /// Reads the shared premium from the couple document.
  Future<void> applyCouple(Map<String, dynamic> data) async {
    final until = parseCloudTime(data['premiumUntil']);
    final owner = data['premiumOwner'] as String?;
    if (until == _coupleUntil && owner == _coupleOwner) return;
    _coupleUntil = until;
    _coupleOwner = owner;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (until == null) {
      await prefs.remove(_coupleUntilKey);
    } else {
      await prefs.setString(_coupleUntilKey, until.toIso8601String());
    }
  }

  /// The user left the couple: the shared premium stays with the old space.
  void clearCouple() {
    _coupleUntil = null;
    _coupleOwner = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _statusChanges?.cancel();
    super.dispose();
  }
}
