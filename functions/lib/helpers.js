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

// Tepki bildirimlerinde neye tepki verildiği.
const REACTION_OBJECT_TR = { memory: 'anınıza', note: 'notuna', answer: 'cevabına' };
const REACTION_OBJECT_EN = { memory: 'your memory', note: 'your note', answer: 'your answer' };

// Bildirimlerde isim yerine "Sevgilin" yazılır (gizlilik ve sıcaklık için).
const TEXTS = {
  tr: {
    thinking: () => ({ title: 'Sevgilin seni düşünüyor 💗', body: 'Kalbine dokunmak istedi.' }),
    answerWaiting: () => ({
      title: 'Sevgilin günün sorusunu cevapladı',
      body: 'Cevabını görmek için sen de cevapla 💬',
    }),
    answersRevealed: () => ({ title: 'Cevaplar açıldı! 🔓', body: 'İkiniz de günün sorusunu cevapladınız.' }),
    memory: (t) => ({ title: 'Sevgilin yeni bir anı ekledi 📸', body: t || '' }),
    note: (locked) => ({
      title: 'Sevgilin sana bir not bıraktı 💌',
      body: locked ? 'Zaman kapsülü: kilidi açıldığında okuyabileceksin.' : 'Hemen okumak için dokun.',
    }),
    noteUnlocked: () => ({ title: 'Zaman kapsülün açıldı! 💌', body: 'Sevgilinin sana yazdığı notu artık okuyabilirsin.' }),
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
    reunionChanged: (date, place) => ({
      title: 'Sevgilin buluşma tarihini güncelledi ✈️',
      body: place ? `${date} · ${place}` : date,
    }),
    reunionRemoved: () => ({ title: 'Sevgilin buluşma tarihini kaldırdı', body: 'Yeni bir tarih belirlemek ister misiniz?' }),
    events: (t) => ({ title: 'Sevgilin takvime bir plan ekledi 📅', body: t || '' }),
    tasks: (t) => ({ title: 'Sevgilin yeni bir görev ekledi ✅', body: t || '' }),
    shopping: (t) => ({ title: 'Sevgilin alışveriş listesine ekledi 🛒', body: t || '' }),
    bucket: (t) => ({ title: 'Sevgilin yeni bir hayal ekledi ✨', body: t || '' }),
    countdowns: (t) => ({ title: 'Sevgilin yeni bir özel gün ekledi 🎈', body: t || '' }),
    watchlist: (t) => ({ title: 'Sevgilin izleme listesine ekledi 🎬', body: t || '' }),
    eventSoon: (t, time) => ({ title: `1 saat sonra: ${t} 📅`, body: `Saat ${time}` }),
    reunionMemory: () => ({ title: 'Buluşmanız nasıl geçti? 💗', body: 'Bu günü unutmamak için bir anı ekleyin.' }),
    eventToday: (t) => ({ title: `Bugün: ${t} 📅`, body: 'Takvimdeki planınızı unutmayın.' }),
    onThisDay: (years, t, more) => ({ title: `${years} yıl önce bugün 📸`, body: more > 0 ? `${t} (+${more} anı daha)` : t }),
    partnerBirthdayWeek: () => ({ title: 'Sevgilinin doğum gününe 1 hafta kaldı 🎂', body: 'Sürpriz için hâlâ vaktin var.' }),
    partnerBirthdayTomorrow: () => ({ title: 'Yarın sevgilinin doğum günü 🎂', body: 'Hazır mısın?' }),
    partnerBirthdayToday: () => ({ title: 'Bugün sevgilinin doğum günü! 🎉', body: 'Onu kutlamayı unutma 💗' }),
    birthdayOwn: () => ({ title: 'Doğum günün kutlu olsun! 🎂', body: 'Nice mutlu yıllara 💗' }),
    modeChanged: (mode) => ({
      title: 'Sevgilin uygulama modunu değiştirdi',
      body: `Yeni mod: ${mode === 'co_living' ? 'Birlikte Yaşıyoruz' : 'Uzak Mesafe'}`,
    }),
    pulseMorning: () => ({ title: 'Sevgilinden günaydın ☀️', body: 'Güne seni düşünerek başladı.' }),
    pulseNight: () => ({ title: 'Sevgilinden iyi geceler 🌙', body: 'Tatlı rüyalar diledi.' }),
    pulseMiss: () => ({ title: 'Sevgilin seni özledi 🥺', body: 'Ona bir kalp göndermeye ne dersin?' }),
    pulseHug: () => ({ title: 'Sevgilin sana sarılmak istiyor 🤗', body: 'Uzaktan kocaman bir sarılma.' }),
    nudgeDaily: () => ({ title: 'Sevgilin cevabını bekliyor 💬', body: 'Günün sorusunu cevaplayınca ikinizin cevabı açılacak.' }),
    nudgeQuiz: () => ({ title: 'Sevgilin seninle oynamak istiyor 🎲', body: "Bugünkü 'Beni ne kadar tanıyorsun?' sorusu seni bekliyor." }),
    nudgeWhoMore: () => ({ title: 'Sevgilin seninle oynamak istiyor 🎲', body: "Bugünkü 'Hangimiz daha...?' sorusu seni bekliyor." }),
    reaction: (target, emoji) => ({ title: `Sevgilin ${REACTION_OBJECT_TR[target]} ${emoji} bıraktı`, body: 'Görmek için dokun.' }),
    reactionComment: (target, comment) => ({ title: `Sevgilin ${REACTION_OBJECT_TR[target]} yorum yaptı 💬`, body: comment }),
    taskDone: (t) => ({ title: 'Sevgilin bir görevi tamamladı ✅', body: t || '' }),
    shoppingBought: (t) => ({ title: `Sevgilin aldı: ${t || ''} 🛒`, body: 'Alışveriş listesinde işaretlendi.' }),
  },
  en: {
    thinking: () => ({ title: 'Your love is thinking of you 💗', body: 'They wanted to touch your heart.' }),
    answerWaiting: () => ({
      title: "Your love answered today's question",
      body: 'Answer too to see their answer 💬',
    }),
    answersRevealed: () => ({ title: 'Answers revealed! 🔓', body: "You both answered today's question." }),
    memory: (t) => ({ title: 'Your love added a new memory 📸', body: t || '' }),
    note: (locked) => ({
      title: 'Your love left you a note 💌',
      body: locked ? 'Time capsule: you can read it once it unlocks.' : 'Tap to read it now.',
    }),
    noteUnlocked: () => ({ title: 'Your time capsule is open! 💌', body: 'You can now read the note your love wrote you.' }),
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
    reunionChanged: (date, place) => ({
      title: 'Your love updated your reunion date ✈️',
      body: place ? `${date} · ${place}` : date,
    }),
    reunionRemoved: () => ({ title: 'Your love removed the reunion date', body: 'Would you like to set a new one?' }),
    events: (t) => ({ title: 'Your love added a plan to the calendar 📅', body: t || '' }),
    tasks: (t) => ({ title: 'Your love added a new task ✅', body: t || '' }),
    shopping: (t) => ({ title: 'Your love added to the shopping list 🛒', body: t || '' }),
    bucket: (t) => ({ title: 'Your love added a new dream ✨', body: t || '' }),
    countdowns: (t) => ({ title: 'Your love added a new special day 🎈', body: t || '' }),
    watchlist: (t) => ({ title: 'Your love added to the watchlist 🎬', body: t || '' }),
    eventSoon: (t, time) => ({ title: `In 1 hour: ${t} 📅`, body: `At ${time}` }),
    reunionMemory: () => ({ title: 'How did your reunion go? 💗', body: 'Add a memory so you never forget this day.' }),
    eventToday: (t) => ({ title: `Today: ${t} 📅`, body: "Don't forget your plan on the calendar." }),
    onThisDay: (years, t, more) => ({
      title: years === 1 ? '1 year ago today 📸' : `${years} years ago today 📸`,
      body: more > 0 ? `${t} (+${more} more)` : t,
    }),
    partnerBirthdayWeek: () => ({ title: "Your love's birthday is in a week 🎂", body: "There's still time for a surprise." }),
    partnerBirthdayTomorrow: () => ({ title: "Your love's birthday is tomorrow 🎂", body: 'Are you ready?' }),
    partnerBirthdayToday: () => ({ title: "It's your love's birthday today! 🎉", body: "Don't forget to celebrate them 💗" }),
    birthdayOwn: () => ({ title: 'Happy birthday! 🎂', body: 'Wishing you many happy years 💗' }),
    modeChanged: (mode) => ({
      title: 'Your love changed the app mode',
      body: `New mode: ${mode === 'co_living' ? 'Living Together' : 'Long Distance'}`,
    }),
    pulseMorning: () => ({ title: 'Good morning from your love ☀️', body: 'They started the day thinking of you.' }),
    pulseNight: () => ({ title: 'Good night from your love 🌙', body: 'They wished you sweet dreams.' }),
    pulseMiss: () => ({ title: 'Your love misses you 🥺', body: 'How about sending a heart back?' }),
    pulseHug: () => ({ title: 'Your love wants to hug you 🤗', body: 'A big hug from afar.' }),
    nudgeDaily: () => ({ title: 'Your love is waiting for your answer 💬', body: "Answer today's question to reveal both answers." }),
    nudgeQuiz: () => ({ title: 'Your love wants to play 🎲', body: "Today's 'How well do you know me?' question is waiting for you." }),
    nudgeWhoMore: () => ({ title: 'Your love wants to play 🎲', body: "Today's 'Who is more...?' question is waiting for you." }),
    reaction: (target, emoji) => ({ title: `Your love reacted ${emoji} to ${REACTION_OBJECT_EN[target]}`, body: 'Tap to see it.' }),
    reactionComment: (target, comment) => ({ title: `Your love commented on ${REACTION_OBJECT_EN[target]} 💬`, body: comment }),
    taskDone: (t) => ({ title: 'Your love completed a task ✅', body: t || '' }),
    shoppingBought: (t) => ({ title: `Your love bought: ${t || ''} 🛒`, body: 'Checked off the shopping list.' }),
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

/** Üyenin yerel günü, saati ve dakikası: tz.{uid}.name, yoksa offsetMinutes, o da yoksa UTC. */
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
          minute: '2-digit',
          hourCycle: 'h23',
        })
          .formatToParts(new Date(now))
          .map((p) => [p.type, p.value]),
      );
      return {
        day: `${parts.year}-${parts.month}-${parts.day}`,
        hour: Number(parts.hour),
        minute: Number(parts.minute),
      };
    } catch (_) {
      // Bilinmeyen saat dilimi adı: ofsete düş.
    }
  }
  const offset = zone && typeof zone.offsetMinutes === 'number' ? zone.offsetMinutes : 0;
  const d = new Date(now + offset * 60 * 1000);
  return { day: d.toISOString().slice(0, 10), hour: d.getUTCHours(), minute: d.getUTCMinutes() };
}

