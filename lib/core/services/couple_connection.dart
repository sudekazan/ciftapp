import 'dart:async';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart' show FieldValue;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'cloud_time.dart';
import 'couple_data_store.dart';
import 'couple_sync_service.dart';
import 'notification_service.dart';
import 'photo_storage.dart';

/// Which couple space this user belongs to: creating, joining, inviting,
/// leaving and deleting it.
///
/// Holds no profile data and does not notify; `AppStateProvider` applies the
/// results to the user and tells the screens.
class CoupleConnection {
  CoupleConnection(this._sync, this._data);

  static const _coupleIdKey = 'ciftapp_couple_id';
  static const _previousCouplesKey = 'ciftapp_previous_couples';

  final CoupleSyncService _sync;
  final CoupleDataStore _data;
  StreamSubscription? _subscription;
  String? _coupleId;
  bool _inviteEnsured = false;
  String? _mySeat;
  bool _invitePaused = false;
  DateTime? _pairedSince;

  String? get coupleId => _coupleId;

  /// 'user1' or 'user2': which name field of the couple document is mine.
  String? get mySeat => _mySeat;

  /// Set when the partner left: nobody can join this space until this user
  /// decides whether a new partner may see the old content.
  bool get invitePaused => _invitePaused;

  /// When the current pairing was made (from the couple document).
  DateTime? get pairedSince => _pairedSince;

