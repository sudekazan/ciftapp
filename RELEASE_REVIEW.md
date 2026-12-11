# Yanyana — iOS yayın öncesi inceleme

İlk inceleme: 2026-12-03 · Son güncelleme: 2026-12-04 · Kapsam: yalnızca iOS

## Güncel durum

| Grup | Durum |
|---|---|
| 🔴 Yayını engeller (1–5) | Kod tarafı (1–4) düzeltildi. 5'in inceleme notu taslağı yazıldı; demo alanı sende. |
| 🟡 Yayından önce (6–20) | Kodla çözülenler (6–11, 13–18) düzeltildi. 12 ve 19 konsolda sende. |
| 🟢 Sonra yapılabilir (21–33) | Kodla çözülenler (23–29, 33) `a0c56f6` commit'inde, push edilmedi. 21 (`flutterfire configure`), 23 (deploy), 26 (şartlar sayfası push) sende. 30 ertelendi (emülatör yok). 22, 31, 32 yalnızca not. |

**Düzeltmelerin commit'leri:** `207caa8` (🔴 1–4), `20eaaec` (🟡 6, gizlilik özeti, inceleme notu taslağı), `cb86124` (🟡 7–11, 13–18). Üçü de **push edilmedi**.

**Son doğrulama:** `flutter analyze` temiz; 132 testin hepsi geçti; `functions` 31/31; plist ve `project.pbxproj` dosyaları `plutil -lint`'ten geçti. Xcode'da derlenmedi, telefonda denenmedi.

**Sürüm (dokunulmadı):** `pubspec.yaml` → `1.0.1+8`. Widget artık sürümü uygulamadan alıyor (`$(FLUTTER_BUILD_NAME)` / `$(FLUTTER_BUILD_NUMBER)`).

**Commit dışında kalanlar:** `ios/Runner/GoogleService-Info.plist` ve `android/app/google-services.json` (yerel değişiklik, gizli dosya). Bu rapor da git'e eklenmedi.

### İlk incelemedeki komut sonuçları

| Komut | Sonuç |
|---|---|
| `flutter analyze` | Sorun yok |
| `flutter test -r failures-only` | 128 testin hepsi geçti (~38 sn). Düzeltmelerden sonra 129 test, hepsi geçti. |
| `cd functions && npm test` | 29/29 geçti |
| `cd security-tests && npm test` (emülatör) | 27/27 geçti (~7 sn) |

---

## 🔴 Yayını engeller

1. ✅ **Paylaşım menüsünde "Resmi Kaydet" uygulamayı çökertiyordu** — `207caa8`
   `ios/Runner/Info.plist` · `lib/features/memories/screens/memory_detail_screen.dart:120`
   Anı kartı paylaşılıp "Resmi Kaydet" seçilince iOS `NSPhotoLibraryAddUsageDescription` arıyordu; yoktu, uygulama kapanıyordu.
   **Yapılan:** İzin açıklaması eklendi (TR ve EN).

2. ✅ **iOS paywall'unda ve abonelik ekranında "Google Play" yazıyordu** — `207caa8`, `20eaaec`
   `lib/core/localization/app_localizations.dart`
   Uygulama daha önce 2.3.10 (başka platform izi) yüzünden reddedilmişti.
   **Yapılan:** Otomatik yenileme metni, abonelik yönetimi ipucu ve gizlilik özeti platforma göre ayrıldı: iOS'ta yalnızca App Store, Android'de yalnızca Google Play.

3. ✅ **Hesap silindikten sonra kurulum ekranına dönülmüyordu** — `207caa8`
   `lib/features/auth/screens/initial_setup_screen.dart`
   Kurulum bitince ana ekran `pushReplacement` ile açılıyordu; aynı oturumda hesap silinince kullanıcı boş bir ana ekranda kalıyordu.
   **Yapılan:** `pushReplacement` kaldırıldı, geçişi `MaterialApp.home` yapıyor. Kurulum → silme → kurulum ekranı akışı için widget testi eklendi (`test/widget_test.dart`). Telefonda da denenmeli.

