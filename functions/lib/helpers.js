'use strict';

// Saf yardımcılar: Firebase'e bağımlı değiller, birim testleri test/ altında.

const LIFETIME_MS = Date.UTC(2100, 0, 1);
const DAY_MS = 24 * 60 * 60 * 1000;

/** Çift belgesinde [senderId] dışındaki üyenin uid'i. */
function partnerOf(couple, senderId) {
  const members = Array.isArray(couple && couple.memberIds) ? couple.memberIds : [];
  return members.find((m) => m && m !== senderId) || null;
}

/** Üyenin çift belgesindeki adı. */
function nameOf(couple, uid) {
  if (!couple || !uid) return null;
  if (couple.user1Id === uid) return couple.user1Name || null;
  if (couple.user2Id === uid) return couple.user2Name || null;
  return null;
}

/** Bildirim dili (istemci langs.{uid} alanına yazar). */
function langOf(couple, uid) {
  const lang = couple && couple.langs && couple.langs[uid];
  return lang === 'en' ? 'en' : 'tr';
}

/** RevenueCat olayından etkilenen, anonim olmayan kullanıcılar. */
function affectedUserIds(event) {
  const ids = new Set();
  const add = (v) => {
    if (typeof v === 'string' && v && !v.startsWith('$RCAnonymousID')) ids.add(v);
  };
  if (!event) return [];
  add(event.app_user_id);
  add(event.original_app_user_id);
  (event.aliases || []).forEach(add);
  (event.transferred_from || []).forEach(add);
  (event.transferred_to || []).forEach(add);
  return [...ids];
}

/**
 * RevenueCat REST API subscriber yanıtından entitlement bitiş zamanı (ms).
 * Ömür boyu: 2100; aktif değilse null.
 */
function entitlementExpiryMs(subscriber, entitlementId, now = Date.now()) {
  const ent = subscriber && subscriber.entitlements && subscriber.entitlements[entitlementId];
  if (!ent) return null;
  if (ent.expires_date == null) return LIFETIME_MS;
  const ms = Date.parse(ent.expires_date);
  return Number.isFinite(ms) && ms > now ? ms : null;
}

/** Üyelerin premium bitişlerinden en geç olanı ve sahibi. */
function latestPremium(entries, now = Date.now()) {
  let best = { untilMs: null, owner: null };
  for (const { uid, untilMs } of entries) {
    if (untilMs != null && untilMs > now && (best.untilMs == null || untilMs > best.untilMs)) {
      best = { untilMs, owner: uid };
    }
  }
  return best;
}

/** Cevap belgesine yeni eklenen uid alanları (meta alanlar hariç). */
const META_FIELDS = new Set(['id', 'updatedAt', '_order', 'authorId']);
function newAnswerers(before, after) {
  const prev = before || {};
  return Object.keys(after || {}).filter((k) => !META_FIELDS.has(k) && !(k in prev));
}

function answererIds(doc) {
  return Object.keys(doc || {}).filter((k) => !META_FIELDS.has(k));
}