/**
 * Her yıl tekrarlanan bir günün (doğum günü, yıldönümü) bu yılki ya da
 * gelecek yılki karşılığından bugüne/yarına denk geleni. 29 Şubat artık
 * yıl olmayan yıllarda 28 Şubat'tır (uygulamadaki gibi).
 */
function yearlyReminderFor(originalDay, today) {
  if (!originalDay || !today) return null;
  const year = Number(today.slice(0, 4));
  for (const y of [year, year + 1]) {
    const when = reminderFor(birthdayInYear(originalDay, y), today);
    if (when) return when;
  }
  return null;
}

/** Yalnızca hatırlatma kayıtları / zaman damgası değiştiyse tetikleyicinin yapacak işi yoktur. */
const BOOKKEEPING_FIELDS = new Set(['remindedDay', 'updatedAt']);
function onlyBookkeepingChanged(before, after) {
  const keys = new Set([...Object.keys(before || {}), ...Object.keys(after || {})]);
  for (const k of keys) {
    if (BOOKKEEPING_FIELDS.has(k)) continue;
    if (JSON.stringify(before[k]) !== JSON.stringify(after[k])) return false;
  }
  return true;
}

/**
 * Art arda gelen "seni düşünüyorum" sinyallerinde push sınırı (spam önleme).
 * Yalnızca aynı kişinin aynı türdeki tekrarı susturulur; kalpten hemen sonra
 * gönderilen "sarılmak istiyorum" gibi farklı bir sinyal yine bildirilir.
 */
