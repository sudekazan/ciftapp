# Yayın Öncesi Mağaza Kontrol Listesi

Koddan bağımsız, konsollarda yapılması gereken adımlar. Teknik kurulum (kurallar, Functions,
gizli anahtarlar, App Check, Apple/Google girişi) için `README.md` > "Yayın öncesi kurulum".

## RevenueCat
- [ ] `yanyana_monthly` ve `yanyana_yearly` ürünleri `premium` entitlement'ına bağlı
- [ ] `default` offering'de **monthly** ve **annual** paketleri var (isteğe bağlı: **lifetime**)
- [ ] Webhook: `rcWebhook` adresi + Authorization değeri (`REVENUECAT_WEBHOOK_AUTH`) girildi, "Send test event" 200 dönüyor
- [ ] App Store Connect App-Specific Shared Secret / In-App Purchase Key ve Play servis hesabı RevenueCat'e bağlı

## App Store Connect
- [ ] Ürünler **aynı abonelik grubunda**; 7 günlük ücretsiz deneme "Introductory Offer" olarak tanımlı
- [ ] Paid Apps sözleşmesi, banka ve vergi bilgileri tamam (eksikse ürünler uygulamada hiç yüklenmez)
- [ ] Uygulama açıklamasına Kullanım Şartları/EULA ve Gizlilik bağlantıları eklendi:
  - https://sudekazan.github.io/ciftapp/terms.html
  - https://sudekazan.github.io/ciftapp/privacy.html
- [ ] Destek URL'si (https://sudekazan.github.io/ciftapp/support.html) ve `sudekazan1907@gmail.com` gerçekten çalışıyor
- [ ] Yaş derecelendirmesi 18+ (Override to Higher Age Rating) ile uygulama ve gizlilik metniyle tutarlı
- [ ] App Privacy etiketleri (aşağıdaki tabloyla ve `ios/Runner/PrivacyInfo.xcprivacy` ile aynı)
- [ ] İnceleme notu: iki test cihazı/hesabıyla eşleşme nasıl denenir (inceleme ekibi tek cihazla deniyor; davet kodu
      girilecek ikinci bir hesap/alan hazırlayın) ve sandbox ile Premium nasıl açılır
- [ ] Capabilities: Push Notifications, Sign in with Apple, App Attest açık

## Google Play Console
- [ ] Abonelik ürünleri ve temel planlar aktif; ücretsiz deneme teklifi tanımlı
- [ ] Ödeme profili tamam
- [ ] **Veri güvenliği formu** aşağıdaki tabloya göre dolduruldu (veriler aktarımda şifreli: Evet; silme talebi: Evet, uygulama içinden)
- [ ] Hesap silme URL'si istenirse: uygulama içi Profil > Hesabı ve Verileri Sil (destek sayfasında da anlatılmalı)
- [ ] İçerik derecelendirmesi anketi dolduruldu
- [ ] Release imza anahtarının SHA-1/SHA-256 değerleri Firebase'e eklendi (Google girişi ve App Check için)

## Firebase Remote Config (güncelleme uyarısı)
- [ ] `latest_version_ios`, `latest_version_android`, `min_version_ios`, `min_version_android` anahtarları
      metin (string) olarak oluşturuldu. Boş değer = uyarı yok.