const TEXTS = {
  tr: {
    thinking: (n) => ({ title: `${n} seni düşünüyor 💗`, body: 'Kalbine dokunmak istedi.' }),
    answerWaiting: (n) => ({
      title: `${n} günün sorusunu cevapladı`,
      body: 'Cevabını görmek için sen de cevapla 💬',
    }),
    answersRevealed: () => ({ title: 'Cevaplar açıldı! 🔓', body: 'İkiniz de günün sorusunu cevapladınız.' }),
    memory: (n, t) => ({ title: `${n} yeni bir anı ekledi 📸`, body: t || '' }),
    note: (n, locked) => ({
      title: `${n} sana bir not bıraktı 💌`,
      body: locked ? 'Zaman kapsülü: kilidi açıldığında okuyabileceksin.' : 'Hemen okumak için dokun.',
    }),
    noteUnlocked: (n) => ({ title: 'Zaman kapsülün açıldı! 💌', body: `${n} sana yazdığı notu artık okuyabilirsin.` }),
    milestoneYears: (n) => ({
      title: `${n}. yıldönümünüz! 🎉`,
      body: `Bugün ${n} yılınızı kutluyorsunuz.`,
    }),
    milestoneDays: (n) => ({
      title: `${n} gün birlikte! 🎉`,
      body: 'Küçük bir kutlamaya ne dersiniz?',
    }),
    milestoneMonths: (n) => ({
      title: `${n}. ay dönümünüz kutlu olsun! 💞`,
      body: `Bugün birlikte ${n} ayı geride bıraktınız.`,
    }),
    reunionTomorrow: (place) => ({ title: 'Yarın buluşuyorsunuz! ✈️', body: place || 'Geri sayım bitmek üzere.' }),
    reunionToday: (place) => ({ title: 'Bugün buluşma günü! 💗', body: place || 'Sonunda yan yanasınız.' }),
    specialDayTomorrow: (t) => ({ title: `Yarın: ${t} 🎈`, body: 'Özel gününüz yaklaşıyor.' }),
    specialDayToday: (t) => ({ title: `Bugün: ${t} 🎉`, body: 'Özel gününüz kutlu olsun!' }),
    reunionChanged: (n, date, place) => ({
      title: `${n} buluşma tarihini güncelledi ✈️`,
      body: place ? `${date} · ${place}` : date,
    }),
    events: (n, t) => ({ title: `${n} takvime bir plan ekledi 📅`, body: t || '' }),
    tasks: (n, t) => ({ title: `${n} yeni bir görev ekledi ✅`, body: t || '' }),
    shopping: (n, t) => ({ title: `${n} alışveriş listesine ekledi 🛒`, body: t || '' }),
    bucket: (n, t) => ({ title: `${n} yeni bir hayal ekledi ✨`, body: t || '' }),
    countdowns: (n, t) => ({ title: `${n} yeni bir özel gün ekledi 🎈`, body: t || '' }),
    watchlist: (n, t) => ({ title: `${n} izleme listesine ekledi 🎬`, body: t || '' }),
  },
  en: {
    thinking: (n) => ({ title: `${n} is thinking of you 💗`, body: 'They wanted to touch your heart.' }),
    answerWaiting: (n) => ({
      title: `${n} answered today's question`,
      body: 'Answer too to see their answer 💬',
    }),
    answersRevealed: () => ({ title: 'Answers revealed! 🔓', body: "You both answered today's question." }),
    memory: (n, t) => ({ title: `${n} added a new memory 📸`, body: t || '' }),
    note: (n, locked) => ({
      title: `${n} left you a note 💌`,
      body: locked ? 'Time capsule: you can read it once it unlocks.' : 'Tap to read it now.',
    }),
    noteUnlocked: (n) => ({ title: 'Your time capsule is open! 💌', body: `You can now read the note from ${n}.` }),
    milestoneYears: (n) => ({
      title: `Happy ${n}${ordinalSuffix(n)} anniversary! 🎉`,
      body: `You're celebrating ${n} ${n === 1 ? 'year' : 'years'} together today.`,
    }),
    milestoneDays: (n) => ({
      title: `${n} days together! 🎉`,
      body: 'How about a little celebration?',
    }),
    milestoneMonths: (n) => ({
      title: `Happy ${n}-month anniversary! 💞`,
      body: `You've been together for ${n} ${n === 1 ? 'month' : 'months'} today.`,
    }),
    reunionTomorrow: (place) => ({ title: 'You meet tomorrow! ✈️', body: place || 'The countdown is almost over.' }),
    reunionToday: (place) => ({ title: "It's reunion day! 💗", body: place || 'Side by side at last.' }),
    specialDayTomorrow: (t) => ({ title: `Tomorrow: ${t} 🎈`, body: 'Your special day is coming up.' }),
    specialDayToday: (t) => ({ title: `Today: ${t} 🎉`, body: 'Happy special day!' }),
    reunionChanged: (n, date, place) => ({
      title: `${n} updated your reunion date ✈️`,
      body: place ? `${date} · ${place}` : date,
    }),
    events: (n, t) => ({ title: `${n} added a plan to the calendar 📅`, body: t || '' }),
    tasks: (n, t) => ({ title: `${n} added a new task ✅`, body: t || '' }),
    shopping: (n, t) => ({ title: `${n} added to the shopping list 🛒`, body: t || '' }),
    bucket: (n, t) => ({ title: `${n} added a new dream ✨`, body: t || '' }),
    countdowns: (n, t) => ({ title: `${n} added a new special day 🎈`, body: t || '' }),
    watchlist: (n, t) => ({ title: `${n} added to the watchlist 🎬`, body: t || '' }),
  },
};

function message(lang, key, ...args) {
  const texts = TEXTS[lang] || TEXTS.tr;
  return texts[key](...args);
}

/** 1st, 2nd, 3rd, 4th... suffix for English ordinals. */
function ordinalSuffix(n) {
  if (n % 100 >= 11 && n % 100 <= 13) return 'th';
  switch (n % 10) {
    case 1: return 'st';
    case 2: return 'nd';
    case 3: return 'rd';
    default: return 'th';
  }
}

/** ISO metnin gün kısmı (YYYY-MM-DD). İstemci tarihleri kendi yerel saatiyle yazar. */
function dayOf(iso) {
  const m = typeof iso === 'string' && /^\d{4}-\d{2}-\d{2}/.exec(iso);
  return m ? m[0] : null;
}

function addDays(day, n) {
  return new Date(Date.parse(`${day}T00:00:00Z`) + n * DAY_MS).toISOString().slice(0, 10);
}