  /// Generates a random invite code such as `CFT-K7M2QX`.
  /// Ambiguous characters (0/O, 1/I) are excluded.
  static String generateInviteCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    final suffix = List.generate(6, (_) => chars[rnd.nextInt(chars.length)]).join();
    return 'CFT-$suffix';
  }

  static final RegExp _inviteCodePattern = RegExp(r'^CFT-[A-HJ-NP-Z2-9]{6}$');

  static bool isInviteCode(String code) => _inviteCodePattern.hasMatch(code);

  void load(SharedPreferences prefs) => _coupleId = prefs.getString(_coupleIdKey);

  /// Stores the current space, or forgets it when there is none.
  Future<void> saveCoupleId() async {
    final id = _coupleId;
    final prefs = await SharedPreferences.getInstance();
    id == null ? await prefs.remove(_coupleIdKey) : await prefs.setString(_coupleIdKey, id);
  }

  /// Creates a fresh space for this user. Returns `false` when offline; it is
  /// then retried on the next launch.
  Future<bool> createSpace({
    required String inviteCode,
    required String userName,
    required String mode,
    required DateTime startDate,
  }) async {
    final id = await _sync.createCoupleSpace(
      inviteCode: inviteCode,
      userName: userName,
      mode: mode,
      startDate: startDate,
      fcmToken: NotificationService.instance.fcmToken,
    );
    if (id == null) return false;
    _coupleId = id;
    _inviteEnsured = true;
    return true;
  }

  /// Joins the partner's space. Any failure surfaces as a [PairingException]
  /// and leaves the current space untouched.
  Future<PairingResult> join({
    required String code,
    required String myName,
    required String ownInviteCode,
  }) async {
    final ownSpace = _coupleId;
    // Someone may have just joined this user's own space (both partners
    // typing each other's code at once): stay there instead of splitting.
    if (ownSpace != null && (await _sync.memberCount(ownSpace) ?? 0) > 1) {
      throw const PairingException(PairingError.alreadyPaired);
    }
    final result = await _pairOrThrow(code, myName);
    _subscription?.cancel();
    if (ownSpace != null && ownSpace != result.coupleId) {
      // Content moves to the partner's space (memory photos are copied there
      // by MemoriesProvider); the old solo space is purged with the account.
      await _rememberPreviousCouple(ownSpace);
      // The own invite code points to the old space: nobody may join it now.
      await _sync.deleteInvite(ownInviteCode);
    }
    _coupleId = result.coupleId;
    return result;
  }

  Future<PairingResult> _pairOrThrow(String code, String myName) async {
    try {
      return await _sync.pairWithInviteCode(
        inviteCode: code,
        myName: myName,
        fcmToken: NotificationService.instance.fcmToken,
      );
    } on PairingException {
      rethrow;
    } catch (e) {
      debugPrint('Pairing error: $e');
      throw const PairingException(PairingError.unavailable);
    }
  }

  /// Finds the space of an account that signed in on a new phone. Returns
  /// `null` when the account has none.
  Future<({Map<String, dynamic> data, String? inviteCode})?> restore() async {
    final found = await _sync.findMyCouple();
    if (found == null || _sync.currentUid == null) return null;
    final inviteCode = await _sync.findMyInviteCode();
    _coupleId = found.coupleId;
    _inviteEnsured = inviteCode != null;
    return (data: found.data, inviteCode: inviteCode);
  }

  /// Starts the real-time listener for the current space.
  void listen(void Function(Map<String, dynamic> data) onUpdate) {
    final id = _coupleId;
    if (id == null) return;
    _subscription?.cancel();
    _subscription = _sync.listenToCouple(coupleId: id, onUpdate: onUpdate);
  }

  /// Writes shared fields for both partners; does nothing without a space.
  void push(Map<String, dynamic> fields) {
    final id = _coupleId;
    if (id != null) unawaited(_sync.updateCouple(id, fields));
  }

  /// Who else is in the space, or `null` when this user is not a member.
  ({String? partnerId, String? partnerName})? readMembers(Map<String, dynamic> data) {
    final myUid = _sync.currentUid;
    final members = List<String>.from(data['memberIds'] as List? ?? const []);
    if (myUid == null || !members.contains(myUid)) return null;

    _mySeat = data['user1Id'] == myUid ? 'user1' : 'user2';
    final partnerId = members.where((m) => m != myUid).firstOrNull;
    final partnerName = partnerId == null
        ? null
        : (data['user1Id'] == partnerId ? data['user1Name'] : data['user2Name']) as String?;
    return (partnerId: partnerId, partnerName: partnerName);
  }

  /// Returns whether the value changed.
  bool applyPairedSince(Map<String, dynamic> data) {
    final pairedAt = parseCloudTime(data['pairedAt']);
    if (pairedAt == _pairedSince) return false;
    _pairedSince = pairedAt;
    return true;
  }

  /// Returns whether the value changed.
  bool applyInvitePaused(Map<String, dynamic> data) {
    final paused = data['invitePaused'] == true;
    if (paused == _invitePaused) return false;
    _invitePaused = paused;
    return true;
  }

  /// Alone in this space (new user or partner left): keeps the invite code
  /// pointing here so a partner can join, unless the old content must be
  /// dealt with first.
  void ensureInviteOnce({required String inviteCode, required String ownerName}) {
    if (_inviteEnsured || _invitePaused || _coupleId == null) return;
    _inviteEnsured = true;
    unawaited(publishInvite(inviteCode: inviteCode, ownerName: ownerName));
  }

  Future<void> publishInvite({required String inviteCode, required String ownerName}) async {
    final id = _coupleId;
    if (id == null) return;
    await _sync.ensureInvite(inviteCode: inviteCode, coupleId: id, ownerName: ownerName);
  }

  /// Deletes the shared content and photos but keeps the space.
  Future<void> clearContent() async {
    final id = _coupleId;
    if (id == null) return;
    await _data.deleteAll(id);
    await PhotoStorage.deleteCoupleFolder(id);
    await _sync.updateCouple(id, {
      'reunionDate': null,
      'reunionLocation': null,
      'reunionUpdatedBy': FieldValue.delete(),
      'lastThinkingOfYou': FieldValue.delete(),
    });
  }

  /// Lets new partners join again after the previous one left.
  Future<void> reopenInvites() async {
    final id = _coupleId;
    if (id == null) return;
    await _sync.updateCouple(id, {'invitePaused': false});
    _invitePaused = false;
    _inviteEnsured = true;
  }

  /// Leaves the couple; the partner keeps the shared space. Throws when
  /// leaving fails; the state is then left untouched.
  Future<void> leave() async {
    final id = _coupleId;
    if (id != null) {
      // A future partner of the one who stays must not see these answers.
      await _deleteMyAnswers(id);
      await _sync.leaveCouple(id);
    }
    _subscription?.cancel();
    _invitePaused = false;
    _coupleId = null;
    _inviteEnsured = false;
  }

  /// Account deletion: leaves the couple when there is a partner, otherwise
  /// deletes the whole space, then the old solo spaces and the invite code.
  /// Returns `false` when it had to stop before the space was dealt with.
  Future<bool> deleteMySpaces(String inviteCode) async {
    final prefs = await SharedPreferences.getInstance();
    final id = _coupleId;
    if (id != null) {
      final members = await _sync.memberCount(id);
      // Unknown: never risk wiping the partner's shared content.
      if (members == null) return false;
      if (members > 1) {
        await _deleteMyAnswers(id);
        try {
          await _sync.leaveCouple(id);
        } catch (_) {
          return false;
        }
      } else {
        await _purge(id);
      }
    }
    _subscription?.cancel();
    for (final previous in prefs.getStringList(_previousCouplesKey) ?? const <String>[]) {
      if (previous != id) await _purge(previous);
    }
    await _sync.deleteInvite(inviteCode);
    return true;
  }

  /// Forgets the space on this phone (after the account was deleted).
  void reset() {
    _coupleId = null;
    _inviteEnsured = false;
    _mySeat = null;
    _invitePaused = false;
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

  Future<void> _rememberPreviousCouple(String coupleId) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_previousCouplesKey) ?? [];
    if (!list.contains(coupleId)) {
      await prefs.setStringList(_previousCouplesKey, [...list, coupleId]);
    }
  }

  /// Deletes a couple space this user is the last member of.
  Future<void> _purge(String coupleId) async {
    try {
      await _data.deleteAll(coupleId);
      await PhotoStorage.deleteCoupleFolder(coupleId);
      await _sync.deleteCouple(coupleId);
    } catch (e) {
      debugPrint('Purge couple space $coupleId error: $e');
    }
  }

  void dispose() => _subscription?.cancel();
}
