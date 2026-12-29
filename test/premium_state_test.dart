import 'package:ciftapp/core/premium/premium_state.dart';
import 'package:ciftapp/core/services/purchase_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_purchase_gateway.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  late FakePurchaseGateway purchases;
  late PremiumState premium;
  late int notified;

  Future<void> build(Map<String, Object> stored, {PremiumStatus? status}) async {
    SharedPreferences.setMockInitialValues(stored);
    purchases = FakePurchaseGateway(status: status);
    premium = PremiumState(purchases, currentUid: () => 'me');
    premium.load(await SharedPreferences.getInstance());
    notified = 0;
    premium.addListener(() => notified++);
  }

  Map<String, dynamic> shared(Duration fromNow, String owner) => {
        'premiumUntil': Timestamp.fromDate(DateTime.now().add(fromNow)),
        'premiumOwner': owner,
      };

  tearDown(() => premium.dispose());

  test('starts from the stored values without notifying', () async {
    await build({'ciftapp_is_premium': true});
    expect(premium.isActive, isTrue);
    expect(notified, 0);
  });

  test('keeps the stored value when the store cannot be reached', () async {
    await build({'ciftapp_is_premium': true}, status: null);
    premium.connect();
    await settle();
    expect(premium.isActive, isTrue);
  });

  test('store changes are applied and stored', () async {
    await build({}, status: PremiumStatus.inactive);
    premium.connect();
    await settle();
    purchases.controller.add(const PremiumStatus(isActive: true, productId: 'yanyana_yearly'));
    await settle();

    expect(premium.isActive, isTrue);
    expect(premium.subscription?.productId, 'yanyana_yearly');
    expect(notified, greaterThan(0));
    expect((await SharedPreferences.getInstance()).getBool('ciftapp_is_premium'), isTrue);
  });

  test('a purchase unlocks premium right away', () async {
    await build({});
    await premium.markPurchased();
    expect(premium.isActive, isTrue);
    expect((await SharedPreferences.getInstance()).getBool('ciftapp_is_premium'), isTrue);
  });

  test("the partner's premium is shared and can be cleared", () async {
    await build({});
    await premium.applyCouple(shared(const Duration(days: 30), 'partner'));
    expect(premium.isActive, isTrue);
    expect(premium.isFromPartner, isTrue);
    expect(premium.coupleUntil, isNotNull);

    premium.clearCouple();
    expect(premium.isActive, isFalse);
    expect(premium.coupleUntil, isNull);
  });

  test('an expired shared premium does not count', () async {
    await build({});
    await premium.applyCouple(shared(const Duration(days: -1), 'partner'));
    expect(premium.isActive, isFalse);
    expect(premium.coupleUntil, isNull);
  });

  test('shared premium paid by this user is not from the partner', () async {
    await build({});
    await premium.applyCouple(shared(const Duration(days: 30), 'me'));
    expect(premium.isActive, isTrue);
    expect(premium.isFromPartner, isFalse);
  });

  test('logs in to the store once and again after logging out', () async {
    await build({'ciftapp_is_premium': true});
    premium.logIn('me');
    premium.logIn('me');
    expect(purchases.logIns, ['me']);

    await premium.logOut();
    expect(purchases.logOuts, 1);
    expect(premium.isActive, isFalse);
    expect(premium.subscription, isNull);

    premium.logIn('me');
    expect(purchases.logIns, ['me', 'me']);
  });
}