const PULSE_PUSH_GAP_MS = 20 * 1000;
function shouldPushPulse(pulse, prevPulse) {
  if (!pulse || !pulse.senderId || !pulse.iso) return false;
  if (!prevPulse || !prevPulse.iso) return true;
  if (prevPulse.iso === pulse.iso) return false;
  if (pulseMessageKey(prevPulse) !== pulseMessageKey(pulse)) return true;
  const gap = Date.parse(pulse.iso) - Date.parse(prevPulse.iso);
  return !(prevPulse.senderId === pulse.senderId && Number.isFinite(gap) && gap < PULSE_PUSH_GAP_MS);
}

// ---------------------------------------------------------------------------
// Hazır sinyaller (lastThinkingOfYou.kind)
// ---------------------------------------------------------------------------

const PULSE_MESSAGE_KEYS = {
  heart: 'thinking',
  morning: 'pulseMorning',
  night: 'pulseNight',
  miss: 'pulseMiss',
  hug: 'pulseHug',
};

/** Sinyal türünün bildirim metni; bilinmeyen tür kalp sayılır. */
function pulseMessageKey(pulse) {
  const kind = pulse && pulse.kind;
  return PULSE_MESSAGE_KEYS[kind] || PULSE_MESSAGE_KEYS.heart;
}