- [ ] **Her yayından sonra**, sürüm mağazada herkese açılınca: o platformun `latest_version_*` değerini yeni sürüm
      numarasına (ör. `pubspec.yaml`'daki `1.0.2`, `+` sonrası yazılmaz) çevir ve yayınla. Eski sürümdekiler
      "Sonra" denebilen bir uyarı görür.
- [ ] Yalnızca eski sürüm artık çalışmamalıysa (ör. veri yapısı değişti): `min_version_*` değerini o sürüme çek.
      Bu sürümün altındakiler güncellemeden devam edemez.
- Değer mağazada sürüm yayında olmadan değiştirilmez; yoksa kullanıcı mağazada güncelleme bulamaz.

## Firebase Remote Config (sınırlar)
- `free_photos_per_memory` (3) ve `premium_photos_per_memory` (20) Remote Config'te **değiştirilmez**:
  aynı sayılar `firestore.rules` içinde sabit yazılı. Değişirse uygulama izin verir, kural reddeder.
  Gerekirse önce kuralları güncelle, `security-tests` çalıştır, kuralları yayınla; sonra Remote Config'i değiştir.
- Sınır anahtarları sayı (Number) olarak girilir. Sayıya çevrilemeyen değer girilirse uygulama varsayılanı kullanır.

## Beyan tablosu (App Privacy / Data safety)

| Veri | Toplanıyor | Kullanıcıyla ilişkili | Amaç | Paylaşım (3. taraf) |
|---|---|---|---|---|
| Ad / takma ad | Evet | Evet | Uygulama işlevi | Hayır (yalnızca partner) |
| Fotoğraflar (anı fotoğrafları, profil fotoğrafı) | Evet | Evet | Uygulama işlevi | Hayır |
| Diğer kullanıcı içeriği (anı, not, plan, cevap, tepki ve yorum) | Evet | Evet | Uygulama işlevi | Hayır |
| Doğum günü (isteğe bağlı) | Evet | Evet | Uygulama işlevi | Hayır (yalnızca partner) |
| E-posta (Apple / Google ile girişte) | Evet | Evet | Uygulama işlevi (hesap yedekleme) | Hayır |
| Kullanıcı kimliği (Firebase uid, Apple / Google hesap kimliği) | Evet | Evet | Uygulama işlevi, analitik | Hayır |
| Cihaz kimliği (FCM token) | Evet | Evet | Uygulama işlevi (bildirim) | Hayır |
| Satın alma geçmişi | Evet | Evet | Uygulama işlevi | Hayır |
| Ürün etkileşimi (analitik olaylar) | Evet | Evet | Analitik | Hayır |
| Çökme verisi | Evet | Hayır | Uygulama işlevi | Hayır |
| Konum, kişiler, sağlık, finans | Hayır | – | – | – |

Takip (tracking / reklam kimliği): **Hayır**. Hizmet sağlayıcılar (Google Firebase, RevenueCat) "işleyen" sayılır,
"paylaşım" kapsamına girmez.

### Bu sürümde konsolda güncellenecek beyanlar (2026-11-27)
App Store Connect > App Privacy:
- [ ] User Content > **Photos or Videos**: profil fotoğrafı da kapsamda; Linked to user, App Functionality.
- [ ] User Content > **Other User Content**: tepki ve yorumları ekle; Linked to user, App Functionality.
- [ ] **Other Data Types**: doğum günü (isteğe bağlı); Linked to user, App Functionality.
- [ ] Contact Info > **Email Address**: Apple / Google ile girişte; Linked to user, App Functionality.
- [ ] Identifiers > **User ID**: Apple / Google hesap kimliği; Linked to user, App Functionality.
- [ ] Hepsinde Tracking: Hayır.

Google Play > Uygulama içeriği > Veri güvenliği:
- [ ] Fotoğraflar ve videolar > **Fotoğraflar**: profil fotoğrafı; toplanıyor, isteğe bağlı, uygulama işlevi.
- [ ] Mesajlar > **Diğer uygulama içi mesajlar**: tepki ve yorumlar; toplanıyor, uygulama işlevi.
- [ ] Kişisel bilgiler > **Diğer bilgiler**: doğum günü; isteğe bağlı, uygulama işlevi.
- [ ] Kişisel bilgiler > **E-posta adresi** ve **Kullanıcı kimlikleri**: Apple / Google ile giriş; isteğe bağlı, hesap yönetimi.
- [ ] Paylaşım: Hayır (partnere kullanıcının isteğiyle gösterilmesi paylaşım sayılmaz). Silme: uygulama içinden hesap silinebilir.

### Yenilikler metni (onaylandı, 2026-11-27)
TR:
```
Yanyana'ya büyük güncelleme!
• Her gün yeni bir oyun: quiz ve "Hangimiz daha", 135'er soru
• Anılara, notlara ve cevaplara tepki ve kısa yorum
• "Hatırlat" ve hazır sinyaller: Günaydın, İyi geceler, Özledim
• Profil fotoğrafı ve doğum günü
• Anılarınızı PDF albüm olarak kaydedin
• Davet bağlantısıyla tek dokunuşta eşleşme
• Ana ekran widget'ı (iOS ve Android)
• Bildirim tercihleri ve sessiz saatler
• Zaman kapsülü artık açılana kadar tamamen gizli
• Büyük yazı desteği ve çevrimdışı uyarısı
• Hata düzeltmeleri ve daha güvenli hesap silme
```
EN:
```
A big update for Yanyana!
• A new game every day: quiz and "Who's more likely", 135 questions each
• React and leave short comments on memories, notes and answers
• "Nudge" and quick signals: Good morning, Good night, Miss you
• Profile photo and birthday
• Save your memories as a PDF album
• Pair in one tap with an invite link
• Home screen widget (iOS and Android)
• Notification preferences and quiet hours
• Time capsules now stay fully hidden until they open
• Large text support and an offline notice
• Bug fixes and safer account deletion
```

### App Store reddi (1.0.1 build 3, 2026-11-02) ve düzeltmeler
- [ ] 2.3.10: Ekran görüntüleri yenilenecek. Eskileri yapay mockup, uygulamanın gerçek ekranlarını göstermiyor. Yeniler gerçek uygulamadan alınacak, Google Play ya da Android izi olmayacak. Uygulama yalnızca iPhone'da (`TARGETED_DEVICE_FAMILY = 1`), iPad görüntüsü gerekmez. Alt menüde 4 sekme var (Ana Sayfa, Hayaller, Planlar, Anılar); Birlikte sekmesi olan eski görüntüler kullanılmaz.
- [ ] 2.1(a): Demo içerik. Test cihazında içi dolu bir çift alanı (fotoğraflı anılar, notlar, kapsül, cevaplar, planlar) hazırla, partnersiz bırak, `CFT-` kodunu inceleme notuna yaz (taslak aşağıda). İnceleme bitince alanı yeniden boşalt.
- [x] 4 (Apple ile giriş düğmesi): 2026-11-04'te resmi `SignInWithAppleButton`'a geçildi.
- [x] Kurallar, index ve fonksiyonlar deploy edildi (2026-11-27). Uygulama henüz yayında olmadığı için eski sürüm uyumu sorun değil.
- [x] Fonksiyonlar yeniden deploy edildi (2026-12-15): haftalık/aylık özel gün hatırlatmaları, günaydın/iyi geceler sessiz saat istisnası, 29 Şubat düzeltmesi. Kurallar o tarihten beri değişmedi.
- [x] Fonksiyonlar yeniden deploy edildi (2026-12-18): buluşmadan 2 saat sonra "Buluşmanız nasıl geçti?" anı bildirimi. Kurallar değişmedi.
- [x] `docs/davet.html` içindeki `APP_STORE_ID` = `id6825781865`.
- İlk yayın olduğu için App Store "Yenilikler" alanı bu sürümde kullanılmaz; metin bir sonraki güncellemede kullanılır.

### İnceleme notu taslağı (App Review Information > Notes)
Göndermeden önce `<CFT-XXXXXX>` yerine demo alanın kodunu yaz. Partner ayrılınca davet kilitlendiği için demo alan hiç eşleşmemiş, yeni bir alan olmalı.

```text
Yanyana is an app for couples: two partners join one shared space with an invite code (CFT-XXXXXX), and all content syncs between their two devices. No login or account is required.

To review the paired experience, we prepared a demo couple space on our test device. It has sample memories, notes, plans and answers, and its partner seat is empty for you.

How to join the demo space:
1. Open the app and enter a name (the birthday is optional).
2. On the same screen, tick "My Partner Has an Invite Code 🔑", enter: <CFT-XXXXXX> and tap "Continue with Code". The start date and relationship mode come from the demo space, so those steps are skipped.
3. On "Step 2 / 2", accept the consent checkbox and tap "Start Yanyana ❤️". You will see "You're connected! 🎉" and the shared content.

Premium (in-app purchase):
- After pairing, the subscription screen appears on its own only once, at least 6 hours later, so you don't need to wait for it.
- To open it at any time: tap the profile icon at the top right of Home, then "Upgrade to Yanyana Premium". Purchases can be tested with a Sandbox account. One subscription covers both partners.

Notifications:
- Actions such as "Thinking of You" (the heart on Home), the daily question and new memories send a push notification to the partner's device, which is our test device. That is why they do not appear on the device that sent them.
- You can also try the app without a partner: the paired features then show an invite instead.
```

## Son uçtan uca test (TestFlight / kapalı test, iki cihaz)
- [ ] Cihaz A eşleşmeden önce: kurulumdan sonra paywall açılmaz; kalp, saat, günün sorusu ve testler davet gösterir, sinyal hakkı düşmez
- [ ] Cihaz A alan oluşturur, cihaz B davet bağlantısı/koduyla eşleşir; iki cihazda da paywall bir kez "Bağlandınız!" mesajıyla açılır
- [ ] Anı (fotoğraflı), görev, not, kapsül, günün sorusu iki tarafta da görünür
- [ ] "Seni düşünüyorum" ve günün sorusu bildirimleri karşı cihaza gelir (uygulama kapalıyken de)
- [ ] A satın alır → B de Premium olur (webhook); eşleşme sonlanınca B'nin Premium'u kapanır
- [ ] Ücretsiz sınırlar (20 anı, 3 foto, 5 sinyal, 1 kapsül) paywall açar
- [ ] Hesap silme: partnerli ve partnersiz senaryolar
- [ ] Apple/Google ile hesap bağlama → uygulamayı silip yeniden kurma → "Zaten hesabım var" ile geri yükleme
- [ ] TR ve EN dilinde ekranlar, karanlık mod, küçük ekranda taşma kontrolü
