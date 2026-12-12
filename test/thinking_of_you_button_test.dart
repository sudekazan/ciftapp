import 'package:ciftapp/core/models/pulse_kind.dart';
import 'package:ciftapp/core/providers/app_state_provider.dart';
import 'package:ciftapp/features/home/widgets/thinking_of_you_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_couple_sync.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeCoupleSyncService backend;
  late AppStateProvider state;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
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

  Future<void> pumpButton(WidgetTester tester) async {
    state = AppStateProvider(sync: backend);
    await tester.runAsync(() async {
      await settle();
      await state.pairWithCode('CFT-ABCDEF');
      await settle();
    });
    await tester.pumpWidget(ChangeNotifierProvider<AppStateProvider>.value(
      value: state,
      child: const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ThinkingOfYouButton()))),
    ));
    await tester.pump();
  }

  Future<void> finishTimers(WidgetTester tester) => tester.pump(const Duration(seconds: 5));

  testWidgets('the first signal does not make the card taller', (tester) async {
    await pumpButton(tester);
    final card = find.byType(ThinkingOfYouButton);
    final before = tester.getSize(card).height;

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('pulse_morning')));
      await settle();
    });
    await tester.pump();

    expect(backend.pulseKinds.last, 'morning');
    expect(find.text('Gönderildi: Günaydın ☀️'), findsWidgets);
    expect(tester.getSize(card).height, before);
    await finishTimers(tester);
  });

  testWidgets('good night is answered with good night, other signals with a heart', (tester) async {
    await pumpButton(tester);

    state.receivePartnerThinkingOfYou(kind: PulseKind.night);
    await tester.pump();
    await tester.pump();

    Finder inDialog(String text) => find.descendant(of: find.byType(AlertDialog), matching: find.text(text));
    expect(inDialog('Ayşe sana iyi geceler dedi 🌙'), findsOneWidget);
    expect(find.text('Sen de ona iyi geceler demek ister misin?'), findsOneWidget);
    expect(find.text('Sana da iyi geceler'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('pulse_reply')));
      await settle();
    });
    await tester.pump();
    expect(backend.pulseKinds.last, 'night');
    await finishTimers(tester);

    state.receivePartnerThinkingOfYou(kind: PulseKind.hug, at: DateTime.now().add(const Duration(seconds: 10)));
    await tester.pump();
    await tester.pump();
    expect(find.text('Ben de Seni Düşünüyorum 💖'), findsOneWidget);
  });

  testWidgets('the reply button stays on one line in a narrow dialog', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpButton(tester);

    state.receivePartnerThinkingOfYou(kind: PulseKind.heart);
    await tester.pump();
    await tester.pump();

    final button = tester.getRect(find.byKey(const Key('pulse_reply')));
    final label = tester.getRect(find.text('Ben de Seni Düşünüyorum 💖')); // ekrandaki (küçültülmüş) yeri
    expect(label.left, greaterThanOrEqualTo(button.left));
    expect(label.right, lessThanOrEqualTo(button.right));
    expect(label.height, lessThan(30), reason: 'one line, not wrapped to a second one');
  });
}