/** Üyenin yerel günü ve saati: tz.{uid}.name, yoksa offsetMinutes, o da yoksa UTC. */
function localNow(couple, uid, now = Date.now()) {
  const zone = couple && couple.tz && couple.tz[uid];
  if (zone && typeof zone.name === 'string') {
    try {
      const parts = Object.fromEntries(
        new Intl.DateTimeFormat('en-CA', {
          timeZone: zone.name,
          year: 'numeric',
          month: '2-digit',
          day: '2-digit',
          hour: '2-digit',
          hourCycle: 'h23',
        })
          .formatToParts(new Date(now))
          .map((p) => [p.type, p.value]),
      );
      return { day: `${parts.year}-${parts.month}-${parts.day}`, hour: Number(parts.hour) };
    } catch (_) {
      // Bilinmeyen saat dilimi adı: ofsete düş.
    }
  }
  const offset = zone && typeof zone.offsetMinutes === 'number' ? zone.offsetMinutes : 0;
  const d = new Date(now + offset * 60 * 1000);
  return { day: d.toISOString().slice(0, 10), hour: d.getUTCHours() };
}

/** [targetDay] bugünse 'today', yarınsa 'tomorrow', değilse null. */
function reminderFor(targetDay, today) {
  if (!targetDay || !today) return null;
  if (targetDay === today) return 'today';
  if (targetDay === addDays(today, 1)) return 'tomorrow';
  return null;
}

/** "20 Kasım" / "November 20". */
function formatDay(day, lang) {
  return new Intl.DateTimeFormat(lang === 'en' ? 'en-US' : 'tr-TR', {
    day: 'numeric',
    month: 'long',
    timeZone: 'UTC',
  }).format(new Date(`${day}T00:00:00Z`));
}

/**
 * İlişki başlangıcından [today]'e kilometre taşı: yıldönümü, her 500 gün ya da
 * ay dönümü (öncelik bu sırayla). Ay dönümü başlangıçla aynı gündür; o gün ayda
 * yoksa ayın son günü (31 Ocak → 28 Şubat).
 */
const MILESTONE_DAY_STEP = 500;
function milestoneFor(startDay, today) {
  if (!startDay || !today || today <= startDay) return null;
  const [sy, sm, sd] = startDay.split('-').map(Number);
  const [ty, tm, td] = today.split('-').map(Number);
  const lastDayOfMonth = new Date(Date.UTC(ty, tm, 0)).getUTCDate();
  const isMonthDay = td === Math.min(sd, lastDayOfMonth);
  const months = (ty - sy) * 12 + (tm - sm);
  if (isMonthDay && months % 12 === 0) return { kind: 'years', n: months / 12 };
  const days = Math.round((Date.parse(`${today}T00:00:00Z`) - Date.parse(`${startDay}T00:00:00Z`)) / DAY_MS);
  if (days % MILESTONE_DAY_STEP === 0) return { kind: 'days', n: days };
  if (isMonthDay) return { kind: 'months', n: months };
  return null;
}

/** Partnere "yeni eklendi" bildirimi giden ortak koleksiyonlar → başlık. */
const CREATED_ITEM_TITLES = {
  events: (d) => d.title,
  tasks: (d) => d.title,
  shopping: (d) => d.name,
  bucket: (d) => d.title,
  countdowns: (d, lang) => (lang === 'en' ? d.titleEn : d.titleTr) || d.titleTr || d.titleEn,
  watchlist: (d) => d.title,
};

function isNotifiedCollection(collection) {
  return Object.prototype.hasOwnProperty.call(CREATED_ITEM_TITLES, collection);
}

function createdItemTitle(collection, doc, lang) {
  return isNotifiedCollection(collection) ? CREATED_ITEM_TITLES[collection](doc, lang) || '' : '';
}

/**
 * Belge gerçekten şimdi mi eklendi? Eşleşmede katılan tarafın eski yerel
 * kayıtları da ortak alana yüklenir; `_order` oluşturulma zamanını koruduğu
 * için bunlar (eşleşmeden önce ya da 15 dk'dan eski) bildirilmez.
 */
const FRESH_MS = 15 * 60 * 1000;
function isFreshItem(doc, pairedAtMs, now = Date.now()) {
  const createdMs = doc && doc._order;
  if (typeof createdMs !== 'number' || now - createdMs > FRESH_MS) return false;
  return pairedAtMs == null || createdMs >= pairedAtMs;
}

module.exports = {
  LIFETIME_MS,
  partnerOf,
  nameOf,
  langOf,
  affectedUserIds,
  entitlementExpiryMs,
  latestPremium,
  newAnswerers,
  answererIds,
  ordinalSuffix,
  dayOf,
  addDays,
  localNow,
  reminderFor,
  formatDay,
  milestoneFor,
  isNotifiedCollection,
  createdItemTitle,
  isFreshItem,
  message,
};
