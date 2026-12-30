# Yapılacaklar

## Yapıldı (2026-11-16) — yayın bekliyor
- [x] Buluşma hatırlatması: bir gün önce ve buluşma günü, her üyeye kendi saatiyle sabah 9'da (`notifyReminders`).
- [x] Özel gün hatırlatması: Sayaçlar'daki özel günler için bir gün önce ve o gün.
- [x] Ay dönümü bildirimi eklendi; yıldönümü artık takvim gününe göre (artık yılda kaymıyor). 500 gün kutlaması duruyor.
- [x] Partner bildirimi: plan, görev, alışveriş, hayal, özel gün ve izleme listesine yeni ekleme ile buluşma tarihi değişikliği (`onItemCreated`, `onCoupleWritten`).
- [x] Premium paylaşımı kontrol edildi: webhook → `couples/{id}.premiumUntil` → partner de premium. Kod ve testler doğru çalışıyor, değişiklik gerekmedi.
- [x] Buluşma tarihi Planlar > Takvim sekmesinin en üstünde görünüyor.

## Senin yapman gerekenler
- [x] `firebase deploy --only functions --project yanyana-8d7ce` (2026-11-16). `notifyMilestones` hiç yayınlanmamıştı, silinecek bir şey yoktu.
- [ ] Yayından sonra iki cihazla dene: alışveriş ekle, buluşma tarihini değiştir → partnere bildirim gelmeli.
- [ ] Buluşma değişikliği bildirimi yalnızca yeni uygulama sürümünden yapılan değişikliklerde gider (eski sürüm "kim değiştirdi" alanını yazmıyor).
