# Yanyana (ciftapp)
Uzak mesafede ya da aynı evde yaşayan çiftler için ortak anı, plan ve hayal uygulaması. İki partner `CFT-XXXXXX` davet koduyla eşleşir; veriler Firebase üzerinden gerçek zamanlı paylaşılır. Özelliklerin tamamı, Firestore yapısı ve yayın öncesi kurulum: README.md.

# Teknoloji
- Flutter + Provider. Firebase: Auth, Firestore, Storage, Messaging, Remote Config, Analytics, Crashlytics, App Check.
- Giriş: Apple ve Google.
- Premium: RevenueCat, `premium` entitlement. Ürünler `yanyana_monthly`, `yanyana_yearly`, isteğe bağlı lifetime. "1 üyelik = 2 kişi".
- Dil: TR / EN, `lib/core/localization/`.
- Sunucu: `functions/` (Node): RevenueCat webhook, push bildirimleri, zaman kapsülü, silinen kullanıcı temizliği.

# Önemli dosyalar
- Ücretsiz / Premium sınırları: `lib/core/premium/limits.dart` (Remote Config'te aynı anahtar adları)
- Eşleşme ve çift belgesi: `lib/core/services/couple_sync_service.dart`
- Senkron ve yerel önbellek: `lib/core/services/couple_data_store.dart`, `synced_list.dart`
- Satın alma: `lib/core/services/purchase_service.dart`
- Güvenlik kuralları: `firestore.rules`, `storage.rules`
- Web sayfaları (GitHub Pages): `docs/` (davet, gizlilik, şartlar, destek)
- Konsolda yapılacak mağaza adımları: MAGAZA_KONTROL_LISTESI.md

# Komutlar
```bash
flutter analyze
flutter test
cd functions && npm test
cd security-tests && npm test   # emülatör, JDK 21+
```

# Kurallar
- `premiumUntil` alanlarını yalnızca sunucu yazar; istemciden yazdırma.
- `firestore.rules` ya da `storage.rules` değişirse `security-tests` çalıştır.
- Commit mesajları Türkçe, kısa ve anlaşılır olsun. Başına `fix:`, `duzeltme:`, `ozellik:` gibi ön ek konmaz. Örnek: `Küçük yazıları 11 pt'ye çıkar`

# Son kararlar
- 2026-10-25: Paywall'da isteğe bağlı ömür boyu plan var.
- 2026-10-25: Firebase App Check etkin.
- 2026-10-25: 3. anıdan sonra bir kez uygulama içi değerlendirme isteniyor.
- 2026-10-26: Uygulama partnersiz de kullanılabiliyor; paywall eşleşmeden sonra gösteriliyor.
- 2026-10-26: Yaş sınırı 18+.
- 2026-11-03: En küçük yazı 11 pt, yazılarda en az 4.5:1 kontrast (Apple HIG). İkincil yazı rengi için `AppColors.textSecondaryOf(context)`.