// ---------------------------------------------------------------------------
// "Hatırlat" (couples/{id}.nudges.{uid} = { day, kind, iso })
// ---------------------------------------------------------------------------

const NUDGE_MESSAGE_KEYS = { daily: 'nudgeDaily', quiz: 'nudgeQuiz', whoMore: 'nudgeWhoMore' };

/**
 * Bu yazımda yeni "hatırlat" gönderen üyeler. Her üye UTC gününde bir kez
 * hatırlatabilir: gün bugün değilse ya da aynı gün ikinci kez yazıldıysa push gitmez.
 */
function newNudges(before, after, now = Date.now()) {
  const today = new Date(now).toISOString().slice(0, 10);
  const prev = (before && before.nudges) || {};
  const next = (after && after.nudges) || {};
  const members = Array.isArray(after && after.memberIds) ? after.memberIds : [];
  const result = [];
  for (const uid of Object.keys(next)) {
    const n = next[uid];
    if (!members.includes(uid) || !n || n.day !== today || !NUDGE_MESSAGE_KEYS[n.kind]) continue;
    if (prev[uid] && prev[uid].day === n.day) continue;
    result.push({ uid, kind: n.kind, messageKey: NUDGE_MESSAGE_KEYS[n.kind] });
  }
  return result;
}

// ---------------------------------------------------------------------------
// Tepkiler (couples/{id}/reactions/{hedef}_{id} = { <uid>: { emoji, comment, at }, seen_<uid> })
// ---------------------------------------------------------------------------

const REACTION_EMOJIS = ['❤️', '😂', '🥹', '😍', '🔥'];
const COMMENT_MAX = 140;

/** 'memory_abc' → { target: 'memory', id: 'abc' }. */
function reactionTarget(docId) {
  const m = /^(memory|note|answer)_(.+)$/.exec(docId || '');
  return m ? { target: m[1], id: m[2] } : null;
}

/** Bu yazımda yeni tepki ya da yorum bırakan üyeler (kaldırma ve okundu bilgisi sayılmaz). */
function reactionChanges(before, after) {
  const prev = before || {};
  const changes = [];
  for (const [uid, value] of Object.entries(after || {})) {
    if (META_FIELDS.has(uid) || uid.startsWith('seen_') || !value || typeof value !== 'object') continue;
    const old = prev[uid] && typeof prev[uid] === 'object' ? prev[uid] : {};
    const emoji = REACTION_EMOJIS.includes(value.emoji) && value.emoji !== old.emoji ? value.emoji : null;
    const text = typeof value.comment === 'string' ? value.comment.trim().slice(0, COMMENT_MAX) : '';
    const comment = text && text !== (typeof old.comment === 'string' ? old.comment.trim() : '') ? text : null;
    if (emoji || comment) changes.push({ uid, emoji, comment });
  }
  return changes;
}

