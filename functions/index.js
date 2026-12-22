'use strict';

/**
 * Yanyana Cloud Functions
 *
 * - rcWebhook: RevenueCat olaylarını alır, couples/{id}.premiumUntil alanını
 *   günceller → "1 üyelik = 2 kişi" (partner de premium olur).
 * - onCoupleWritten: üyelik değişince çift premium'unu yeniden hesaplar;
 *   "Seni düşünüyorum" sinyalini ve buluşma tarihi değişikliğini partnere bildirir.
 * - onAnswerWritten / onMemoryCreated / onNoteCreated: partnere bildirim.
 * - onReactionWritten: cevaba, anıya ya da nota tepki / yorum bildirimi.
 * - onTaskCompleted / onShoppingBought: isteğe bağlı "tamamlandı / alındı" bildirimi.
 * - onCoupleWritten ayrıca hazır sinyalleri ve "Hatırlat" dürtmesini (günde 1) iletir.
 * - onItemCreated: plan, görev, alışveriş, hayal, özel gün ve izleme listesine
 *   yeni ekleneni partnere bildirir.
 * - notifyUnlockedNotes: 15 dakikada bir vakti gelen zaman kapsüllerinin
 *   mühürlü metnini nota kopyalar ve partnere bildirir.
 * - notifyReminders: her üyeye kendi saatiyle sabah 9'da buluşma ve özel gün
 *   hatırlatması (bir gün önce + o gün), saatsiz takvim planları (o gün),
 *   doğum günü (partnere 1 hafta / 1 gün önce + o gün, sahibine o gün kutlama),
 *   yıldönümü / ay dönümü / 500 gün kutlaması.
 * - notifyEventReminders: saatli takvim planlarını 1 saat önce hatırlatır (15 dk'da bir).
 * - Her push üyenin bildirim tercihlerine (notifPrefs.{uid}: kapattığı türler,
 *   sessiz saatler) uyar.
 * - cleanupDeletedUser: Auth kullanıcısı silinince artık verileri temizler.
 *
 * Gerekli gizli anahtarlar (firebase functions:secrets:set ...):
 * - REVENUECAT_WEBHOOK_AUTH: RevenueCat webhook ayarındaki Authorization değeri
 * - REVENUECAT_SECRET_KEY: RevenueCat gizli API anahtarı (sk_...)
 */

const { setGlobalOptions } = require('firebase-functions/v2');
const { onRequest } = require('firebase-functions/v2/https');
const { onDocumentWritten, onDocumentCreated, onDocumentUpdated } = require('firebase-functions/v2/firestore');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const { defineSecret } = require('firebase-functions/params');
const functionsV1 = require('firebase-functions/v1');
const logger = require('firebase-functions/logger');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue, Timestamp } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const { getStorage } = require('firebase-admin/storage');
const h = require('./lib/helpers');

initializeApp();
const db = getFirestore();

// Firestore veritabanı eur3 çoklu bölgesinde; tetikleyiciler bununla uyumlu bölgede çalışmalı.
const REGION = 'europe-west1';
setGlobalOptions({ region: REGION, maxInstances: 10 });

const ENTITLEMENT_ID = 'premium';
const RC_WEBHOOK_AUTH = defineSecret('REVENUECAT_WEBHOOK_AUTH');
const RC_SECRET_KEY = defineSecret('REVENUECAT_SECRET_KEY');

// ---------------------------------------------------------------------------
// Premium (RevenueCat)
// ---------------------------------------------------------------------------

async function fetchEntitlementExpiry(uid) {
  const res = await fetch(`https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(uid)}`, {
    headers: { Authorization: `Bearer ${RC_SECRET_KEY.value()}` },
  });
  if (!res.ok) throw new Error(`RevenueCat ${res.status} for ${uid}`);
  const body = await res.json();
  return h.entitlementExpiryMs(body.subscriber, ENTITLEMENT_ID);
}

