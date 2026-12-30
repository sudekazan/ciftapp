# Yanyana — Geliştirme Planı

Bu plan, 2026-11-04 tarihli detaylı analizin (giriş yöntemleri, premium, gelir takibi,
güvenlik, hatalar) sonucunda çıkarıldı. Her madde, uygularken ayrı ayrı
konuşulup onaylanacak (yeni paket / mimari değişiklik gerektirenler CLAUDE.md kuralına göre
gerekçeyle önerilecek).

## Durum (2026-11-16)

| # | Madde | Durum |
|---|-------|-------|
| 1 | `aps-environment` kontrolü | Açık — TestFlight'ta gerçek bildirim testi yapılmadı |
| 2 | Google ile giriş kurulumu | Devam ediyor (ayrı oturumda) |
| 3 | Hesap yedekleme hatırlatması | Yapıldı (`86fa2c1`) |
| 4 | Satın alma olayına tutar/para birimi | Yapıldı (`5d96eac`) |
| 5 | Mağaza kontrol listesi | Açık — `MAGAZA_KONTROL_LISTESI.md`'deki 27 maddenin hiçbiri işaretli değil |
| 6 | Fiyat değerlendirmesi | Açık — mağazadaki gerçek fiyatlar bekleniyor |
| 7 | Yıldönümü / özel gün bildirimi | Yapıldı ve yayında (`6bc4bcc`, `2b2353b`): yıldönümü, ay dönümü, 500 gün, buluşma ve özel gün hatırlatması |
| 8 | Anıyı görsel kart olarak paylaşma | Yapıldı (`5460248`) |
| 9 | Soru paketi içeriği | Yapıldı (`ba21d6c`): havuz 50 soru, iki yeni premium paket |
| 10 | iOS ana ekran widget'ı | Kısmen (`d6cc872`, `ae913ba`): gün sayacı widget'ı var; kilit ekranı ve "seni düşünüyorum" butonu yok |
| P3 | Arayüz sıkılaştırma | Başlanmadı |

Öncelik sırası: önce kullanıcıyı sessizce kaybettiren şeyler (P0), sonra geliri etkileyenler
(P1), sonra ilgiyi artıracak özellik/revizyonlar (P2), en sonda görsel iyileştirme (P3) —
çünkü P3'ün etkisi P0-P1 çözülmeden görünmez.

## P0 — Sessiz hatalar (önce bunlar)

Kullanıcı fark etmeden kaybolan şeyler; en ucuz ve en acil.

1. **`aps-environment` kontrolü** — `ios/Runner/Runner.entitlements` içinde değer
   `development`. App Store derlemesinde Xcode'un bunu `production`'a çevirdiğini
   doğrula (Archive sonrası export edilen entitlements dosyasına bak). Çevirmiyorsa
   push bildirimleri (yeni anı, "seni düşünüyorum", günün sorusu) production'da
   sessizce gitmez. **Yapılacak:** bir TestFlight derlemesinde gerçek bildirim testi.
2. **Google ile giriş eksik kurulum** — kod hazır, Firebase tarafı eksik:
   - Firebase Console > Authentication > Sign-in method'da Google'ı aç
   - `flutterfire configure` çalıştır (yeni `google-services.json` /
     `GoogleService-Info.plist` / `firebase_options.dart` üretir)
   - iOS `Info.plist`'e `REVERSED_CLIENT_ID` URL scheme ekle
   - Android release SHA-1/SHA-256'yı Firebase'e ekle
3. **Onboarding'de hesap yedekleme hatırlatması yok** — kullanıcı Apple/Google'a
   bağlamadan telefon değiştirir/uygulamayı silerse verisi geri gelmiyor. Şu an bunu
   sadece Profil ekranındaki kart anlatıyor, ilk kurulumda hiç hatırlatılmıyor.
   **Öneri:** eşleşme tamamlandıktan sonra bir kerelik, geçilebilir bir bilgi kartı/
   bottom sheet.

## P1 — Gelir ve ölçüm

4. **Satın alma olayına tutar/para birimi eklenmesi** — `AnalyticsService.log('purchase', ...)`
   şu an `value`/`currency` göndermiyor, bu yüzden Firebase Analytics'te $ rakamı
   görünmüyor (RevenueCat panelinde görünüyor, o yeterli ama Firebase huniyle
   birleştirmek istersen bu eksik). Küçük bir değişiklik.
5. **Mağaza kontrol listesinin tamamlanması** — `MAGAZA_KONTROL_LISTESI.md`'deki
   RevenueCat/App Store Connect/Play Console kutucuklarının fiilen işaretli olup
   olmadığını doğrula (koddan görünmüyor, konsollardan kontrol edilmeli). Özellikle:
   webhook test event'i 200 dönüyor mu, ürünler aynı abonelik grubunda mı.
6. **Fiyat değerlendirmesi** — şu anki App Store Connect/Play Console fiyatını
   paylaşırsan rakip çift uygulamalarına göre değerlendirip buraya not ekleyeceğiz
   (şu an elimde gerçek fiyat yok, uydurmuyorum).