4. ✅ **Gizlilik manifestosu eksikti** — `207caa8`
   Widget `UserDefaults(suiteName:)` kullanıyor ama kendi manifestosu yoktu; ana uygulamada da App Group gerekçesi yoktu (ITMS-91053 riski).
   **Yapılan:** `ios/YanyanaDaysWidget/PrivacyInfo.xcprivacy` eklendi (`1C8F.1`). Widget klasörü Xcode'da otomatik eşleşiyor, dosya hedefe kendiliğinden giriyor. `ios/Runner/PrivacyInfo.xcprivacy` dosyasına `1C8F.1` eklendi.

5. ⏳ **İnceleme ekibi eşleşmeyi tek hesapla deneyemez** — sende
   **Yapılan:** İngilizce inceleme notu taslağı `MAGAZA_KONTROL_LISTESI.md` > "İnceleme notu taslağı" bölümüne yazıldı (`20eaaec`).
   **Kalan:** Test cihazında içi dolu, partnersiz bir demo çift alanı hazırla. `<CFT-XXXXXX>` yerine kodu yaz, notu App Store Connect > App Review Information > Notes'a yapıştır.

---

## 🟡 Yayından önce düzeltilmeli

### App Store / iOS ayarları
6. ✅ **İzin açıklamaları yalnızca Türkçeydi** — `20eaaec`
   **Yapılan:** `en.lproj/InfoPlist.strings` ve `tr.lproj/InfoPlist.strings` eklendi, Xcode projesine bağlandı. `CFBundleLocalizations` (tr, en) Info.plist'e eklendi; Türkçe proje dillerine katıldı.

7. ✅ **Bildirim izni ön ekranında "İzin Ver / Şimdi Değil" vardı** — `cb86124`
   `lib/features/main_navigation_screen.dart`
   **Yapılan:** Tek "Devam / Continue" düğmesi var. Pencere dışına dokununca kapanmıyor, ardından her zaman sistem penceresi açılıyor.

8. ✅ **iPad destekleniyordu ama düzen yalnızca dikey içindi** — `cb86124`
   **Karar:** Yalnızca iPhone (`TARGETED_DEVICE_FAMILY = 1`). Uygulama iPad'de iPhone görünümüyle açılır; iPad ekran görüntüsü gerekmez.

9. ✅ **Widget sürümü uygulamayla uyumsuzdu** — `cb86124`
   **Yapılan:** `ios/Flutter/Widget.xcconfig` eklendi; widget `MARKETING_VERSION` ve `CURRENT_PROJECT_VERSION` değerlerini Flutter'dan alıyor (1.0.1 / 8).

10. ✅ **Widget yalnızca iOS 26.2 ve üstünde görünüyordu** — `cb86124`
    **Yapılan:** Widget'ın en düşük iOS sürümü 17.0 oldu. Kullanılmayan Control şablonuna `@available(iOS 18.0, *)` eklendi, dosya silinmedi. Xcode'da derlenmesi kontrol edilmeli.

11. ✅ **Gizlilik manifestosu App Privacy beyanıyla aynı değildi** — `cb86124`
    **Yapılan:** E-posta adresi ve doğum günü için "Diğer veri" eklendi (kullanıcıyla ilişkili, takip yok, amaç uygulama işlevi).

12. ⏳ **Destek e-postasının alan adında MX kaydı yok** — sende
    `lib/core/constants/app_links.dart:11`
    **Karar:** Adres aynı kalacak (`destek@yanyana.app`). `yanyana.app` için e-posta yönlendirmesini sen kuracaksın (ör. Cloudflare Email Routing ya da alan adı firmanın yönlendirmesi). Kurulana kadar uygulamadaki "Destek" düğmesi ve gizlilik politikasındaki adres e-posta almıyor.

### Arayüz
13. ✅ **Klavye açıkken kaydırılamayan diyaloglar** — `cb86124`
    **Yapılan:** Görev, alışveriş, özel gün ve buluşma diyalogları `scrollable: true` oldu.

14. ✅ **Buluşma diyaloğu başlığı taşabiliyordu** — `cb86124`
    **Yapılan:** Başlık metni sığmazsa alt satıra geçiyor.

15. ✅ **Büyük yazı boyutunda taşmalar** — `cb86124`
    **Yapılan:** Saat dilimi listesi küçük ekranda kısalıyor. Ana sayfa kartlarındaki yazılar ve paywall'daki gizlilik/şartlar linkleri sığmazsa alt satıra iniyor. `textScaler` sınırı konmadı. Telefonda en büyük yazıyla denenmeli.

