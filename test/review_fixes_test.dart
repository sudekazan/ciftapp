import 'package:ciftapp/core/models/memory_item.dart';
import 'package:ciftapp/core/providers/app_state_provider.dart';
import 'package:ciftapp/core/providers/together_provider.dart';
import 'package:ciftapp/core/services/couple_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_couple_data_store.dart';
import 'fakes/fake_couple_sync.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

FakeCoupleSyncService _backendWithPartnerSpace() {
  final backend = FakeCoupleSyncService(uid: 'partner');
  backend.couples['cpl_p'] = {
    'user1Id': 'partner', 'user1Name': 'Ayşe', 'user2Id': null, 'user2Name': null,
    'memberIds': ['partner'],
  };
  backend.invites['CFT-ABCDEF'] = {'coupleId': 'cpl_p', 'ownerId': 'partner', 'ownerName': 'Ayşe'};
  backend.uid = 'me';
  return backend;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('account deletion stops when the member count cannot be read', () async {
    final backend = _backendWithPartnerSpace();
    final cloud = FakeCloud();
    cloud.col('cpl_p', 'memories')['m1'] = {'id': 'm1', 'title': 'Ortak'};
    final state = AppStateProvider(sync: backend, data: FakeCoupleDataStore(cloud, uid: 'me'));
    await settle();
    await state.pairWithCode('CFT-ABCDEF');
    await settle();

    backend.failMemberCount = true;
    expect(await state.deleteAccount(), DeleteAccountResult.failed);
    expect(cloud.col('cpl_p', 'memories'), contains('m1'));
    expect(backend.deletedUsers, isEmpty);
    expect(state.coupleId, 'cpl_p');
  });

  test('account deletion is cancelled when the re-authentication is cancelled', () async {
    final backend = _backendWithPartnerSpace();
    final state = AppStateProvider(sync: backend, data: FakeCoupleDataStore(FakeCloud(), uid: 'me'));
    await settle();
    expect(await state.deleteAccount(reauthenticate: () async => false), DeleteAccountResult.cancelled);
    expect(backend.deletedUsers, isEmpty);
  });

  test('leaving removes my answers and pauses invites for the one who stays', () async {
    final backend = _backendWithPartnerSpace();
    final cloud = FakeCloud();
    cloud.col('cpl_p', 'quiz')['q1'] = {'me': 2, 'partner': 1};
    final state = AppStateProvider(sync: backend, data: FakeCoupleDataStore(cloud, uid: 'me'));
    await settle();
    await state.pairWithCode('CFT-ABCDEF');
    await settle();

    await state.unpairCouple();
    await settle();

    expect(cloud.col('cpl_p', 'quiz')['q1'], {'partner': 1});
    expect(backend.couples['cpl_p']!['invitePaused'], isTrue);
    // A newcomer cannot join until the remaining partner decides.
    backend.uid = 'newcomer';
    await expectLater(
      backend.pairWithInviteCode(inviteCode: 'CFT-ABCDEF', myName: 'Can'),
      throwsA(isA<PairingException>()),
    );
  });

  test('the one who stays can start fresh before inviting again', () async {
    final backend = _backendWithPartnerSpace();
    backend.uid = 'partner';
    backend.couples['cpl_p']!
      ..['invitePaused'] = true
      ..['reunionDate'] = '2030-01-01T00:00:00.000';
    final cloud = FakeCloud();
    cloud.col('cpl_p', 'memories')['m1'] = {'id': 'm1', 'title': 'Eski'};
    SharedPreferences.setMockInitialValues({
      'ciftapp_setup_completed': true,
      'ciftapp_couple_id': 'cpl_p',
      'ciftapp_invite_code': 'CFT-ABCDEF',
    });
    final state = AppStateProvider(sync: backend, data: FakeCoupleDataStore(cloud, uid: 'partner'));
    await settle();
    expect(state.invitePaused, isTrue);

    await state.resumeInvites(keepContent: false);

    expect(cloud.col('cpl_p', 'memories'), isEmpty);
    expect(backend.couples['cpl_p']!['invitePaused'], isFalse);
    expect(state.invitePaused, isFalse);
    expect(state.currentUser.nextReunionDate, isNull);
  });

  test('pairing is refused when a partner already joined my own space', () async {
    final backend = _backendWithPartnerSpace();
    final state = AppStateProvider(sync: backend, data: FakeCoupleDataStore(FakeCloud(), uid: 'me'));
    await settle();
    await state.completeInitialSetup(name: 'Ben', mode: state.currentUser.mode);
    await settle();
    final mine = state.coupleId!;
    backend.couples[mine]!['memberIds'] = ['me', 'someone'];

    await expectLater(state.pairWithCode('CFT-ABCDEF'), throwsA(isA<PairingException>()));
  });

  test('after pairing with a code the old own invite no longer works', () async {
    final backend = _backendWithPartnerSpace();
    final state = AppStateProvider(sync: backend, data: FakeCoupleDataStore(FakeCloud(), uid: 'me'));
    await settle();
    await state.completeInitialSetup(name: 'Ben', mode: state.currentUser.mode);
    await settle();
    final myCode = state.currentUser.inviteCode;
    expect(backend.invites, contains(myCode));

    await state.pairWithCode('CFT-ABCDEF');
    expect(backend.invites, isNot(contains(myCode)));
  });

  test('a removed reunion is applied on the partner phone', () async {
    final backend = _backendWithPartnerSpace();
    final state = AppStateProvider(sync: backend, data: FakeCoupleDataStore(FakeCloud(), uid: 'me'));
    await settle();
    await state.pairWithCode('CFT-ABCDEF');
    backend.remoteUpdate('cpl_p', {'reunionDate': '2030-01-01T00:00:00.000'});
    await settle();
    expect(state.currentUser.nextReunionDate, isNotNull);

    backend.remoteUpdate('cpl_p', {'reunionDate': null, 'reunionLocation': null});
    await settle();
    expect(state.currentUser.nextReunionDate, isNull);
  });

  test('profile photos are shared through the couple document', () async {
    final backend = _backendWithPartnerSpace();
    final state = AppStateProvider(sync: backend, data: FakeCoupleDataStore(FakeCloud(), uid: 'me'));
    await settle();
    await state.pairWithCode('CFT-ABCDEF');
    await state.setMyPhoto('https://example.com/me.jpg');
    backend.remoteUpdate('cpl_p', {
      'photos': {...?(backend.couples['cpl_p']!['photos'] as Map<String, dynamic>?), 'partner': 'https://example.com/p.jpg'},
    });
    await settle();
    expect((backend.couples['cpl_p']!['photos'] as Map)['me'], 'https://example.com/me.jpg');
    expect(state.partnerPhotoUrl, 'https://example.com/p.jpg');
  });

  test('the pulse limit survives a reinstall through the couple document', () async {
    final backend = _backendWithPartnerSpace();
    final state = AppStateProvider(sync: backend, data: FakeCoupleDataStore(FakeCloud(), uid: 'me'));
    await settle();
    await state.pairWithCode('CFT-ABCDEF');
    final today = DateTime.now().toIso8601String().substring(0, 10);
    backend.remoteUpdate('cpl_p', {
      'pulseCount': {'me': {'day': today, 'n': 99}},
    });
    await settle();
    expect(state.pulsesSentToday, 99);
    expect(state.canSendPulse, isFalse);
  });

  test('both partners get the same daily question (UTC day)', () async {
    final cloud = FakeCloud();
    final a = TogetherProvider(store: FakeCoupleDataStore(cloud, uid: 'a'));
    a.bindCouple('cpl_1', 0);
    await settle();
    final now = DateTime.now().toUtc();
    expect(a.todaysQuestion.date, DateTime.utc(now.year, now.month, now.day));
  });

  test('special days count whole days and yearly days repeat', () {
    final now = DateTime(2026, 6, 10, 15);
    final today = CountdownEvent(id: '1', titleTr: 'a', titleEn: 'a', targetDate: DateTime(2026, 6, 10));
    final tomorrow = CountdownEvent(id: '2', titleTr: 'a', titleEn: 'a', targetDate: DateTime(2026, 6, 11));
    final birthday = CountdownEvent(
      id: '3', titleTr: 'a', titleEn: 'a', targetDate: DateTime(1995, 3, 1), repeat: CountdownRepeat.yearly);
    expect(today.isToday(now), isTrue);
    expect(today.isPastAt(now), isFalse);
    expect(tomorrow.daysUntil(now), 1);
    expect(birthday.nextOccurrence(now), DateTime.utc(2027, 3, 1));
  });

  test('monthly and weekly special days come back and never show as passed', () {
    CountdownEvent day(DateTime date, CountdownRepeat repeat) =>
        CountdownEvent(id: 'x', titleTr: 'a', titleEn: 'a', targetDate: date, repeat: repeat);
    final now = DateTime(2026, 6, 10, 15);
    // Monthiversary on the 14th: this month's is still ahead.
    expect(day(DateTime(2025, 2, 14), CountdownRepeat.monthly).nextOccurrence(now), DateTime.utc(2026, 6, 14));
    // On the 5th it already passed this month: next month's.
    expect(day(DateTime(2025, 2, 5), CountdownRepeat.monthly).nextOccurrence(now), DateTime.utc(2026, 7, 5));
    // The 31st in a 30-day month is its last day.
    expect(day(DateTime(2026, 1, 31), CountdownRepeat.monthly).nextOccurrence(DateTime(2026, 6, 2)), DateTime.utc(2026, 6, 30));
    // Monthly days that start later wait for their first date.
    expect(day(DateTime(2026, 9, 1), CountdownRepeat.monthly).nextOccurrence(now), DateTime.utc(2026, 9, 1));
    // 10 June 2026 is a Wednesday; a Friday weekly day comes in 2 days, a Wednesday one is today.
    expect(day(DateTime(2026, 5, 1), CountdownRepeat.weekly).daysUntil(now), 2);
    expect(day(DateTime(2026, 5, 6), CountdownRepeat.weekly).isToday(now), isTrue);
    expect(day(DateTime(2026, 1, 1), CountdownRepeat.monthly).isPastAt(now), isFalse);
  });
}
