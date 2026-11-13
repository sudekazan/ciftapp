# iOS gün sayacı widget'ı — Xcode kurulumu

Bu klasördeki `YanyanaDaysWidget.swift` henüz projenin bir parçası değil, sadece
referans kaynak kodu. Gerçek widget hedefini Xcode'da sen oluşturacaksın.

## Adımlar

1. **App Group ekle (önce Runner hedefine):**
   - Xcode'da `Runner` hedefini seç > *Signing & Capabilities* > *+ Capability* > *App Groups*
   - `group.com.sudekazan.yanyana` grubunu ekle (yoksa "+" ile oluştur)

2. **Widget Extension hedefi oluştur:**
   - Xcode > *File* > *New* > *Target* > *Widget Extension*
   - İsim: `YanyanaDaysWidget` (Xcode bunu hedef adı yapar, `Include Live Activity` kapalı kalsın)
   - "Activate scheme" sorulursa onayla

3. **Yeni hedefe de App Group ekle:**
   - Yeni oluşan `YanyanaDaysWidget` hedefini seç > *Signing & Capabilities* > *+ Capability* > *App Groups*
   - Aynı grubu (`group.com.sudekazan.yanyana`) işaretle — **Runner ile aynı grup olmalı**

4. **Kodu yapıştır:**
   - Xcode'un oluşturduğu `YanyanaDaysWidget.swift` dosyasının içeriğini bu klasördeki `YanyanaDaysWidget.swift` ile değiştir

5. **Build edip bir simülatörde dene:**
   - Uygulamayı çalıştır, eşleşme tamamlandıktan sonra ana ekrana dön, widget ekle (uzun bas > "+" > Yanyana)
   - Veri görünmüyorsa: uygulamayı tamamen kapatıp yeniden aç (ilk `WidgetSyncService.sync` çağrısını tetikler) ya da widget'ı silip yeniden ekle

## Eşleşen anahtarlar

`lib/core/services/widget_sync_service.dart` ile burada aynı olmalı:
- App Group: `group.com.sudekazan.yanyana`
- Widget `kind`: `YanyanaDaysWidget`

## v1 kapsamı

Sadece ana ekran widget'ı (`.systemSmall`, `.systemMedium`), sadece "N gün
birlikte" sayacı. Lock Screen widget'ı (iOS 16+, `.accessoryRectangular` /
`.accessoryCircular`) ve etkileşimli butonlar (örn. widget'tan "seni
düşünüyorum" göndermek) kapsam dışı — bunlar istenirse ayrı bir adım.