16. ✅ **Metin alanlarında uzunluk sınırı yoktu** — `cb86124`
    **Yapılan:** 20 metin alanına sayaç göstermeden sınır kondu. Değerler tek yerde: `lib/core/constants/text_limits.dart` (isim 30, başlık 60, yer 80, etiket 30, uzun metin 1000).

### Erişilebilirlik (4,5:1 kontrast kararı)
17–18. ✅ **Küçük yazılarda düşük kontrast** — `cb86124`
    **Yapılan:** Yalnızca küçük yazıların tonu değişti; arka plan, düğme ve marka renkleri aynı kaldı. Yeni yardımcılar `AppColors.primaryTextOf`, `secondaryTextOf` ve `accentTealTextOf` (`lib/core/constants/app_colors.dart`).

| Yazı | Önce | Açık tema | Koyu tema |
|---|---|---|---|
| Pembe küçük yazılar ve tüm metin düğmeleri | 3,53 (koyuda 4,11) | `primaryDark` #B83A4B → 5,61 | `primaryLight` #FF8FA3 → 6,72 |
| Mor rozetler | koyuda 1,56–2,43 | #5E35B1 → 6,56 | `secondaryLight` → 5,29 |
| Turkuaz küçük yazılar | 2,66–3,00 | #00796B → 4,57–5,32 | #4DB6AC → 4,77–5,95 |
| Paywall'da seçili plan açıklaması | 4,32 | `textPrimary` → 12,68 | `darkTextPrimary` → 11,06 |

Hâlâ 4,5:1'in altında kalan iki yer 🟢 32 ve 33. maddelerde.

### Güvenlik / git
19. ⏳ **Firebase yapılandırma dosyaları herkese açık repoda** — sende
    `ios/Runner/GoogleService-Info.plist`, `android/app/google-services.json` git'te izleniyor; `github.com/sudekazan/ciftapp` herkese açık.
    **Karar:** Repoya şimdilik dokunulmayacak. Konsolda yapılacaklar:
    - Google Cloud → API anahtarları: iOS anahtarını uygulamanın paket kimliğiyle ve yalnızca Firebase'in kullandığı API'lerle sınırla.
    - Firebase → App Check: istekler doğrulanıyorsa Firestore, Storage ve Functions için "Enforce" (zorunlu kıl).
    İleride istersen: dosyaları `git rm --cached` ile takipten çıkarmak ya da repoyu gizli yapıp `docs/`'u ayrı bir açık repodan yayınlamak.

20. ✅ **Commit edilmemiş değişiklik** — durum aynı, sorun değil
    Yerel Firebase dosyalarındaki OAuth istemci değişiklikleri build için yeterli. 19 nedeniyle commit edilmeyecek; üç düzeltme commit'inin hiçbirine girmedi.

---

## 🟢 Sonra yapılabilir

Bu bölümdeki değişiklikler `a0c56f6` commit'inde; **push edilmedi**.

21. ⏳ **Crashlytics iOS sembolleri yüklenmiyordu** — sende
   **Yapılan:** `firebase.json` içinde `"uploadDebugSymbols": true`.
   **Kalan:** Proje klasöründe `flutterfire configure` çalıştır. Komut Xcode'a sembol yükleme adımını ekler; `firebase_options.dart` ve iki Google dosyasını yeniden üretir. Sonra bir arşivde Crashlytics'in sembolleri aldığını kontrol et.

22. ⏳ **`aps-environment` = `development`** — not, kod değişmedi
   `ios/Runner/Runner.entitlements:6`. Xcode App Store dağıtımında bunu kendisi `production` yapar. TestFlight'ta bildirimin geldiğini doğrulaman yeterli.

23. ⏳ **Ayrılan/silinen kişinin bazı alanları çift belgesinde kalıyordu** — deploy sende
   `functions/index.js` (`cleanupDeletedUser`, `remindCouple`) · `functions/lib/helpers.js` · `lib/core/services/couple_sync_service.dart` (`leaveCouple`)
   **Yapılan:** Hesap silinince sunucu `tokens`, `photos`, `notifPrefs`, `birthdays`, `nudges`, `langs`, `tz`, `pulseCount`, `remindedDay` anahtarlarının hepsini ve profil fotoğrafı dosyasını siler. Ayrılırken uygulama `langs`, `tz`, `pulseCount` anahtarlarını ve profil fotoğrafı dosyasını da siler. Uygulama `remindedDay`'e yazamaz; ayrılan kişinin kaydını sabah 9 bildirimi sırasında sunucu siler. Kurallar değişmedi. Yeni yardımcılar için testler eklendi (31/31).
   **Kalan:** `firebase deploy --only functions` (onayınla).

