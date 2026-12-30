# Yanyana (ciftapp) 💕

Uzak mesafede ya da aynı evde yaşayan çiftler için ortak alan uygulaması (Flutter).
İki partner bir davet koduyla eşleşir; anılar, planlar, hayaller, notlar ve
cevaplar Firebase üzerinden gerçek zamanlı paylaşılır.

## Özellikler

- **Eşleşme:** `CFT-XXXXXX` davet kodu, paylaşılabilir davet bağlantısı (`docs/davet.html`)
- **Uzak mesafe modu:** çift saat (IANA saat dilimi, partnerden otomatik), buluşma geri sayımı,
  "Seni düşünüyorum" sinyali ve hazır sinyaller (Günaydın, İyi geceler, Özledim, Sarılmak istiyorum;
  kalple aynı günlük hak), "Sevgilin bugün seni N kez düşündü" sayacı. Buluşmadan sonraki 7 gün
  "Bu buluşmadan bir anı ekle" önerisi
- **Birlikte yaşıyoruz modu:** ortak takvim, görevler ve alışveriş listesi (adet, geri alınabilir
  "alınanları temizle")
- **Anı defteri:** çoklu fotoğraf, ruh hali, konum, etiket, favoriler, düzenleme; sayaçlar
  (her yıl tekrarlanan özel günler); anıları PDF albüm olarak dışa aktarma; ana sayfada
  "Geçmiş yıllarda bugün" kartı
- **Profil fotoğrafı:** ana sayfada baş harf yerine; `couples/{id}/avatars/` altında
- **Davet bağlantısı:** `docs/davet.html` → "Uygulamada Aç" (`yanyana://davet?kod=...`) kodu otomatik doldurur
- **Ayrılınca:** davet kodu kilitlenir (`invitePaused`); kalan kişi "anıları koruyarak davet et" ya da
  "temiz başla" seçer. Ayrılanın cevapları silinir
- **Günün sorusu:** iki partnere aynı anda, UTC gününe göre (Türkiye'de 03:00'te değişir)
- **Hayaller ve aşk kapsülü:** düzenlenebilir hayal listesi (tamamlanınca "Anı olarak kaydet"),
  tarihe kadar kilitli zaman kapsülü notları (metin açılana kadar sunucuda mühürlü; yazarı da göremez),
  notlarda "Okundu" bilgisi
- **Tepkiler:** günün sorusu cevabına, anıya ve aşk notuna ❤️ 😂 🥹 😍 🔥 ve kısa yorum (140 karakter);
  partnere push gider
- **Birlikte:** günün sorusu (iki taraf cevaplayınca açılır), "Beni ne kadar tanıyorsun?",
  "Hangimiz daha...?" paketleri, "Hatırlat" butonu (cevaplamayan partnere günde 1 nazik push),
  günün sorusu serisi ("🔥 N gün üst üste")
- **Planlar sekmesi:** Takvim, Görevler, Alışveriş ve Film & Dizi (ortak izleme listesi: herkesin kendi
  1–5 yıldızı, ortak not). Görevler ve Alışveriş yalnızca "Birlikte yaşıyoruz" modunda görünür; uzak
  mesafede gizlidir, veriler silinmez. Bu sekmelerin bildirimine dokununca ilgili alt sekme açılır
- **Premium (RevenueCat):** aylık/yıllık abonelik, isteğe bağlı ömür boyu plan (tek seferlik ödeme), "1 üyelik = 2 kişi"
- **Bildirimler:** 8 tür tek tek kapatılabilir ("Tamamlananlar" — görev bitti / ürün alındı — varsayılan kapalı), gece sessiz saatleri (varsayılan 23:00–08:00).
  Saatli planlar 1 saat önce, saatsiz planlar o gün 09:00'da; partnerin doğum günü 1 hafta ve
  1 gün önce + o gün hatırlatılır. Bildirime dokununca anı / günün sorusu doğrudan açılır
- **Ana ekran widget'ı:** iOS (WidgetKit) ve Android (`YanyanaDaysWidgetProvider`): gün sayacı ve buluşma geri sayımı
- **Çevrimdışı bandı:** Firestore önbellekten çalışırken "Çevrimdışısın, değişiklikler sonra eşitlenecek"
- **Erişilebilirlik:** alt menü, kalp, geri sayım ve kartlarda ekran okuyucu etiketleri; büyük yazıda esneyen başlıklar
- **TR / EN** dil desteği, karanlık mod

### Ücretsiz / Premium

Sınırlar `lib/core/premium/limits.dart` içinde tek yerden yönetilir ve aynı anahtar
adlarıyla Firebase Remote Config'ten değiştirilebilir (anı başına foto sınırı hariç).

Anı başına foto sınırı (3 / 20) `firestore.rules` içinde de sabittir; bu yüzden Remote Config'te
değiştirilmez. Eski anılarda foto sayısı artmadıkça düzenleme
serbest. Anı sayısı ve aylık kapsül sınırı bilinçli olarak yalnızca uygulamada.

| Özellik | Ücretsiz | Premium |
|---|---|---|
| Anılar | 20 anı, anı başına 3 foto | Sınırsız, anı başına 20 foto |
| Seni düşünüyorum | Günde 5 | Sınırsız |
| Zaman kapsülü | Ayda 1 | Sınırsız |
| Soru paketleri | Başlangıç paketleri | Tüm paketler |
| Günün sorusu arşivi | Son 7 gün | Son 1 yıl |

## Mimari

