import 'package:ciftapp/core/services/couple_connection.dart';
import 'package:ciftapp/core/services/couple_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_couple_data_store.dart';
import 'fakes/fake_couple_sync.dart';

class _BrokenSync extends FakeCoupleSyncService {
  @override
  Future<PairingResult> pairWithInviteCode({
    required String inviteCode,
    required String myName,
    String? fcmToken,
  }) async =>
      throw StateError('no network');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const myCode = 'CFT-MYMYMY';
  const partnerCode = 'CFT-ABCDEF';
  late FakeCoupleSyncService sync;
  late CoupleConnection couple;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sync = FakeCoupleSyncService();
    sync.couples['cpl_p'] = {
      'user1Id': 'partner',
      'user1Name': 'Ayşe',
      'user2Id': null,
      'user2Name': null,
      'memberIds': ['partner'],
    };
    sync.invites[partnerCode] = {'coupleId': 'cpl_p', 'ownerId': 'partner', 'ownerName': 'Ayşe'};
    couple = CoupleConnection(sync, FakeCoupleDataStore(FakeCloud()));
  });

  tearDown(() => couple.dispose());

  Future<bool> createSpace() => couple.createSpace(
        inviteCode: myCode,
        userName: 'Ben',
        mode: 'long_distance',
        startDate: DateTime(2024),
      );

  Future<PairingResult> join() => couple.join(code: partnerCode, myName: 'Ben', ownInviteCode: myCode);

  test('generated invite codes are valid', () {
    for (var i = 0; i < 50; i++) {
      expect(CoupleConnection.isInviteCode(CoupleConnection.generateInviteCode()), isTrue);
    }
    expect(CoupleConnection.isInviteCode('CFT-00000O'), isFalse);
  });

  test('the created space is stored and loaded again', () async {
    expect(await createSpace(), isTrue);
    await couple.saveCoupleId();

    final next = CoupleConnection(sync, FakeCoupleDataStore(FakeCloud()))
      ..load(await SharedPreferences.getInstance());
    expect(next.coupleId, couple.coupleId);
  });

  test('joining a partner moves to their space and closes the own invite', () async {
    await createSpace();
    final own = couple.coupleId;
    final result = await join();

    expect(result.partnerName, 'Ayşe');
    expect(couple.coupleId, 'cpl_p');
    expect(sync.invites.containsKey(myCode), isFalse);
    expect(sync.couples.containsKey(own), isTrue); // purged with the account

    // Deleting the account also removes the old solo space.
    expect(await couple.deleteMySpaces(myCode), isTrue);
    expect(sync.couples.containsKey(own), isFalse);
    expect(sync.couples['cpl_p']!['memberIds'], ['partner']);
  });

  test('joining is refused when someone already joined the own space', () async {
    await createSpace();
    final own = couple.coupleId!;
    sync.couples[own]!['memberIds'] = ['me', 'other'];

    await expectLater(
      join(),
      throwsA(isA<PairingException>().having((e) => e.error, 'error', PairingError.alreadyPaired)),
    );
    expect(couple.coupleId, own);
  });

  test('an unexpected error becomes "unavailable" and changes nothing', () async {
    final broken = CoupleConnection(_BrokenSync(), FakeCoupleDataStore(FakeCloud()));
    await expectLater(
      broken.join(code: partnerCode, myName: 'Ben', ownInviteCode: myCode),
      throwsA(isA<PairingException>().having((e) => e.error, 'error', PairingError.unavailable)),
    );
    expect(broken.coupleId, isNull);
  });

  test('reads the partner from the couple document', () async {
    await join();
    final members = couple.readMembers(sync.couples['cpl_p']!);
    expect(members?.partnerId, 'partner');
    expect(members?.partnerName, 'Ayşe');
    expect(couple.mySeat, 'user2');

    // A document this user is not part of is ignored.
    expect(couple.readMembers({'memberIds': ['x', 'y']}), isNull);
  });

  test('leaving forgets the space and pauses invites for the one who stays', () async {
    await join();
    await couple.leave();

    expect(couple.coupleId, isNull);
    expect(sync.couples['cpl_p']!['memberIds'], ['partner']);
    expect(sync.couples['cpl_p']!['invitePaused'], isTrue);
  });

  test('a paused space is not offered to new partners until reopened', () async {
    await createSpace();
    sync.invites.clear();
    final fresh = CoupleConnection(sync, FakeCoupleDataStore(FakeCloud()));
    await couple.saveCoupleId();
    fresh.load(await SharedPreferences.getInstance());

    expect(fresh.applyInvitePaused({'invitePaused': true}), isTrue);
    fresh.ensureInviteOnce(inviteCode: myCode, ownerName: 'Ben');
    expect(sync.invites, isEmpty);

    await fresh.reopenInvites();
    expect(fresh.invitePaused, isFalse);
    await fresh.publishInvite(inviteCode: myCode, ownerName: 'Ben');
    expect(sync.invites.containsKey(myCode), isTrue);
  });

  test('nothing is deleted when the member count is unknown', () async {
    await createSpace();
    sync.failMemberCount = true;
    expect(await couple.deleteMySpaces(myCode), isFalse);
    expect(sync.couples.containsKey(couple.coupleId), isTrue);
    expect(sync.invites.containsKey(myCode), isTrue);
  });
}