24. ✅ **Kurallardaki foto sınırı sabit** — not eklendi
   `limits.dart`'a ve `MAGAZA_KONTROL_LISTESI.md` > "Firebase Remote Config (sınırlar)" bölümüne "`free_photos_per_memory` ve `premium_photos_per_memory` Remote Config'te değiştirilmez" notu eklendi. Kurallar olduğu gibi (3/20).

25. ✅ **Remote Config tipi yanlışsa sınır 0 oluyordu**
   `lib/core/premium/limits.dart` (`parseLimit`). Sayıya çevrilemeyen ya da negatif değerde varsayılan kullanılır; 0 hâlâ geçerli. Test: `test/limits_test.dart`.

26. ⏳ **Ömür boyu plan seçiliyken "otomatik yenilenir" metni görünüyordu** — yayın sende
   **Yapılan:** Lifetime seçiliyken paywall'da "Ömür Boyu Premium tek seferlik bir ödemedir, otomatik yenilenmez." (EN: "Lifetime Premium is a one-time purchase and does not renew.") yazar (`lifetime_no_renew_info`). `docs/terms.html` TR/EN: Premium'un ömür boyu satın alma olarak da sunulduğu ve yenilenmediği yazıldı, tarih 4 Aralık 2026.
   **Kalan:** Şartlar sayfası push edilince (GitHub Pages) yayına girer.

27. ✅ **Sabit yazılmış metinler**
   `relationship_mode.dart` adları çeviri dosyasında (`mode_name_ld`, `mode_name_cl`); kullanılmayan `getDescription` kaldırıldı. Widget galeri açıklaması telefon dili Türkçe değilse İngilizce. Kullanılmayan şablonlar silindi: `YanyanaDaysWidgetControl.swift`, `YanyanaDaysWidgetLiveActivity.swift`, `AppIntent.swift`. Swift dosyaları `swiftc -parse`'tan geçti; Xcode'da derlenmedi.

28. ✅ **"BluTV" seçeneği** — platform seçimi kaldırıldı
   `lib/features/together/screens/together_screen.dart`. Karar (2026-12-04): Film/dizi eklerken platform seçilmiyor, listede de gösterilmiyor. Eski kayıtlardaki `platform` alanı veride duruyor, düzenlemede korunuyor. Kullanılmayan çeviriler (`platform_cinema`, `platform_none`, `watch_platform_label`) silindi.

29. ✅ **PDF albümde 10 pt yazı** — `memory_export_service.dart` etiketler 11 pt.

30. ⏳ **Sunucu testleri yalnızca yardımcı fonksiyonları kapsıyor** — ertelendi
   Karar (2026-12-04): Emülatör bilgisayarı yavaşlattığı için emülatörlü test yazılmayacak. İleride gerekirse tetikleyicilerin içi yardımcı fonksiyonlara çıkarılıp emülatörsüz, sahte veritabanıyla test edilebilir.

31. ⏳ **Davet kodu tahmini** — not, kod değişmedi
   `firestore.rules:33`. 6 karakter (~1 milyar ihtimal) ve App Check ile risk düşük.

32. ✅ **Ana düğmelerde beyaz yazı pembe zeminde 3,53:1** — bilerek dokunulmadı
   16 pt kalın "büyük yazı", 3:1'i geçiyor; marka/düğme rengi korunuyor.

33. ✅ **Günün sorusu kartındaki "kilitli" rozeti**
   Yeni `AppColors.accentGoldTextOf(context)`: açık temada `#945F00` (5,0:1; önce 1,67:1), koyu temada `#FFB300` (6,3:1). Test: `test/green_fixes_test.dart`.

---

