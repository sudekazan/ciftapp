import 'package:ciftapp/core/providers/dreams_provider.dart';
import 'package:ciftapp/core/providers/memories_provider.dart';
import 'package:ciftapp/core/providers/plans_provider.dart';
import 'package:ciftapp/core/providers/together_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_couple_data_store.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeCloud cloud;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    cloud = FakeCloud();
  });

  test('"on this day" lists earlier years of today, newest first; Feb 29 shows on Feb 28', () async {
    final p = MemoriesProvider(store: FakeCoupleDataStore(cloud, uid: 'a'));
    await p.ready;
    p.addMemory(title: 'İki yıl önce', note: '', date: DateTime(2024, 11, 27, 20));
    p.addMemory(title: 'Geçen yıl', note: '', date: DateTime(2025, 11, 27));
    p.addMemory(title: 'Bugün', note: '', date: DateTime(2026, 11, 27));
    p.addMemory(title: 'Dün', note: '', date: DateTime(2025, 11, 26));
    p.addMemory(title: 'Artık gün', note: '', date: DateTime(2024, 2, 29));

    expect(p.onThisDay(DateTime(2026, 11, 27)).map((m) => m.title), ['Geçen yıl', 'İki yıl önce']);
    expect(p.onThisDay(DateTime(2027, 2, 28)).map((m) => m.title), ['Artık gün']);
    expect(p.onThisDay(DateTime(2028, 2, 28)), isEmpty, reason: '2028 has its own Feb 29');
    expect(p.onThisDay(DateTime(2028, 2, 29)).map((m) => m.title), ['Artık gün']);
  });

  test('watchlist: each partner rates on their own, title and note can be edited', () async {
    final mine = TogetherProvider(store: FakeCoupleDataStore(cloud, uid: 'a'));
    final partner = TogetherProvider(store: FakeCoupleDataStore(cloud, uid: 'b'));
    mine.bindCouple('cpl_1', 0);
    partner.bindCouple('cpl_1', 0);
    await settle();

    mine.addWatchlistItem('Dune', addedBy: 'Ben');
    await settle();
    final id = mine.watchlist.single.id;
    mine.rateWatchlistItem(id, 4);
    await settle();
    partner.rateWatchlistItem(id, 5);
    await settle();

    expect(mine.myRating(mine.watchlist.single), 4);
    expect(mine.partnerRating(mine.watchlist.single), 5);
    expect(partner.myRating(partner.watchlist.single), 5);

    partner.updateWatchlistItem(id, title: 'Dune: Part Two', type: 'movie', platform: 'Sinema', note: 'Ses harikaydı');
    await settle();
    final item = mine.watchlist.single;
    expect(item.title, 'Dune: Part Two');
    expect(item.note, 'Ses harikaydı');
    expect(item.platform, 'Sinema');
    expect(mine.myRating(item), 4, reason: 'editing keeps the ratings');

    mine.rateWatchlistItem(id, 0);
    await settle();
    expect(partner.partnerRating(partner.watchlist.single), 0);
  });

  test('a dream can be edited without losing its completion', () async {
    final dreams = DreamsProvider(store: FakeCoupleDataStore(cloud, uid: 'a'));
    await dreams.ready;
    dreams.addBucketItem(title: 'Paris', category: 'Seyahat ✈️', note: 'Bahar');
    final id = dreams.bucketList.single.id;
    dreams.toggleBucketItem(id);
    dreams.updateBucketItem(id, title: 'Paris ve Roma', category: 'Romantik 🍷', targetDate: '2027');

    final item = dreams.bucketList.single;
    expect(item.title, 'Paris ve Roma');
    expect(item.category, 'Romantik 🍷');
    expect(item.note, isNull);
    expect(item.targetDate, '2027');
    expect(item.isCompleted, isTrue);
    expect(item.completedDate, isNotNull);
  });

  test('shopping: quantity is kept, bought items are cleared together and can be restored', () async {
    final plans = PlansProvider(store: FakeCoupleDataStore(cloud, uid: 'a'));
    final partner = PlansProvider(store: FakeCoupleDataStore(cloud, uid: 'b'));
    plans.bindCouple('cpl_1', 0);
    partner.bindCouple('cpl_1', 0);
    await settle();

    plans.addShoppingItem('Süt', quantity: 2, addedBy: 'Ben');
    plans.addShoppingItem('Ekmek', addedBy: 'Ben');
    plans.addShoppingItem('Yumurta', quantity: 500, addedBy: 'Ben');
    await settle();
    expect(partner.shoppingList.map((s) => s.quantity), [2, 1, PlansProvider.maxQuantity]);

    final milk = plans.shoppingList.first.id;
    plans.setShoppingQuantity(milk, 3);
    plans.toggleShoppingItem(milk);
    plans.toggleShoppingItem(plans.shoppingList[1].id);
    expect(plans.boughtCount, 2);

    final removed = plans.clearBought();
    await settle();
    expect(removed.length, 2);
    expect(partner.shoppingList.map((s) => s.name), ['Yumurta']);

    plans.restoreShoppingItems(removed);
    await settle();
    expect(partner.shoppingList.map((s) => s.name), unorderedEquals(['Süt', 'Ekmek', 'Yumurta']));
    expect(partner.shoppingList.firstWhere((s) => s.name == 'Süt').quantity, 3);
  });
}
