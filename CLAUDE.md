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
- Plan, kontrol ve test listeleri: `belgeler/` (web sitesi olan `docs/` içine konmaz)
- Konsolda yapılacak mağaza adımları: `belgeler/MAGAZA_KONTROL_LISTESI.md`

# Komutlar
```bash
flutter analyze
flutter test
cd functions && npm test
cd security-tests && npm test   # emülatör, JDK 21+
```

# Kurallar
- `premiumUntil` alanlarını yalnızca sunucu yazar; istemciden yazdırma.
- `firestore.rules` ya da `storage.rules` değişirse `security-tests` çalıştırmak gerekir; emülatör bilgisayarı yavaşlattığı için önce Sude'ye sor.
- Commit mesajları Türkçe, kısa ve anlaşılır olsun. Başına `fix:`, `duzeltme:`, `ozellik:` gibi ön ek konmaz. Örnek: `Küçük yazıları 11 pt'ye çıkar`

# Son kararlar
- 2026-10-25: Paywall'da isteğe bağlı ömür boyu plan var.
- 2026-10-25: Firebase App Check etkin.
- 2026-10-25: 3. anıdan sonra bir kez uygulama içi değerlendirme isteniyor.
- 2026-10-26: Uygulama partnersiz de kullanılabiliyor; paywall eşleşmeden sonra gösteriliyor.
- 2026-10-26: Yaş sınırı 18+.
- 2026-11-03: En küçük yazı 11 pt, yazılarda en az 4.5:1 kontrast (Apple HIG). İkincil yazı rengi için `AppColors.textSecondaryOf(context)`.
- 2026-11-26: Günün sorusu UTC gününe göre.
- 2026-11-26: Partner ayrılınca davet kilitlenir; kalan kişi eski içerik için "koru" ya da "temiz başla" seçer.
- 2026-11-26: Bildirimlerde isim yerine "Sevgilin" yazar.
- 2026-11-26: Eşleşmeden sonraki paywall en az 6 saat sonra gösterilir.
- 2026-11-26: Quiz ve "Hangimiz daha" günde 1 soru verir; iki taraf cevaplamadan soru değişmez. Ücretsiz: Başlangıç paketi, Premium: tüm paketler.
- 2026-11-27: Tepkiler ❤️ 😂 🥹 😍 🔥 ve 140 karakterlik yorum; tepki gelince push gider.
- 2026-11-27: "Hatırlat" günde 1 kez; hazır sinyaller kalple aynı günlük hakkı paylaşır.
- 2026-11-27: "Tamamlananlar" bildirimi varsayılan kapalı.
- 2026-11-27: Çevrimdışı bandı paketsiz, Firestore bilgisiyle çalışır.
- 2026-11-27: Zaman kapsülü metni açılana kadar sunucuda (`sealed`) tutulur.
- 2026-11-27: Anı sayısı ve aylık kapsül limiti yalnızca uygulamada kontrol edilir; anı başına foto sınırı kurallarda da var.
- 2026-11-28: Her açılışta güncelleme kontrolü; sürümler Remote Config'te (`latest_version_ios/android` "Sonra" denebilir, `min_version_ios/android` zorunlu). Yayından sonra elle güncellenir.
- 2026-11-28: Puan isteği ilk kez 3. anıdan sonra, sonra açılışta en az 7 gün arayla; puan verildiğini sistem söylemediği için mağaza kotaları durdurur.
- 2026-12-04: Ömür boyu plan seçiliyken "otomatik yenilenir" yerine tek seferlik ödeme metni çıkar; şartlar sayfası da ömür boyu satın almayı anlatır.
- 2026-12-04: Ayrılan ya da hesabını silen kişinin çift belgesindeki kişisel anahtarları ve profil fotoğrafı dosyası silinir (`MEMBER_KEYED_FIELDS`).
- 2026-12-04: Anı başına foto sınırı (3/20) Remote Config'te değiştirilmez; aynı sayılar `firestore.rules` içinde sabit.
- 2026-12-04: Film/dizi listesinde platform seçilmez ve gösterilmez.
- 2026-12-04: Emülatörlü test yazılmaz; emülatör gerektiren komutlar sorulmadan çalıştırılmaz.
- 2026-12-11: Planlar > Takvim'de ay görünümü var (paketsiz). Buluşma, yıl dönümü, doğum günleri, geri sayımlar, kapsül açılışları ve (aynı evde modunda) görev son tarihleri kendiliğinden listelenir; yalnızca elle eklenen etkinlikler buradan silinir.
- 2026-12-18: Kodla katılan kişiye tarih ve mod sorulmaz; ad ve doğum tarihinden sonra doğrudan kodla katılır.
- 2026-12-18: Buluşma saatinden 2 saat sonra iki tarafa "Buluşmanız nasıl geçti?" anı bildirimi gider; anı fotoğrafları arka planda yüklenir.
- 2026-12-29: Testler her PR'da GitHub'da çalışır (`.github/workflows/testler.yml`): Flutter, Functions ve kural testleri. Emülatör yalnızca orada kendiliğinden çalışır; bu bilgisayarda yine önce sorulur.