## Kontrol edilen ve sorun bulunmayanlar
- **Premium:** Entitlement `premium` uygulama (`revenuecat_constants.dart:21`) ve sunucuda (`functions/index.js:52`) aynı. Ürünler kodda sabit değil, RevenueCat `default` offering'deki monthly/annual/lifetime paketlerinden geliyor. Paywall'da fiyat ve süre (mağazadan), deneme bilgisi, otomatik yenileme metni, "Satın Alımları Geri Yükle", Gizlilik ve Kullanım Şartları linkleri var; teklifler yüklenmezse "Tekrar dene" var. Abonelik ekranında yönetim linki ve geri yükleme var.
- **`premiumUntil`:** İstemci yazamıyor (`firestore.rules:99, 102, 176`), uygulama da yazmıyor; yalnızca webhook ve `refreshCouplePremium` yazıyor. Güvenlik testleri bunu doğruluyor.
- **limits.dart ↔ Remote Config anahtar adları:** Kodda tutarlı (`free_memories`, `free_photos_per_memory`, `premium_photos_per_memory`, `free_daily_pulses`, `free_capsules_per_month`, `free_question_archive_days`, `premium_question_archive_days`). Konsoldaki karşılıkları elle kontrol edilmeli.
- **Kurallar:** Başka bir çiftin belgesine, alt koleksiyonlarına ya da Storage klasörüne erişim yok; çift listeleme yalnızca kendi üyeliğiyle; partner atılamaz; mühürlü kapsülü yalnızca yazarı okur; `users/` istemciye kapalı.
- **App Check:** Release'te App Attest + DeviceCheck yedeği, entitlement `production`.
- **Koda gömülü gizli anahtar:** Yok. RevenueCat anahtarları herkese açık SDK anahtarı; gizli anahtarlar Functions secret'ında.
- **Hesap silme:** Profil'den erişiliyor, onay diyaloğu var, Apple hesabı yeniden doğrulanıp token iptal ediliyor (5.1.1(v)), yarıda kalırsa sunucu temizliyor.
- **Apple ile giriş:** Google'la birlikte sunuluyor, resmi düğme; giriş zorunlu değil (anonim hesap).
- **Şifreleme beyanı:** `ITSAppUsesNonExemptEncryption = false`.
- **18+:** Kurulumda onay kutusu ve metin TR/EN mevcut.
- **Linkler:** `privacy.html`, `terms.html`, `support.html`, `davet.html` 200 dönüyor. App Store kimliği (`id6825781865`) güncelleme servisi ve davet sayfasında aynı.
- **Çeviri:** İlk incelemede TR ve EN'de 633'er anahtar vardı, eksik yoktu; kodda kullanılan tüm anahtarlar (dinamik olanlar dahil) iki dilde de vardı. Düzeltmelerde eklenen anahtarlar iki dile birlikte eklendi.
- **Çalışmayan öğeler:** Boş `onPressed`, TODO, hiçbir yere gitmeyen buton bulunmadı.
- **Silme onayları:** Anı ve not silmede onay; liste öğelerinde "Geri al" bildirimi; hesap silme ve ayrılmada geri alınamaz uyarısı.
- **Boş durumlar ve yükleniyor:** Anılar, sayaçlar, görevler, alışveriş, plan, izleme listesi, kapsül ve arşivde boş durum metinleri; çevrimdışı bandı var.
- **Sunucu:** Webhook yetki kontrolü, olay yerine RevenueCat'ten güncel durumu okuma, transfer/alias desteği; bildirimler tercih ve sessiz saatlere uyuyor; zaman kapsülü işlem (transaction) içinde açılıyor; gerekli koleksiyon grubu indeksleri `firestore.indexes.json`'da.

---

## Elle kontrol etmen gerekenler

### Git ve Xcode
- [ ] Üç commit'i push et: `207caa8`, `20eaaec`, `cb86124`.
- [ ] Xcode'da Runner ve YanyanaDaysWidgetExtension hedeflerini derle; widget iOS 17 hedefiyle ve Control dosyasıyla sorunsuz derlenmeli.
- [ ] Archive alınca widget sürümünün uygulamayla aynı (1.0.1 / 8) göründüğünü kontrol et.

