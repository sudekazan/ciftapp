import 'package:ciftapp/core/content/question_catalog.dart';
import 'package:ciftapp/core/providers/together_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_couple_data_store.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

void main() {
  late FakeCloud cloud;
  late TogetherProvider me;
  final yesterday = _day(DateTime.now().toUtc().subtract(const Duration(days: 1)));
  final starter = QuestionCatalog.quizPacks.first.items;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cloud = FakeCloud();
    me = TogetherProvider(store: FakeCoupleDataStore(cloud, uid: 'a'));
    me.bindCouple('cpl_1', 0);
    await settle();
  });

  test('both partners see the same first question, which stays revealed today once both answered', () async {
    final partner = TogetherProvider(store: FakeCoupleDataStore(cloud, uid: 'b'));
    partner.bindCouple('cpl_1', 0);
    await settle();
    final q = me.todaysQuiz(premium: false)!;
    expect(q.id, starter.first.id);
    expect(partner.todaysQuiz(premium: false)!.id, q.id);

    me.answerQuizQuestion(q.id, 1);
    partner.answerQuizQuestion(q.id, 1);
    await settle();

    expect(me.todaysQuiz(premium: false)!.id, q.id);
    expect(me.todaysQuiz(premium: false)!.isMatch, isTrue);
    // Final once both answered.
    me.answerQuizQuestion(q.id, 2);
    expect(me.todaysQuiz(premium: false)!.mySelectedIndex, 1);
  });

  test('a question both answered yesterday gives way to the next one today', () async {
    await FakeCoupleDataStore(cloud, uid: 'b').merge('cpl_1', 'quiz', starter.first.id, {
      'a': 0, 'day_a': yesterday, 'b': 2, 'day_b': yesterday,
    });
    await settle();
    expect(me.todaysQuiz(premium: false)!.id, starter[1].id);
    expect(me.completedQuiz(premium: false).map((q) => q.id), [starter.first.id]);
  });

  test('a question only one partner answered stays the next day', () async {
    await FakeCoupleDataStore(cloud, uid: 'b').merge('cpl_1', 'quiz', starter.first.id, {'b': 2, 'day_b': yesterday});
    await settle();
    final q = me.todaysQuiz(premium: false)!;
    expect(q.id, starter.first.id);
    expect(q.partnerSelectedIndex, 2);
  });

  test('premium mixes every pack; free stays on the starter pack', () async {
    await FakeCoupleDataStore(cloud, uid: 'b').merge('cpl_1', 'quiz', starter.first.id, {
      'a': 0, 'day_a': yesterday, 'b': 0, 'day_b': yesterday,
    });
    await settle();
    expect(me.todaysQuiz(premium: true)!.id, QuestionCatalog.quizPacks[1].items.first.id);
    expect(me.todaysQuiz(premium: false)!.id, starter[1].id);
  });

  test('who-more follows the same daily rule', () async {
    final first = QuestionCatalog.whoMorePacks.first.items.first.id;
    expect(me.todaysWhoMore(premium: false)!.id, first);
    await FakeCoupleDataStore(cloud, uid: 'b').merge('cpl_1', 'whoMore', first, {
      'a': 'me', 'day_a': yesterday, 'b': 'partner', 'day_b': yesterday,
    });
    await settle();
    expect(me.todaysWhoMore(premium: false)!.id, QuestionCatalog.whoMorePacks.first.items[1].id);
    // "day_" bookkeeping is never mistaken for a partner vote.
    expect(me.completedWhoMore(premium: false).single.partnerVote, 'me');
  });
}
