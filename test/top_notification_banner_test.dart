import 'package:ciftapp/core/widgets/top_notification_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<BuildContext> pumpHost(WidgetTester tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (c) {
        ctx = c;
        return const Scaffold();
      }),
    ));
    return ctx;
  }

  testWidgets('shows title and body at the top, taps open, then hides', (tester) async {
    final ctx = await pumpHost(tester);
    var tapped = 0;
    TopNotificationBanner.show(ctx, title: 'Sevgilin', body: 'Bugünün sorusunu cevapladı', onTap: () => tapped++);
    await tester.pumpAndSettle();

    expect(find.text('Sevgilin'), findsOneWidget);
    expect(find.text('Bugünün sorusunu cevapladı'), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(const Key('top_notification_banner'))).dy, lessThan(100));

    await tester.tap(find.byKey(const Key('top_notification_banner')));
    await tester.pumpAndSettle();
    expect(tapped, 1);
    expect(find.text('Sevgilin'), findsNothing);
  });

  testWidgets('hides by itself after a few seconds', (tester) async {
    final ctx = await pumpHost(tester);
    TopNotificationBanner.show(ctx, title: 'Sevgilin', body: 'Yeni anı ekledi');
    await tester.pumpAndSettle();
    expect(find.text('Yeni anı ekledi'), findsOneWidget);

    await tester.pump(TopNotificationBanner.displayDuration);
    await tester.pumpAndSettle();
    expect(find.text('Yeni anı ekledi'), findsNothing);
  });

  testWidgets('a new message replaces the current one', (tester) async {
    final ctx = await pumpHost(tester);
    TopNotificationBanner.show(ctx, title: 'Bir');
    await tester.pumpAndSettle();
    TopNotificationBanner.show(ctx, title: 'İki');
    await tester.pumpAndSettle();
    expect(find.text('Bir'), findsNothing);
    expect(find.text('İki'), findsOneWidget);
    TopNotificationBanner.hide();
    await tester.pump(TopNotificationBanner.displayDuration);
  });
}