### App Store Connect
- [ ] **Demo alanı ve inceleme notu (zorunlu):** Test cihazında içi dolu, partnersiz bir çift alanı hazırla (fotoğraflı anılar, notlar, kapsül, cevaplar, planlar). Taslağı `MAGAZA_KONTROL_LISTESI.md`'den al, kodu yaz ve App Review Information > Notes'a yapıştır. İnceleme bitince alanı yeniden boşalt.
- [ ] Abonelikler aynı grupta, 7 günlük deneme "Introductory Offer" olarak tanımlı; ürünler "Ready to Submit" ve bu sürüme eklendi.
- [ ] Paid Apps sözleşmesi, banka ve vergi tamam.
- [ ] Açıklamada ya da EULA alanında Kullanım Şartları ve Gizlilik linkleri.
- [ ] App Privacy etiketleri (E-posta, Kullanıcı Kimliği, Fotoğraflar, Diğer içerik, Doğum günü), manifestoyla aynı.
- [ ] Yaş derecelendirmesi 18+.
- [ ] Android izi olmayan gerçek iPhone ekran görüntüleri (2.3.10). Uygulama yalnızca iPhone olduğu için iPad ekran görüntüsü gerekmez.
- [ ] Capabilities: Push Notifications, Sign in with Apple, App Attest, App Groups (`group.com.sudekazan.yanyana`, hem uygulama hem widget kimliği için).
- [ ] Yüklemeden sonra Apple'dan ITMS-91053 / ITMS-90473 e-postası gelip gelmediğine bak.

### RevenueCat
- [ ] `yanyana_monthly`, `yanyana_yearly` (ve varsa lifetime) `premium` entitlement'ına bağlı; `default` offering'de monthly/annual(/lifetime) paketleri var.
- [ ] Webhook adresi ve `REVENUECAT_WEBHOOK_AUTH`; "Send test event" 200 dönüyor.
- [ ] App Store Connect In-App Purchase Key / Shared Secret bağlı.

### Firebase ve Google Cloud
- [ ] App Check: iOS uygulaması App Attest ile kayıtlı; Firestore, Storage ve Functions için **Enforce** açık (bkz. 19).
- [ ] Google Cloud Console'da iOS API anahtarı paket kimliğiyle kısıtlı (bkz. 19).
- [ ] Remote Config: `free_memories`, `free_photos_per_memory`, `premium_photos_per_memory`, `free_daily_pulses`, `free_capsules_per_month`, `free_question_archive_days`, `premium_question_archive_days` **sayı** tipinde; `latest_version_ios`, `min_version_ios` metin tipinde ve şimdilik boş.
- [ ] Kurallar, indeksler ve fonksiyonlar son hâliyle deploy edilmiş (`REVENUECAT_SECRET_KEY` secret'ı dahil).
- [ ] APNs anahtarı Firebase Cloud Messaging'e yüklü.

### Diğer
- [ ] `yanyana.app` için e-posta yönlendirmesini kur; `destek@yanyana.app`'e deneme e-postası gönder (bkz. 12).

### Telefonda denenmesi gerekenler (TestFlight)
- [ ] Kurulum → hemen hesap silme → kurulum ekranına dönüyor mu (bkz. 3).
- [ ] Anı detayında Paylaş → "Resmi Kaydet": izin soruluyor, çökme yok (bkz. 1).
- [ ] İngilizce telefonda kamera/galeri/kaydetme izin metinleri İngilizce (bkz. 6).
- [ ] Bildirim ön ekranında "Devam"a basınca sistem penceresi geliyor (bkz. 7).
- [ ] iPhone SE: görev, alışveriş, özel gün ve buluşma diyaloglarında klavye açıkken "Kaydet" görünüyor ve kaydırılabiliyor (bkz. 13).
- [ ] Ayarlar > Erişilebilirlik > Daha Büyük Yazı en büyükte: ana sayfa, paywall, ayarlar, saat dilimi listesi (bkz. 15).
- [ ] Açık ve koyu temada pembe, mor ve turkuaz küçük yazılar okunaklı (bkz. 17–18).
- [ ] Widget: iOS 17 ya da 18 çalışan bir cihazda widget listesinde görünüyor (bkz. 10).
- [ ] Uzun isim ya da başlık girmeyi dene: sınırda duruyor, ekran taşmıyor (bkz. 16).
- [ ] İki cihazla: eşleşme, bildirimler (uygulama kapalıyken), A satın alır → B Premium, ayrılınca B'nin Premium'u kapanır.
- [ ] Partner ayrılınca kalan kişi "koru / temiz başla" seçebiliyor, bu sırada yeni eşleşme engelli.
- [ ] Uçak modunda açılış: çevrimdışı bandı, paywall "Tekrar dene", eşleşme hata mesajı.
- [ ] Apple ile hesap bağla → uygulamayı sil → yeniden kur → "Zaten hesabım var" ile geri yükle.
