import 'package:ciftapp/core/models/pulse_kind.dart';
import 'package:ciftapp/core/providers/app_state_provider.dart';
import 'package:ciftapp/core/providers/plans_provider.dart';
import 'package:ciftapp/core/providers/reactions_provider.dart';
import 'package:ciftapp/core/providers/together_provider.dart';
import 'package:ciftapp/core/widgets/reaction_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_couple_data_store.dart';
import 'fakes/fake_couple_sync.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

String _day(DateTime d) => d.toIso8601String().substring(0, 10);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeCloud cloud;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    cloud = FakeCloud();
  });

  group('reactions', () {
    test('an emoji and a comment reach the partner; tapping again removes the emoji', () async {
      final mine = ReactionsProvider(store: FakeCoupleDataStore(cloud, uid: 'a'));
      final partner = ReactionsProvider(store: FakeCoupleDataStore(cloud, uid: 'b'));
      mine.bindCouple('cpl_1', 0);
      partner.bindCouple('cpl_1', 0);
      await settle();

      mine.toggleEmoji(ReactionTarget.memory, 'm1', '😍');
      mine.setComment(ReactionTarget.memory, 'm1', '  Ne güzel gündü  ');
      await settle();

      expect(partner.partners(ReactionTarget.memory, 'm1')?.emoji, '😍');
      expect(partner.partners(ReactionTarget.memory, 'm1')?.comment, 'Ne güzel gündü');
      expect(partner.mine(ReactionTarget.memory, 'm1'), isNull);
      expect(cloud.col('cpl_1', 'reactions').keys, ['memory_m1']);

      mine.toggleEmoji(ReactionTarget.memory, 'm1', '😍');
      await settle();
      expect(partner.partners(ReactionTarget.memory, 'm1')?.emoji, isNull);
      expect(partner.partners(ReactionTarget.memory, 'm1')?.comment, 'Ne güzel gündü');

      mine.toggleEmoji(ReactionTarget.memory, 'm1', '💩');
      expect(mine.mine(ReactionTarget.memory, 'm1')?.emoji, isNull, reason: 'only the five emojis');

      mine.setComment(ReactionTarget.memory, 'm1', 'x' * 300);
      expect(mine.mine(ReactionTarget.memory, 'm1')?.comment?.length, ReactionsProvider.commentMax);
    });

    test('a love note shows "read" once the partner opened it', () async {
      final author = ReactionsProvider(store: FakeCoupleDataStore(cloud, uid: 'a'));
      final reader = ReactionsProvider(store: FakeCoupleDataStore(cloud, uid: 'b'));
      author.bindCouple('cpl_1', 0);
      reader.bindCouple('cpl_1', 0);
      await settle();

      expect(author.seenByPartner('n1'), isFalse);
      author.markSeen('n1'); // the author re-reading their own note does not count
      await settle();
      expect(author.seenByPartner('n1'), isFalse);

      reader.markSeen('n1');
      await settle();
      expect(author.seenByPartner('n1'), isTrue);
      expect(author.partners(ReactionTarget.note, 'n1'), isNull, reason: 'a read receipt is not a reaction');
    });
  });

  test('answer streak counts the days both answered, also before today is finished', () async {
    final mine = TogetherProvider(store: FakeCoupleDataStore(cloud, uid: 'a'));
    mine.bindCouple('cpl_1', 0);
    await settle();
    final today = DateTime.now().toUtc();
    String key(int daysAgo) => 'dq_x@${_day(today.subtract(Duration(days: daysAgo)))}';
    for (final ago in [1, 2, 3, 5]) {
      cloud.col('cpl_1', 'answers')[key(ago)] = {'a': 'ben', 'b': 'o'};
    }
    cloud.col('cpl_1', 'answers')[key(4)] = {'a': 'yalnız ben'};
    cloud.emit('cpl_1', 'answers');
    await settle();
    expect(mine.answerStreak, 3, reason: 'yesterday, 2 and 3 days ago; day 4 breaks it');

    cloud.col('cpl_1', 'answers')[key(0)] = {'a': 'ben', 'b': 'o'};
    cloud.emit('cpl_1', 'answers');
    await settle();
    expect(mine.answerStreak, 4);
  });

  test('completing a task or buying an item records who did it; undoing clears it', () async {
    final plans = PlansProvider(store: FakeCoupleDataStore(cloud, uid: 'a'));
    plans.bindCouple('cpl_1', 0);
    await settle();
    plans.addTask('Fatura');
    plans.addShoppingItem('Süt', addedBy: 'Ben');
    await settle();

    plans.toggleTask(plans.tasks.single.id);
    plans.toggleShoppingItem(plans.shoppingList.single.id);
    await settle();
    expect(cloud.col('cpl_1', 'tasks').values.single['completedBy'], 'a');
    expect(cloud.col('cpl_1', 'shopping').values.single['completedBy'], 'a');

    plans.toggleTask(plans.tasks.single.id);
    await settle();
    expect(cloud.col('cpl_1', 'tasks').values.single.containsKey('completedBy'), isFalse);
  });

  group('with a paired couple', () {
    late FakeCoupleSyncService backend;

    setUp(() {
      backend = FakeCoupleSyncService(uid: 'partner');
      backend.couples['cpl_p'] = {
        'user1Id': 'partner',
        'user1Name': 'Ayşe',
        'user2Id': null,
        'user2Name': null,
        'memberIds': ['partner'],
      };
      backend.invites['CFT-ABCDEF'] = {'coupleId': 'cpl_p', 'ownerId': 'partner', 'ownerName': 'Ayşe'};
      backend.uid = 'me';
    });

    test('"remind" can be sent once a UTC day', () async {
      final state = AppStateProvider(sync: backend);
      await settle();
      expect(state.canNudgeToday, isFalse, reason: 'nobody to remind yet');
      await state.pairWithCode('CFT-ABCDEF');
      await settle();

      expect(state.canNudgeToday, isTrue);
      expect(state.sendNudge('daily'), isTrue);
      await settle();
      final nudge = (backend.couples['cpl_p']!['nudges'] as Map)['me'] as Map;
      expect(nudge['kind'], 'daily');
      expect(nudge['day'], _day(DateTime.now().toUtc()));
      expect(state.canNudgeToday, isFalse);
      expect(state.sendNudge('quiz'), isFalse);


      // The couple document is the source of truth (other device, reinstall).
      backend.remoteUpdate('cpl_p', {'nudges': {'me': {'day': '2000-01-01', 'kind': 'daily'}}});
      await settle();
      expect(state.canNudgeToday, isFalse, reason: 'an older day never re-enables today');
    });

    testWidgets('reaction emojis sit side by side in one row', (tester) async {
      final state = AppStateProvider(sync: backend);
      await tester.runAsync(() async {
        await settle();
        await state.pairWithCode('CFT-ABCDEF');
        await settle();
      });
      final reactions = ReactionsProvider(store: FakeCoupleDataStore(cloud, uid: 'me'));
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<AppStateProvider>.value(value: state),
          ChangeNotifierProvider<ReactionsProvider?>.value(value: reactions),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ReactionBar(target: ReactionTarget.answer, id: 'q1')),
        ),
      ));

      final first = tester.getRect(find.byKey(const Key('reaction_${'❤️'}')));
      final second = tester.getRect(find.byKey(const Key('reaction_${'😂'}')));
      expect(second.top, first.top);
      expect(second.left, greaterThan(first.right));
      expect(first.width, lessThan(100));
    });

    test('ready-made signals share the daily limit and carry their kind; partner count is shown', () async {
      final state = AppStateProvider(sync: backend);
      await settle();
      await state.pairWithCode('CFT-ABCDEF');
      await settle();

      expect(await state.triggerThinkingOfYou(kind: PulseKind.morning), isTrue);
      expect(backend.pulseKinds.last, 'morning');
      expect(state.pulsesSentToday, 1);

      backend.remoteUpdate('cpl_p', {
        'pulseCount': {
          'partner': {'day': DateTime.now().toIso8601String().substring(0, 10), 'n': 3},
        },
        'lastThinkingOfYou': {
          'senderId': 'partner',
          'kind': 'hug',
          'iso': DateTime.now().toUtc().toIso8601String(),
        },
      });
      await settle();
      expect(state.partnerPulsesToday, 3);
      expect(state.lastPulseKind, PulseKind.hug);
    });
  });
}