- `lib/core/services/couple_sync_service.dart` — eşleşme, çift belgesi, davet kodları
- `lib/core/services/couple_connection.dart` — kullanıcının çift alanı: açma, katılma, davet, ayrılma, silme
- `lib/core/services/couple_data_store.dart` + `synced_list.dart` — `couples/{id}/{koleksiyon}`
  senkronu, yerel önbellek (çevrimdışı açılış)
- `lib/core/providers/` — Provider tabanlı durum; içerik provider'ları aktif çift alanına
  `ChangeNotifierProxyProvider` ile bağlanır
- `lib/core/services/purchase_service.dart` — RevenueCat (`PurchaseGateway` arayüzü)
- `lib/core/premium/premium_state.dart` — premium açık mı, kimin aboneliğiyle
- `functions/` — Cloud Functions: RevenueCat webhook (çift premium'u), push bildirimleri,
  zaman kapsülü bildirimi, silinen kullanıcı temizliği
- `firestore.rules`, `storage.rules` — yalnızca çift üyeleri erişebilir

### Firestore yapısı

```
invites/{davetKodu}        { coupleId, ownerId, ownerName }
couples/{coupleId}         { memberIds[1..2], user1/2 Id+Name, tokens{uid}, langs{uid}, tz{uid},
                             photos{uid} (profil fotoğrafı), pulseCount{uid}, invitePaused,
                             notifPrefs{uid} { off[], on[] (isteğe bağlı türler), quiet, quietStart, quietEnd },
                             nudges{uid} { day (UTC), kind: daily|quiz|whoMore, iso },
                             lastThinkingOfYou { senderId, kind: heart|morning|night|miss|hug, iso },
                             birthdays{uid} ('YYYY-MM-DD'), mode, modeUpdatedBy,
                             startDate, reunionDate, premiumUntil (yalnızca sunucu),
                             remindedDay{uid} (yalnızca sunucu) }
couples/{coupleId}/memories|countdowns|events|tasks|shopping|bucket|notes|watchlist/{id}
couples/{coupleId}/sealed/{notId}   { content, authorId, unlockAtMs }  kilitli kapsülün metni; yalnızca
  yazarı okur, notifyUnlockedNotes (15 dk) vakti gelince nota kopyalar (not: content '', sealed: true)
couples/{coupleId}/answers|quiz|whoMore/{soruId}   { <uid>: cevap }
couples/{coupleId}/reactions/{memory|note|answer}_{id}   { <uid>: { emoji, comment, at }, seen_<uid> }
  (tasks / shopping: completedBy, shopping: quantity; watchlist: ratings{uid}, note)
users/{uid}                { premiumUntil }   (yalnızca sunucu yazar)
```

## Geliştirme

```bash
flutter pub get
cd ios && pod install && cd ..
flutter run

flutter analyze
flutter test                      # birim + widget testleri
cd functions && npm test          # Cloud Functions yardımcı testleri
cd security-tests && npm install && npm test   # güvenlik kuralları (emülatör, JDK 21+)
```

Bu üç test grubu her PR'da ve `main`'e her birleştirmede GitHub'da da çalışır
(`.github/workflows/testler.yml`). Plan, kontrol ve test listeleri `belgeler/` klasöründedir.

## Yayın öncesi kurulum (bir kez)

1. **Firebase kuralları ve index'ler:** `firebase deploy --only firestore,storage`
2. **Cloud Functions** (Blaze planı gerekir):
   ```bash
   firebase functions:secrets:set REVENUECAT_WEBHOOK_AUTH   # webhook için rastgele bir değer
   firebase functions:secrets:set REVENUECAT_SECRET_KEY     # RevenueCat > API keys > sk_...
   firebase deploy --only functions
   ```
3. **RevenueCat:** Integrations > Webhooks → URL: `rcWebhook` fonksiyonunun adresi,
   Authorization: `REVENUECAT_WEBHOOK_AUTH` değeri. Ürünler `premium` entitlement'ına bağlı,
   `default` offering'de monthly/annual paketleri olmalı.
4. **iOS push:** Apple Developer'da APNs Authentication Key oluşturup Firebase Console >
   Project settings > Cloud Messaging'e yükleyin. (Push yetkisi `ios/Runner/Runner.entitlements`.)
5. **App Check:** Uygulama App Check'i başlatıyor (iOS: App Attest + DeviceCheck yedeği, Android: Play Integrity).
   Firebase Console > App Check'te uygulamaları kaydedin, debug derlemenin loglarındaki debug token'ı ekleyin,
   metrikler normal görünce Firestore, Storage ve Functions için **Enforce**'u açın.
6. **Hesap yedekleme (Apple / Google ile giriş):**
   - Firebase Console > Authentication > Sign-in method: **Apple** ve **Google** sağlayıcılarını açın.
   - Apple Developer'da App ID için *Sign in with Apple* yetkisini açın (yetki `Runner.entitlements` içinde).
   - Android için debug/release SHA-1 ve SHA-256 parmak izlerini Firebase'e ekleyin.
   - `flutterfire configure` ile `firebase_options.dart`, `google-services.json` ve
     `GoogleService-Info.plist` dosyalarını yeniden üretin; iOS'ta `REVERSED_CLIENT_ID` değerini
     Info.plist'e URL scheme olarak ekleyin. İstemci kimlikleri yoksa Google butonu gizli kalır.
7. **Davet sayfası:** `docs/davet.html` içindeki `APP_STORE_ID`, App Store'daki uygulamanın
   kimliğidir (girildi).

## Lisans

Bu proje özel mülkiyet altındadır. Tüm hakları saklıdır.