/** Üyelerin users/{uid}.premiumUntil değerlerinden çift premium'unu hesaplar. */
async function refreshCouplePremium(coupleRef, couple) {
  const members = Array.isArray(couple.memberIds) ? couple.memberIds : [];
  const entries = await Promise.all(
    members.map(async (uid) => {
      const user = await db.doc(`users/${uid}`).get();
      const until = user.get('premiumUntil');
      return { uid, untilMs: until ? until.toMillis() : null };
    }),
  );
  const best = h.latestPremium(entries);
  const current = couple.premiumUntil ? couple.premiumUntil.toMillis() : null;
  if (current === best.untilMs && (couple.premiumOwner || null) === best.owner) return;
  await coupleRef.update({
    premiumUntil: best.untilMs == null ? null : Timestamp.fromMillis(best.untilMs),
    premiumOwner: best.owner,
  });
}

exports.rcWebhook = onRequest({ secrets: [RC_WEBHOOK_AUTH, RC_SECRET_KEY] }, async (req, res) => {
  if (req.method !== 'POST' || req.get('Authorization') !== RC_WEBHOOK_AUTH.value()) {
    res.status(401).send('unauthorized');
    return;
  }
  const event = req.body && req.body.event;
  if (!event || event.type === 'TEST') {
    res.status(200).send('ok');
    return;
  }

  try {
    // Olay alanlarına güvenmek yerine güncel durumu RevenueCat'ten okuyoruz
    // (iade, transfer ve sıralı olaylar için en güvenilir yol).
    for (const uid of h.affectedUserIds(event)) {
      const untilMs = await fetchEntitlementExpiry(uid);
      await db.doc(`users/${uid}`).set(
        {
          premiumUntil: untilMs == null ? null : Timestamp.fromMillis(untilMs),
          premiumProduct: event.product_id || null,
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
      const couples = await db.collection('couples').where('memberIds', 'array-contains', uid).get();
      for (const doc of couples.docs) {
        await refreshCouplePremium(doc.ref, doc.data());
      }
    }
    res.status(200).send('ok');
  } catch (e) {
    logger.error('rcWebhook failed', e);
    // 5xx → RevenueCat olayı daha sonra tekrar gönderir.
    res.status(500).send('error');
  }
});

// ---------------------------------------------------------------------------
// Push bildirimleri
// ---------------------------------------------------------------------------

/**
 * [collapseId] verilirse aynı kimlikli yeni bildirim öncekinin yerini alır
 * (art arda eklenen 10 alışveriş ürünü bildirim merkezinde tek satır kalır).
 */
async function sendToMember(couple, uid, payload, data = {}, collapseId = null) {
  const token = couple.tokens && couple.tokens[uid];
  if (!token) return;
  // Kapattığı bildirim türü ya da kendi saatiyle sessiz saat: gönderme.
  if (!h.shouldNotify(couple, uid, data.type, Date.now(), { ignoreQuiet: h.ignoresQuietHours(data) })) return;
  try {
    await getMessaging().send({
      token,
      notification: payload,
      data: Object.fromEntries(Object.entries(data).map(([k, v]) => [k, String(v)])),
      apns: {
        headers: collapseId ? { 'apns-collapse-id': collapseId } : {},
        payload: { aps: { sound: 'default' } },
      },
      android: {
        priority: 'high',
        notification: collapseId ? { sound: 'default', tag: collapseId } : { sound: 'default' },
      },
    });
  } catch (e) {
    logger.warn('push failed', { uid, code: e.code });
  }
}

async function loadCouple(coupleId) {
  const snap = await db.doc(`couples/${coupleId}`).get();
  return snap.exists ? snap.data() : null;
}

function pairedAtMs(couple) {
  return couple.pairedAt && couple.pairedAt.toMillis ? couple.pairedAt.toMillis() : null;
}

exports.onCoupleWritten = onDocumentWritten('couples/{coupleId}', async (event) => {
  const before = event.data.before.exists ? event.data.before.data() : null;
  const after = event.data.after.exists ? event.data.after.data() : null;
  if (!after) return;
  if (before && h.onlyBookkeepingChanged(before, after)) return;

  const membersChanged = JSON.stringify(before && before.memberIds) !== JSON.stringify(after.memberIds);
  if (membersChanged) {
    await refreshCouplePremium(event.data.after.ref, after);
  }

  const pulse = after.lastThinkingOfYou;
  const prevPulse = before && before.lastThinkingOfYou;
  if (h.shouldPushPulse(pulse, prevPulse)) {
    const partner = h.partnerOf(after, pulse.senderId);
    if (partner) {
      await sendToMember(
        after,
        partner,
        h.message(h.langOf(after, partner), h.pulseMessageKey(pulse)),
        { type: 'thinking_of_you', kind: pulse.kind || 'heart' },
        `${event.params.coupleId}-thinking`,
      );
    }
  }

  // "Hatırlat": partner günün sorusunu / günlük oyunu cevaplamadı (üye başına günde 1).
  for (const nudge of h.newNudges(before, after)) {
    const partner = h.partnerOf(after, nudge.uid);
    if (!partner) continue;
    await sendToMember(
      after,
      partner,
      h.message(h.langOf(after, partner), nudge.messageKey),
      { type: 'nudge', kind: nudge.kind },
      `${event.params.coupleId}-nudge`,
    );
  }

  // Buluşma tarihi ya da yeri değişti: değiştirene değil partnerine bildir.
  const reunionDay = h.dayOf(after.reunionDate);
  const changedBy = after.reunionUpdatedBy;
  const reunionChanged =
    before &&
    (before.reunionDate !== after.reunionDate || (before.reunionLocation || '') !== (after.reunionLocation || ''));
  const changerIsMember = Array.isArray(after.memberIds) && after.memberIds.includes(changedBy);
  if (reunionChanged && changedBy && changerIsMember) {
    const partner = h.partnerOf(after, changedBy);
    if (partner) {
      const lang = h.langOf(after, partner);
      const payload = reunionDay
        ? h.message(lang, 'reunionChanged', h.formatDay(reunionDay, lang), after.reunionLocation)
        : h.message(lang, 'reunionRemoved');
      await sendToMember(after, partner, payload, { type: 'reunion' }, `${event.params.coupleId}-reunion`);
    }
  }

  // Mod (uzak mesafe / birlikte yaşıyoruz) iki kişi için birden değişir: partnere haber ver.
  const modeChanger = h.modeChangedBy(before, after);
  if (modeChanger) {
    const partner = h.partnerOf(after, modeChanger);
    if (partner) {
      await sendToMember(
        after,
        partner,
        h.message(h.langOf(after, partner), 'modeChanged', after.mode),
        { type: 'mode' },
        `${event.params.coupleId}-mode`,
      );
    }
  }
});

exports.onItemCreated = onDocumentCreated('couples/{coupleId}/{collection}/{itemId}', async (event) => {
  const { coupleId, collection, itemId } = event.params;
  if (!h.isNotifiedCollection(collection)) return;
  const item = event.data && event.data.data();
  if (!item || !item.authorId) return;
  const couple = await loadCouple(coupleId);
  if (!couple || !h.isFreshItem(item, pairedAtMs(couple))) return;
  const partner = h.partnerOf(couple, item.authorId);
  if (!partner) return;
  const lang = h.langOf(couple, partner);
  await sendToMember(
    couple,
    partner,
    h.message(lang, collection, h.createdItemTitle(collection, item, lang)),
    { type: collection, itemId },
    `${coupleId}-${collection}`,
  );
});

/** Günün sorusu cevabına, anıya ya da nota tepki / yorum: diğer üyeye bildirir. */
exports.onReactionWritten = onDocumentWritten('couples/{coupleId}/reactions/{reactionId}', async (event) => {
  const after = event.data.after.exists ? event.data.after.data() : null;
  if (!after) return;
  const target = h.reactionTarget(event.params.reactionId);
  if (!target) return;
  const changes = h.reactionChanges(event.data.before.exists ? event.data.before.data() : null, after);
  if (changes.length === 0) return;
  const couple = await loadCouple(event.params.coupleId);
  if (!couple) return;
  for (const change of changes) {
    if (!Array.isArray(couple.memberIds) || !couple.memberIds.includes(change.uid)) continue;
    const partner = h.partnerOf(couple, change.uid);
    if (!partner) continue;
    const lang = h.langOf(couple, partner);
    const payload = change.comment
      ? h.message(lang, 'reactionComment', target.target, change.comment)
      : h.message(lang, 'reaction', target.target, change.emoji);
    await sendToMember(
      couple,
      partner,
      payload,
      { type: `reaction_${target.target}`, targetId: target.id },
      `${event.params.coupleId}-reaction-${event.params.reactionId}`,
    );
  }
});

/** Görev tamamlandı / ürün alındı: isteğe bağlı (varsayılan kapalı) bildirim. */
for (const collection of ['tasks', 'shopping']) {
  exports[collection === 'tasks' ? 'onTaskCompleted' : 'onShoppingBought'] = onDocumentUpdated(
    `couples/{coupleId}/${collection}/{itemId}`,
    async (event) => {
      const by = h.completedBy(collection, event.data.before.data(), event.data.after.data());
      if (!by) return;
      const couple = await loadCouple(event.params.coupleId);
      if (!couple || !Array.isArray(couple.memberIds) || !couple.memberIds.includes(by)) return;
      const partner = h.partnerOf(couple, by);
      if (!partner) return;
      const lang = h.langOf(couple, partner);
      const item = event.data.after.data();
      await sendToMember(
        couple,
        partner,
        h.message(lang, h.DONE_MESSAGE_KEYS[collection], h.createdItemTitle(collection, item, lang)),
        { type: collection === 'tasks' ? 'task_done' : 'shopping_done', itemId: event.params.itemId },
        `${event.params.coupleId}-done-${collection}`,
      );
    },
  );
}

exports.onAnswerWritten = onDocumentWritten('couples/{coupleId}/answers/{questionId}', async (event) => {
  const before = event.data.before.exists ? event.data.before.data() : null;
  const after = event.data.after.exists ? event.data.after.data() : null;
  if (!after) return;
  const added = h.newAnswerers(before, after);
  if (added.length === 0) return;

  const couple = await loadCouple(event.params.coupleId);
  if (!couple) return;
  const answerer = added[0];
  const partner = h.partnerOf(couple, answerer);
  if (!partner) return;
  const lang = h.langOf(couple, partner);
  const bothAnswered = h.answererIds(after).includes(partner);
  const payload = bothAnswered ? h.message(lang, 'answersRevealed') : h.message(lang, 'answerWaiting');
  await sendToMember(couple, partner, payload, { type: 'daily_question', questionId: event.params.questionId });
});

exports.onMemoryCreated = onDocumentCreated('couples/{coupleId}/memories/{memoryId}', async (event) => {
  const memory = event.data && event.data.data();
  if (!memory || !memory.authorId) return;
  const couple = await loadCouple(event.params.coupleId);
  if (!couple || !h.isFreshItem(memory, pairedAtMs(couple))) return;
  const partner = h.partnerOf(couple, memory.authorId);
  if (!partner) return;
  await sendToMember(couple, partner, h.message(h.langOf(couple, partner), 'memory', memory.title), {
    type: 'memory',
    memoryId: event.params.memoryId,
  });
});

exports.onNoteCreated = onDocumentCreated('couples/{coupleId}/notes/{noteId}', async (event) => {
  const note = event.data && event.data.data();
  if (!note || !note.authorId) return;
  const couple = await loadCouple(event.params.coupleId);
  if (!couple || !h.isFreshItem(note, pairedAtMs(couple))) return;
  const partner = h.partnerOf(couple, note.authorId);
  if (!partner) return;
  const locked = typeof note.unlockAtMs === 'number' && note.unlockAtMs > Date.now();
  await sendToMember(couple, partner, h.message(h.langOf(couple, partner), 'note', locked), {
    type: 'note',
    noteId: event.params.noteId,
  });
});

/**
 * Zaman kapsülü: kilitliyken metin couples/{id}/sealed/{noteId} belgesinde
 * durur (kurallar gereği yalnızca yazarı okuyabilir). 15 dakikada bir vakti
 * gelen metinler nota kopyalanır, mühür silinir ve partnere bildirim gider.
 * İlk çalışmada eski sürümlerden kalan, metni notta duran kilitli kapsüller
 * bir kez mühürlenir.
 */
exports.notifyUnlockedNotes = onSchedule('every 15 minutes', async () => {
  const stateRef = db.doc('system/noteUnlocks');
  const state = await stateRef.get();
  const now = Date.now();

  if (!state.exists || !state.get('sealedMigrated')) {
    const locked = await db.collectionGroup('notes').where('unlockAtMs', '>', now).get();
    for (const doc of locked.docs) {
      const plan = h.sealingFor(doc.data(), now);
      const coupleRef = doc.ref.parent.parent;
      if (!plan || !coupleRef) continue;
      const batch = db.batch();
      batch.set(coupleRef.collection('sealed').doc(doc.id), plan.sealed);
      batch.update(doc.ref, plan.note);
      await batch.commit();
    }
    await stateRef.set({ sealedMigrated: true }, { merge: true });
  }

  const due = await db.collectionGroup('sealed').where('unlockAtMs', '<=', now).get();
  for (const doc of due.docs) {
    const sealed = doc.data();
    const coupleRef = doc.ref.parent.parent;
    const fields = h.unsealingFor(sealed, now);
    if (!coupleRef || !fields) continue;
    const noteRef = coupleRef.collection('notes').doc(doc.id);
    const opened = await db.runTransaction(async (tx) => {
      const note = await tx.get(noteRef);
      // Not silindiyse mühür de gider.
      if (note.exists) tx.update(noteRef, fields);
      tx.delete(doc.ref);
      return note.exists;
    });
    if (!opened || !sealed.authorId) continue;
    const couple = await loadCouple(coupleRef.id);
    const partner = couple && h.partnerOf(couple, sealed.authorId);
    if (!partner) continue;
    await sendToMember(couple, partner, h.message(h.langOf(couple, partner), 'noteUnlocked'), {
      type: 'note',
      noteId: doc.id,
    });
  }
  await stateRef.set({ lastRunMs: now }, { merge: true });
});

const REMINDER_HOUR = 9;
const MILESTONE_KEYS = { years: 'milestoneYears', days: 'milestoneDays', months: 'milestoneMonths' };

/** Bir çiftin sabah 9 bildirimleri (bkz. notifyReminders). */
async function remindCouple(doc, now) {
  const couple = doc.data();
  const members = Array.isArray(couple.memberIds) ? couple.memberIds : [];
  const reminded = couple.remindedDay || {};
  const due = members
    .map((uid) => ({ uid, ...h.localNow(couple, uid, now) }))
    .filter((m) => m.hour === REMINDER_HOUR && reminded[m.uid] !== m.day);
  if (due.length === 0) return;

  const countdowns = (await doc.ref.collection('countdowns').get()).docs.map((d) => d.data());
  // Üyelerin yerel günleri farklı olabilir: en erken ile en geç gün arasındaki planlar.
  const days = due.map((m) => m.day).sort();
  const events = (
    await doc.ref
      .collection('events')
      .where('date', '>=', days[0])
      .where('date', '<', h.addDays(days[days.length - 1], 1))
      .get()
  ).docs.map((d) => ({ id: d.id, ...d.data() }));
  // "Geçmiş yıllarda bugün": yalnızca önceki yıllarda üyelerin bugününe denk gelen anılar.
  const ranges = [...new Set(days)].flatMap((day) => h.onThisDayRanges(day, couple.startDate));
  const memories = (
    await Promise.all(
      ranges.map((r) =>
        doc.ref.collection('memories').where('date', '>=', r.from).where('date', '<', r.to).select('date', 'title').get(),
      ),
    )
  ).flatMap((snap) => snap.docs.map((d) => ({ id: d.id, ...d.data() })));
  const birthdays = couple.birthdays || {};
  const updates = {};
  // Ayrılan partnerin kaydı (istemci bu alana yazamaz, burada temizlenir).
  for (const key of Object.keys(reminded)) {
    if (!members.includes(key)) updates[`remindedDay.${key}`] = FieldValue.delete();
  }
  for (const { uid, day } of due) {
    const lang = h.langOf(couple, uid);
    const messages = [];
    const celebrations = [];

    const milestone = members.length === 2 ? h.milestoneFor(h.dayOf(couple.startDate), day) : null;
    if (milestone) celebrations.push(h.message(lang, MILESTONE_KEYS[milestone.kind], milestone.n));

    if (h.birthdayReminderFor(birthdays[uid], day) === 'today') celebrations.push(h.message(lang, 'birthdayOwn'));
    const partner = h.partnerOf(couple, uid);
    const partnerBirthday = partner ? h.birthdayReminderFor(birthdays[partner], day) : null;
    if (partnerBirthday) {
      const key = { today: 'partnerBirthdayToday', tomorrow: 'partnerBirthdayTomorrow', week: 'partnerBirthdayWeek' };
      messages.push(h.message(lang, key[partnerBirthday]));
    }

    // Saatsiz planlar o gün sabah; saatliler notifyEventReminders ile 1 saat önce.
    for (const e of events) {
      if (h.dayOf(e.date) === day && !h.isTimedEvent(e)) messages.push(h.message(lang, 'eventToday', e.title || ''));
    }

    const reunion = h.reminderFor(h.dayOf(couple.reunionDate), day);
    if (reunion) {
      messages.push(h.message(lang, reunion === 'today' ? 'reunionToday' : 'reunionTomorrow', couple.reunionLocation));
    }

    for (const c of countdowns) {
      // Tek seferlik, haftalık, aylık ya da yıllık (doğum günü, yıldönümü).
      const when = h.countdownReminderFor(c, day);
      if (!when) continue;
      const title = h.createdItemTitle('countdowns', c, lang);
      messages.push(h.message(lang, when === 'today' ? 'specialDayToday' : 'specialDayTomorrow', title));
    }

    for (const msg of celebrations) {
      await sendToMember(couple, uid, msg, { type: 'celebration' });
    }
    for (const msg of messages) {
      await sendToMember(couple, uid, msg, { type: 'reminder' });
    }
    const past = h.onThisDayFor(memories, day);
    if (past) {
      await sendToMember(
        couple,
        uid,
        h.message(lang, 'onThisDay', past.years, past.title, past.more),
        { type: 'on_this_day', memoryId: past.id },
        `${doc.id}-on-this-day-${day}`,
      );
    }
    updates[`remindedDay.${uid}`] = day;
  }
  await doc.ref.update(updates);
}

/**
 * Saat başı çalışır; yerel saati 9 olan her üyeye o günün bildirimlerini
 * gönderir: buluşma ve özel gün (sayaç) hatırlatması bir gün önce ve o gün
 * (haftalık / aylık özel günler yalnızca o gün),
 * eşleşmiş çiftlere yıldönümü / 500 gün / ay dönümü kutlaması ve önceki
 * yıllarda bugüne denk gelen anı ("geçmiş yıllarda bugün").
 * `remindedDay.{uid}` aynı günün tekrar gönderilmesini önler. Çiftler sayfa
 * sayfa okunur ve gruplar halinde paralel işlenir, böylece kullanıcı sayısı
 * arttıkça zaman aşımına düşmez.
 */
exports.notifyReminders = onSchedule(
  { schedule: '0 * * * *', timeZone: 'UTC', timeoutSeconds: 540, memory: '512MiB' },
  async () => {
    const now = Date.now();
    const PAGE = 300;
    const PARALLEL = 20;
    let last = null;
    for (;;) {
      let q = db.collection('couples').orderBy('__name__').limit(PAGE);
      if (last) q = q.startAfter(last);
      const page = await q.get();
      if (page.empty) break;
      for (let i = 0; i < page.docs.length; i += PARALLEL) {
        await Promise.all(
          page.docs.slice(i, i + PARALLEL).map((doc) =>
            remindCouple(doc, now).catch((e) => logger.warn('reminder failed', { couple: doc.id, e: String(e) })),
          ),
        );
      }
      last = page.docs[page.docs.length - 1];
      if (page.size < PAGE) break;
    }
  },
);

/**
 * 15 dakikada bir çalışır; saatli takvim planlarını her üyeye kendi saatiyle
 * 1 saat önce hatırlatır. Planlar yerel saatle (saat dilimi olmadan) yazıldığı
 * için önce tüm saat dilimlerini kapsayan geniş bir aralık okunur, sonra her
 * üyenin saatine göre süzülür.
 */
exports.notifyEventReminders = onSchedule(
  { schedule: '*/15 * * * *', timeZone: 'UTC', timeoutSeconds: 300 },
  async () => {
    const now = Date.now();
    const { from, to } = h.eventQueryRange(now);
    const events = await db.collectionGroup('events').where('date', '>=', from).where('date', '<', to).get();
    const couples = new Map();
    for (const doc of events.docs) {
      const event = doc.data();
      if (!h.isTimedEvent(event)) continue;
      const coupleRef = doc.ref.parent.parent;
      if (!coupleRef) continue;
      if (!couples.has(coupleRef.id)) couples.set(coupleRef.id, await loadCouple(coupleRef.id));
      const couple = couples.get(coupleRef.id);
      if (!couple) continue;
      for (const uid of Array.isArray(couple.memberIds) ? couple.memberIds : []) {
        if (!h.eventReminderDue(event.date, h.localNow(couple, uid, now))) continue;
        const lang = h.langOf(couple, uid);
        await sendToMember(
          couple,
          uid,
          h.message(lang, 'eventSoon', event.title || '', h.eventTimeText(event.date)),
          { type: 'event_reminder', itemId: doc.id },
          `${coupleRef.id}-event-${doc.id}`,
        ).catch((e) => logger.warn('event reminder failed', { couple: coupleRef.id, e: String(e) }));
      }
    }

    // Buluşmadan 2 saat sonra "nasıl geçti?" bildirimi, anı eklemeye çağırır.
    // Buluşma tarihi de yerel saatle yazıldığı için aralık 2 saat geriye kaydırılır.
    const reunionRange = h.eventQueryRange(now - 2 * 60 * 60 * 1000);
    const reunions = await db
      .collection('couples')
      .where('reunionDate', '>=', reunionRange.from)
      .where('reunionDate', '<', reunionRange.to)
      .get();
    for (const doc of reunions.docs) {
      const couple = doc.data();
      for (const uid of Array.isArray(couple.memberIds) ? couple.memberIds : []) {
        if (!h.reunionMemoryDue(couple.reunionDate, h.localNow(couple, uid, now))) continue;
        await sendToMember(
          couple,
          uid,
          h.message(h.langOf(couple, uid), 'reunionMemory'),
          {
            type: 'reunion_memory',
            date: couple.reunionDate.slice(0, 10),
            ...(couple.reunionLocation ? { location: String(couple.reunionLocation) } : {}),
          },
          `${doc.id}-reunion-memory`,
        ).catch((e) => logger.warn('reunion memory push failed', { couple: doc.id, e: String(e) }));
      }
    }
  },
);

// ---------------------------------------------------------------------------
// Hesap silme yedeği
// ---------------------------------------------------------------------------

/**
 * İstemci hesap silmeyi kendisi yapar; bu fonksiyon yarıda kalan silmelerde
 * (ağ kesintisi vb.) kullanıcıya ait artık verileri temizler.
 */
exports.cleanupDeletedUser = functionsV1
  .region(REGION)
  .auth.user()
  .onDelete(async (user) => {
    const uid = user.uid;
    const couples = await db.collection('couples').where('memberIds', 'array-contains', uid).get();
    for (const doc of couples.docs) {
      const couple = doc.data();
      const remaining = (couple.memberIds || []).filter((m) => m !== uid);
      if (remaining.length === 0) {
        await db.recursiveDelete(doc.ref);
        await getStorage()
          .bucket()
          .deleteFiles({ prefix: `couples/${doc.id}/` })
          .catch((e) => logger.warn('storage cleanup failed', e));
      } else {
        const partner = remaining[0];
        const update = {
          memberIds: [partner],
          user1Id: partner,
          user1Name: h.nameOf(couple, partner),
          user2Id: null,
          user2Name: null,
          // Kalan kişi eski içerik için karar verene kadar yeni partner katılamaz.
          invitePaused: true,
        };
        for (const field of h.MEMBER_KEYED_FIELDS) {
          update[`${field}.${uid}`] = FieldValue.delete();
        }
        await doc.ref.update(update);
        // Silinen kişinin profil fotoğrafı dosyası.
        const photoPath = h.coupleStoragePath((couple.photos || {})[uid], doc.id);
        if (photoPath) {
          await getStorage()
            .bucket()
            .file(photoPath)
            .delete({ ignoreNotFound: true })
            .catch((e) => logger.warn('profile photo cleanup failed', e));
        }
        // Silinen kullanıcının cevapları yeni bir partnere görünmesin.
        for (const collection of ['answers', 'quiz', 'whoMore', 'reactions']) {
          const answers = await doc.ref.collection(collection).get();
          await Promise.all(
            answers.docs
              .filter((d) => uid in d.data() || `day_${uid}` in d.data() || `seen_${uid}` in d.data())
              .map((d) =>
                d.ref.update({
                  [uid]: FieldValue.delete(),
                  [`day_${uid}`]: FieldValue.delete(),
                  [`seen_${uid}`]: FieldValue.delete(),
                }),
              ),
          );
        }
      }
    }
    const invites = await db.collection('invites').where('ownerId', '==', uid).get();
    await Promise.all(invites.docs.map((d) => d.ref.delete()));
    await db.doc(`users/${uid}`).delete();
  });