// ---------------------------------------------------------------------------
// "Görev tamamlandı / ürün alındı"
// ---------------------------------------------------------------------------

const DONE_FIELDS = { tasks: 'isCompleted', shopping: 'isBought' };
const DONE_MESSAGE_KEYS = { tasks: 'taskDone', shopping: 'shoppingBought' };

/** Görev / ürün bu yazımda tamamlandıysa tamamlayan uid'i (completedBy). */
function completedBy(collection, before, after) {
  const field = DONE_FIELDS[collection];
  if (!field || !before || !after || before[field] === true || after[field] !== true) return null;
  return typeof after.completedBy === 'string' && after.completedBy ? after.completedBy : null;
}

/**
 * Özel gün (sayaç) hatırlatması: tek seferlik gün ve yıllık günler bir gün
 * önce ve o gün; haftalık ve aylık günler yalnızca o gün, ilk tarihlerinden
 * itibaren. Aylık gün o ayda yoksa ayın son günü (31 → 30 Nisan). Eski
 * sürümler yalnızca `isAnniversary` (yıllık) yazar.
 */
function countdownReminderFor(countdown, today) {
  const target = dayOf(countdown && countdown.targetDate);
  if (!target || !today) return null;
  const repeat = countdown.repeat || (countdown.isAnniversary ? 'yearly' : 'none');
  switch (repeat) {
    case 'yearly':
      return yearlyReminderFor(target, today);
    case 'monthly': {
      if (today < target) return null;
      const [ty, tm, td] = today.split('-').map(Number);
      const lastDayOfMonth = new Date(Date.UTC(ty, tm, 0)).getUTCDate();
      return td === Math.min(Number(target.slice(8, 10)), lastDayOfMonth) ? 'today' : null;
    }
    case 'weekly': {
      if (today < target) return null;
      const days = Math.round((Date.parse(`${today}T00:00:00Z`) - Date.parse(`${target}T00:00:00Z`)) / DAY_MS);
      return days % 7 === 0 ? 'today' : null;
    }
    default:
      return reminderFor(target, today);
  }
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

// ---------------------------------------------------------------------------
// Bildirim tercihleri (couples/{id}.notifPrefs.{uid})
// ---------------------------------------------------------------------------

/** Kullanıcının tek tek kapatabileceği bildirim türleri (istemcideki liste ile aynı). */
const NOTIF_CATEGORIES = ['pulse', 'dailyQuestion', 'memories', 'notes', 'plans', 'reminders', 'celebrations', 'completed'];

/** Varsayılanı kapalı türler: yalnızca üye `on` listesine eklediyse gönderilir. */
const OPT_IN_CATEGORIES = ['completed'];

/** Push verisindeki `type` → tür. Listede olmayanlar (ör. mod değişikliği) kapatılamaz. */
const TYPE_CATEGORY = {
  thinking_of_you: 'pulse',
  daily_question: 'dailyQuestion',
  memory: 'memories',
  note: 'notes',
  events: 'plans',
  tasks: 'plans',
  shopping: 'plans',
  bucket: 'plans',
  countdowns: 'plans',
  watchlist: 'plans',
  reunion: 'plans',
  reminder: 'reminders',
  event_reminder: 'reminders',
  reunion_memory: 'reminders',
  celebration: 'celebrations',
  nudge: 'dailyQuestion',
  reaction_answer: 'dailyQuestion',
  reaction_memory: 'memories',
  on_this_day: 'memories',
  reaction_note: 'notes',
  task_done: 'completed',
  shopping_done: 'completed',
};

const QUIET_DEFAULT = { quiet: true, quietStart: 23, quietEnd: 8 };

function validHour(v, fallback) {
  return Number.isInteger(v) && v >= 0 && v <= 23 ? v : fallback;
}

/** Tercihler; alan yoksa hepsi açık ve sessiz saat 23:00–08:00. */
function notifPrefsOf(couple, uid) {
  const raw = (couple && couple.notifPrefs && couple.notifPrefs[uid]) || {};
  return {
    off: Array.isArray(raw.off) ? raw.off.filter((c) => NOTIF_CATEGORIES.includes(c)) : [],
    on: Array.isArray(raw.on) ? raw.on.filter((c) => OPT_IN_CATEGORIES.includes(c)) : [],
    quiet: typeof raw.quiet === 'boolean' ? raw.quiet : QUIET_DEFAULT.quiet,
    quietStart: validHour(raw.quietStart, QUIET_DEFAULT.quietStart),
    quietEnd: validHour(raw.quietEnd, QUIET_DEFAULT.quietEnd),
  };
}

/** [hour] sessiz saatlerin içinde mi? Gece yarısını aşan aralık (23 → 8) desteklenir. */
function isQuietHour(hour, prefs) {
  if (!prefs.quiet || prefs.quietStart === prefs.quietEnd) return false;
  const { quietStart: s, quietEnd: e } = prefs;
  return s < e ? hour >= s && hour < e : hour >= s || hour < e;
}

/**
 * Sessiz saatte de giden hazır sinyaller: günaydın ve iyi geceler en çok tam
 * bu saatlerde gönderilir. Tür kapatıldıysa yine gönderilmez.
 */
const QUIET_EXEMPT_PULSES = ['morning', 'night'];

/** Push verisi sessiz saatten muaf bir sinyal mi? */
function ignoresQuietHours(data) {
  return !!data && data.type === 'thinking_of_you' && QUIET_EXEMPT_PULSES.includes(data.kind);
}

/**
 * Üyeye bu türde push gidebilir mi (kapattığı tür ya da kendi saatinde sessiz
 * saat değilse). [ignoreQuiet]: sessiz saat kontrol edilmez.
 */
function shouldNotify(couple, uid, type, now = Date.now(), { ignoreQuiet = false } = {}) {
  const prefs = notifPrefsOf(couple, uid);
  const category = TYPE_CATEGORY[type];
  if (category && prefs.off.includes(category)) return false;
  if (OPT_IN_CATEGORIES.includes(category) && !prefs.on.includes(category)) return false;
  if (ignoreQuiet) return true;
  return !isQuietHour(localNow(couple, uid, now).hour, prefs);
}

// ---------------------------------------------------------------------------
// Takvim planı hatırlatmaları
// ---------------------------------------------------------------------------

const EVENT_LEAD_MIN = 60;
const EVENT_WINDOW_MIN = 15; // notifyEventReminders bu aralıkla çalışır

/**
 * Saatli plan mı? İstemci saatsiz planları gece yarısıyla yazar
 * (plans_screen: saat 00:00 değilse saatli).
 */
function isTimedEvent(event) {
  if (!event || event.isAllDay === true || typeof event.date !== 'string') return false;
  const m = /T(\d{2}):(\d{2})/.exec(event.date);
  return !!m && (m[1] !== '00' || m[2] !== '00');
}

function wallClockMs(iso) {
  const m = typeof iso === 'string' && /^(\d{4}-\d{2}-\d{2})T(\d{2}):(\d{2})/.exec(iso);
  return m ? Date.parse(`${m[1]}T${m[2]}:${m[3]}:00Z`) : NaN;
}

/**
 * Plan saati (üyenin kendi duvar saatiyle, uygulamada gördüğü gibi) ile
 * [local] arasındaki fark (lead - window, lead] dakika aralığındaysa true:
 * 15 dakikada bir çalışan görevde her plan tam bir kez yakalanır.
 */
function eventReminderDue(eventIso, local, leadMin = EVENT_LEAD_MIN, windowMin = EVENT_WINDOW_MIN) {
  if (!local) return false;
  const pad = (n) => String(n).padStart(2, '0');
  const nowMs = Date.parse(`${local.day}T${pad(local.hour)}:${pad(local.minute || 0)}:00Z`);
  const diffMin = (wallClockMs(eventIso) - nowMs) / 60000;
  return Number.isFinite(diffMin) && diffMin > leadMin - windowMin && diffMin <= leadMin;
}

const REUNION_MEMORY_DELAY_MIN = 120;

/**
 * Buluşma saatinden 2 saat sonra (üyenin kendi duvar saatiyle) true; 15
 * dakikada bir çalışan notifyEventReminders her buluşmayı bir kez yakalar.
 */
function reunionMemoryDue(reunionIso, local) {
  return eventReminderDue(reunionIso, local, -REUNION_MEMORY_DELAY_MIN, EVENT_WINDOW_MIN);
}

/** "14:30" */
function eventTimeText(iso) {
  const m = typeof iso === 'string' && /T(\d{2}:\d{2})/.exec(iso);
  return m ? m[1] : '';
}

/**
 * Planlar yerel saatle (saat dilimi olmadan) yazıldığı için, şu andan
 * -15 / +16 saatlik aralık dünyadaki tüm saat dilimlerini kapsar.
 */
function eventQueryRange(now = Date.now()) {
  return {
    from: new Date(now - 15 * 60 * 60 * 1000).toISOString().slice(0, 16),
    to: new Date(now + 16 * 60 * 60 * 1000).toISOString().slice(0, 16),
  };
}

// ---------------------------------------------------------------------------
// Doğum günü (couples/{id}.birthdays.{uid} = 'YYYY-MM-DD')
// ---------------------------------------------------------------------------

function isLeapYear(y) {
  return (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0;
}

/** Doğum gününün [year] yılındaki günü; 29 Şubat artık yıl değilse 28 Şubat. */
function birthdayInYear(birthDay, year) {
  const mmdd = birthDay.slice(5, 10);
  if (mmdd === '02-29' && !isLeapYear(year)) return `${year}-02-28`;
  return `${year}-${mmdd}`;
}

/**
 * "Geçmiş yıllarda bugün": önceki yıllarda bugünkü tarihe denk gelen anılar
 * (29 Şubat artık yıl olmayan yıllarda 28 Şubat'ta, uygulamadaki kartla aynı).
 * En yenisi, kaç yıl önce olduğu ve kalan anı sayısı; yoksa null.
 */
function onThisDayFor(memories, today) {
  if (!today || !Array.isArray(memories)) return null;
  const year = Number(today.slice(0, 4));
  const hits = memories
    .map((m) => ({ m, day: dayOf(m && m.date) }))
    .filter(({ day }) => day && Number(day.slice(0, 4)) < year && birthdayInYear(day, year) === today)
    .sort((a, b) => (a.day < b.day ? 1 : a.day > b.day ? -1 : 0));
  if (hits.length === 0) return null;
  const { m, day } = hits[0];
  return { id: m.id, title: m.title || '', years: year - Number(day.slice(0, 4)), more: hits.length - 1 };
}

/**
 * "Geçmiş yıllarda bugün" için okunacak tarih aralıkları: önceki her yılda
 * bugünün tarihi (anı tarihleri yerel ISO metni, ör. 2024-12-22T09:00:00.000).
 * Artık yıl olmayan bir yılın 28 Şubat'ında 29 Şubat anıları da dahildir.
 * İlişki başlangıcından 5 yıl öncesine kadar (başlangıç yoksa son 10 yıl);
 * böylece çiftin bütün anıları her gün okunmaz.
 */
function onThisDayRanges(today, startDay) {
  if (!today) return [];
  const year = Number(today.slice(0, 4));
  const mmdd = today.slice(5, 10);
  const startYear = dayOf(startDay) ? Number(startDay.slice(0, 4)) : year - 5;
  const fromYear = Math.max(Math.min(startYear, year - 1) - 5, year - 50);
  const lastMmdd = mmdd === '02-28' && !isLeapYear(year) ? '02-29' : mmdd;
  const ranges = [];
  for (let y = year - 1; y >= fromYear; y--) ranges.push({ from: `${y}-${mmdd}`, to: `${y}-${lastMmdd}\uffff` });
  return ranges;
}

/** Doğum gününe göre bugün: 'today', 'tomorrow', 'week' (7 gün kala) ya da null. */
function birthdayReminderFor(birthDay, today) {
  if (!dayOf(birthDay) || !today) return null;
  const year = Number(today.slice(0, 4));
  const tomorrow = addDays(today, 1);
  const inWeek = addDays(today, 7);
  for (const y of [year, year + 1]) {
    const target = birthdayInYear(birthDay, y);
    if (target === today) return 'today';
    if (target === tomorrow) return 'tomorrow';
    if (target === inWeek) return 'week';
  }
  return null;
}

/** Mod gerçekten bir üye tarafından değiştirildiyse değiştiren uid'i. */
/**
 * Eski sürümlerden kalan, metni hâlâ notta duran kilitli kapsülü mühürlemek
 * için yapılacak yazımları döndürür; gerekmiyorsa null.
 * { sealed: {content, authorId, unlockAtMs}, note: {content: '', sealed: true} }
 */
function sealingFor(note, now = Date.now()) {
  if (!note || typeof note.unlockAtMs !== 'number' || note.unlockAtMs <= now) return null;
  if (typeof note.content !== 'string' || note.content === '' || !note.authorId) return null;
  return {
    sealed: { content: note.content, authorId: note.authorId, unlockAtMs: note.unlockAtMs },
    note: { content: '', sealed: true },
  };
}

/** Vakti gelen mühürlü metnin nota yazılacak alanları; vakti gelmediyse null. */
function unsealingFor(sealed, now = Date.now()) {
  if (!sealed || typeof sealed.unlockAtMs !== 'number' || sealed.unlockAtMs > now) return null;
  return { content: typeof sealed.content === 'string' ? sealed.content : '', sealed: false };
}

function modeChangedBy(before, after) {
  if (!before || !after || !after.mode || before.mode === after.mode) return null;
  const by = after.modeUpdatedBy;
  return Array.isArray(after.memberIds) && after.memberIds.includes(by) ? by : null;
}

/**
 * Çift belgesinde kişiye ait harita alanları (anahtar = uid). Kişi ayrılınca
 * ya da hesabını silince kendi anahtarı hepsinden kaldırılır.
 */
const MEMBER_KEYED_FIELDS = [
  'tokens',
  'photos',
  'notifPrefs',
  'birthdays',
  'nudges',
  'langs',
  'tz',
  'pulseCount',
  'remindedDay',
];

/**
 * Profil fotoğrafı adresinden (indirme URL'si ya da gs://) Storage yolunu
 * çıkarır. Yalnızca bu çiftin alanındaki bir yol döner, yoksa null.
 */
function coupleStoragePath(url, coupleId) {
  if (typeof url !== 'string' || !coupleId) return null;
  let path = null;
  try {
    const u = new URL(url);
    if (u.protocol === 'gs:') {
      path = decodeURIComponent(u.pathname.replace(/^\//, ''));
    } else {
      const m = u.pathname.match(/\/o\/([^/]+)$/);
      if (m) path = decodeURIComponent(m[1]);
    }
  } catch (_) {
    return null;
  }
  if (!path || path.includes('..')) return null;
  return path.startsWith(`couples/${coupleId}/`) ? path : null;
}

module.exports = {
  MEMBER_KEYED_FIELDS,
  coupleStoragePath,
  sealingFor,
  unsealingFor,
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
  yearlyReminderFor,
  onThisDayFor,
  onThisDayRanges,
  countdownReminderFor,
  shouldPushPulse,
  onlyBookkeepingChanged,
  formatDay,
  milestoneFor,
  isNotifiedCollection,
  createdItemTitle,
  isFreshItem,
  message,
  NOTIF_CATEGORIES,
  notifPrefsOf,
  isQuietHour,
  shouldNotify,
  isTimedEvent,
  eventReminderDue,
  reunionMemoryDue,
  eventTimeText,
  eventQueryRange,
  birthdayReminderFor,
  modeChangedBy,
  pulseMessageKey,
  ignoresQuietHours,
  newNudges,
  REACTION_EMOJIS,
  reactionTarget,
  reactionChanges,
  completedBy,
  DONE_MESSAGE_KEYS,
  OPT_IN_CATEGORIES,
};