## P2 — İlgiyi artıracak özellik ve revizyonlar

Öncelik sırası, "az işle çok etki" mantığıyla:

7. **Yıldönümü / özel gün otomatik bildirimi** — "128 gün birlikte" sayacı var, ama
   100. gün, 1. yıl gibi kilometre taşlarında otomatik push yok. `notifyUnlockedNotes`
   ile aynı desende bir zamanlanmış fonksiyon yeterli; düşük efor, yüksek duygusal etki.
8. **Anıyı görsel kart olarak paylaşma (Instagram story formatı)** — anı + fotoğraf +
   "Yanyana" filigranını tek bir dışa aktarılabilir görsele çevirme. Organik/viral
   büyüme kanalı olabilir, uygulama dışına çıkmıyor.
9. **Soru paketi içeriğinin gözden geçirilmesi** — ücretsizde kaç "başlangıç paketi"
   olduğunu ve yeterince çeşitli olup olmadığını birlikte gözden geçirelim (içerik
   verisine ben şu an bakmadım).
10. **(Büyük, tartışmalı) iOS ana ekran widget'ı / Lock Screen** — çift sayacı veya
    hızlı "seni düşünüyorum" butonu. Retention'a güçlü etkisi olur ama ayrı bir native
    hedef (WidgetKit) gerektirir; mimari değişiklik sayılır, önce ayrı konuşulmalı.

## P3 — Arayüz (UI/UX) gereksinimleri

Önceki mockup'ta (Aurora UI yönü) beğendiğin renk paleti ile mevcut `AppColors` zaten
**aynı aile içinde** (ikisi de gül/pembe ana renk + mor ikincil renk) — sıfırdan bir
değişim değil, bir **sıkılaştırma**. Aşağıdaki gereksinimler, uygulamaya geçerken
rehber olacak; CLAUDE.md'deki "açıkça istemedikçe değiştirme" kuralı burada senin
isteğinle kalkıyor, ama her ekran değişikliği ayrı PR/onay ile gidecek.

### Renk
- Ana vurgu rengini mevcut `AppColors.primary` (#E25B6C) etrafında tut; mockup'taki
  daha koyu `#BE185D` tonunu **sadece** metin üstü kontrast gerektiren yerlerde
  (buton üstü yazı, rozet) kullan — 2026-11-03 kararındaki 4.5:1 kontrast kuralına
  birebir uysun diye.
- Her ekranda en fazla 1 ana + 1 ikincil + 1 vurgu rengi; `accentPeach`,
  `accentTeal`, `accentGold` farklı anlamlar için ayrılsın (ör. gold = premium rozeti,
  teal = tamamlandı durumu), rastgele dekoratif kullanılmasın.

### Tipografi
- Başlıklar için tek bir yuvarlak/sıcak font ailesi (ör. Varela Round veya mevcut
  temadaki font) — gövde metninde okunabilirlik önceliği, 2026-11-03 kararındaki
  **en küçük 11pt** kuralı tüm ekranlarda taranacak.
- Script/süslü font (mockup'ta denenen "Great Vibes" tarzı) **kullanılmayacak** —
  uygulama içi okunabilirliği düşürüyor, sadece pazarlama görseli gibi tek seferlik
  yerlerde düşünülebilir.

### Bileşenler / düzen
- İkon seti tek bir dilde birleşsin: şu an Material `Icons.*` (dolu/çizgi karışık)
  kullanılıyor; dolu mu çizgi mi tek bir stil seçip tüm ekranlarda aynı kalınlıkta
  kullanmak tutarlılığı artırır.
- Google giriş butonundaki `Icons.g_mobiledata_rounded` ikonu gerçek Google logosu
  değil — Google aktif edildiğinde (P0-2) gerçek Google marka ikonuyla değiştirilmeli
  (Google marka kurallarının gerektirdiği resmi buton stili).
- Dokunma hedefleri (buton, ikon buton) en az 44×44pt — paywall ve ana ekran
  butonlarında şu an bu kurala uyuluyor, yeni eklenecek her bileşende aynı kural
  geçerli.
- Karanlık modda kontrastlar ayrıca test edilecek (açık moddan ayrı kontrol
  gerekiyor, `AppColors.dark*` renkleri zaten var, her yeni bileşen ikisinde de
  kontrol edilmeli).

### Nasıl ilerleyelim
- Bu gereksinimleri tek seferde tüm uygulamaya uygulamak yerine, ekran ekran
  (önce Ana Sayfa + Paywall, çünkü en çok görülen ikisi) gözden geçirip onay
  alarak ilerlemek öneriyorum.

## Sırada ne var

Google girişi bittikten sonra sıradaki öneri: bir TestFlight derlemesiyle iki cihaz
arasında gerçek bildirim testi (madde 1), ardından mağaza kontrol listesinin konsollardan
doğrulanıp işaretlenmesi (madde 5).
