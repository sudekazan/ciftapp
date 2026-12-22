'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const h = require('../lib/helpers');

const couple = {
  memberIds: ['a', 'b'],
  user1Id: 'a',
  user1Name: 'Ayşe',
  user2Id: 'b',
  user2Name: 'Berk',
  langs: { b: 'en' },
};

test('partnerOf / nameOf / langOf', () => {
  assert.equal(h.partnerOf(couple, 'a'), 'b');
  assert.equal(h.partnerOf({ memberIds: ['a'] }, 'a'), null);
  assert.equal(h.nameOf(couple, 'b'), 'Berk');
  assert.equal(h.langOf(couple, 'b'), 'en');
  assert.equal(h.langOf(couple, 'a'), 'tr');
});

test('affectedUserIds skips anonymous RevenueCat ids', () => {
  const ids = h.affectedUserIds({
    app_user_id: 'uid1',
    original_app_user_id: '$RCAnonymousID:abc',
    aliases: ['uid1', 'uid2'],
    transferred_to: ['uid3'],
  });
  assert.deepEqual(ids.sort(), ['uid1', 'uid2', 'uid3']);
});

test('entitlementExpiryMs handles active, expired and lifetime', () => {
  const now = Date.UTC(2026, 9, 25);
  const sub = (expires) => ({ entitlements: { premium: { expires_date: expires } } });
  assert.equal(h.entitlementExpiryMs(sub('2027-01-01T00:00:00Z'), 'premium', now), Date.UTC(2027, 0, 1));
  assert.equal(h.entitlementExpiryMs(sub('2026-01-01T00:00:00Z'), 'premium', now), null);
  assert.equal(h.entitlementExpiryMs(sub(null), 'premium', now), h.LIFETIME_MS);
  assert.equal(h.entitlementExpiryMs({ entitlements: {} }, 'premium', now), null);
});

test('latestPremium picks the member with the latest active subscription', () => {
  const now = 1000;
  assert.deepEqual(
    h.latestPremium([{ uid: 'a', untilMs: 500 }, { uid: 'b', untilMs: 3000 }, { uid: 'c', untilMs: 2000 }], now),
    { untilMs: 3000, owner: 'b' },
  );
  assert.deepEqual(h.latestPremium([{ uid: 'a', untilMs: null }], now), { untilMs: null, owner: null });
});

test('newAnswerers ignores meta fields', () => {
  assert.deepEqual(h.newAnswerers({ a: 'x' }, { a: 'x', b: 'y', updatedAt: 1 }), ['b']);
  assert.deepEqual(h.newAnswerers(undefined, { a: 'x', _order: 1 }), ['a']);
  assert.deepEqual(h.answererIds({ a: 1, b: 2, id: 'q' }), ['a', 'b']);
});

test('messages are localized', () => {
  assert.equal(h.message('tr', 'thinking').title, 'Sevgilin seni düşünüyor 💗');
  assert.equal(h.message('en', 'thinking').title, 'Your love is thinking of you 💗');
  assert.match(h.message('xx', 'note', true).body, /Zaman kapsülü/);
  assert.doesNotMatch(h.message('tr', 'memory', 'Tatil').title, /Ayşe/);
});

test('milestoneFor matches anniversaries, 500-day steps and monthiversaries on the calendar', () => {
  const start = '2024-01-15';
  assert.deepEqual(h.milestoneFor(start, '2025-01-15'), { kind: 'years', n: 1 });
  assert.deepEqual(h.milestoneFor(start, '2026-01-15'), { kind: 'years', n: 2 });
  assert.deepEqual(h.milestoneFor(start, h.addDays(start, 500)), { kind: 'days', n: 500 });
  assert.deepEqual(h.milestoneFor(start, h.addDays(start, 1000)), { kind: 'days', n: 1000 });
  assert.deepEqual(h.milestoneFor(start, '2024-02-15'), { kind: 'months', n: 1 });
  assert.deepEqual(h.milestoneFor(start, '2025-03-15'), { kind: 'months', n: 14 });
  assert.equal(h.milestoneFor(start, start), null);
  assert.equal(h.milestoneFor(start, '2024-02-14'), null);
  assert.equal(h.milestoneFor(start, '2023-12-15'), null);
  assert.equal(h.milestoneFor(null, '2024-02-15'), null);
});

test('anniversaries stay on the date across leap years', () => {
  assert.deepEqual(h.milestoneFor('2023-03-01', '2024-03-01'), { kind: 'years', n: 1 });
  assert.equal(h.milestoneFor('2023-03-01', '2024-02-29'), null);
});

test('monthiversaries of the 31st fall on the last day of shorter months', () => {
  assert.deepEqual(h.milestoneFor('2025-01-31', '2025-02-28'), { kind: 'months', n: 1 });
  assert.deepEqual(h.milestoneFor('2025-01-31', '2025-04-30'), { kind: 'months', n: 3 });
  assert.equal(h.milestoneFor('2025-01-31', '2025-03-30'), null);
});

test('milestone messages carry the right count', () => {
  assert.match(h.message('tr', 'milestoneDays', 500).title, /500 gün/);
  assert.match(h.message('tr', 'milestoneYears', 2).title, /2\. yıldönümünüz/);
  assert.match(h.message('tr', 'milestoneMonths', 3).title, /3\. ay dönümünüz/);
  assert.match(h.message('en', 'milestoneYears', 1).title, /1st anniversary/);
  assert.match(h.message('en', 'milestoneYears', 2).title, /2nd anniversary/);
  assert.match(h.message('en', 'milestoneMonths', 1).body, /1 month today/);
});

test('dayOf reads the date part of client ISO strings', () => {
  assert.equal(h.dayOf('2026-11-20T18:30:00.000'), '2026-11-20');
  assert.equal(h.dayOf('2026-11-20'), '2026-11-20');
  assert.equal(h.dayOf(''), null);
  assert.equal(h.dayOf(undefined), null);
});

test('localNow uses the member time zone, then the offset, then UTC', () => {
  const now = Date.UTC(2026, 10, 16, 22, 30); // 16 Kasım 22:30 UTC
  const zoned = { tz: { a: { name: 'Europe/Istanbul' }, b: { offsetMinutes: -300 } } };
  assert.deepEqual(h.localNow(zoned, 'a', now), { day: '2026-11-17', hour: 1, minute: 30 });
  assert.deepEqual(h.localNow(zoned, 'b', now), { day: '2026-11-16', hour: 17, minute: 30 });
  assert.deepEqual(h.localNow({}, 'a', now), { day: '2026-11-16', hour: 22, minute: 30 });
  assert.deepEqual(h.localNow({ tz: { a: { name: 'Not/AZone', offsetMinutes: 60 } } }, 'a', now), {
    day: '2026-11-16',
    hour: 23,
    minute: 30,
  });
});

test('reminderFor fires the day before and on the day', () => {
  assert.equal(h.reminderFor('2026-11-17', '2026-11-16'), 'tomorrow');
  assert.equal(h.reminderFor('2026-11-16', '2026-11-16'), 'today');
  assert.equal(h.reminderFor('2026-12-01', '2026-11-30'), 'tomorrow');
  assert.equal(h.reminderFor('2026-11-18', '2026-11-16'), null);
  assert.equal(h.reminderFor('2026-11-15', '2026-11-16'), null);
  assert.equal(h.reminderFor(null, '2026-11-16'), null);
});

test('formatDay writes the date in the member language', () => {
  assert.equal(h.formatDay('2026-11-20', 'tr'), '20 Kasım');
  assert.equal(h.formatDay('2026-11-20', 'en'), 'November 20');
});

test('created item titles come from the right field, other collections are ignored', () => {
  assert.equal(h.createdItemTitle('shopping', { name: 'Süt' }, 'tr'), 'Süt');
  assert.equal(h.createdItemTitle('events', { title: 'Akşam yemeği' }, 'tr'), 'Akşam yemeği');
  assert.equal(h.createdItemTitle('countdowns', { titleTr: 'Doğum günü', titleEn: 'Birthday' }, 'en'), 'Birthday');
  assert.equal(h.createdItemTitle('countdowns', { titleTr: 'Doğum günü' }, 'en'), 'Doğum günü');
  assert.equal(h.isNotifiedCollection('memories'), false);
  assert.equal(h.isNotifiedCollection('answers'), false);
  assert.equal(h.isNotifiedCollection('toString'), false);
  assert.equal(h.isNotifiedCollection('bucket'), true);
});

test('isFreshItem skips items uploaded from before pairing or long ago', () => {
  const now = Date.UTC(2026, 10, 16, 12, 0);
  const pairedAt = now - 2 * 60 * 1000;
  assert.equal(h.isFreshItem({ _order: now - 1000 }, pairedAt, now), true);
  assert.equal(h.isFreshItem({ _order: now - 1000 }, null, now), true);
  assert.equal(h.isFreshItem({ _order: now - 5 * 60 * 1000 }, pairedAt, now), false);
  assert.equal(h.isFreshItem({ _order: now - 20 * 60 * 1000 }, null, now), false);
  assert.equal(h.isFreshItem({}, null, now), false);
});

test('new item and reunion messages include who and what', () => {
  assert.match(h.message('tr', 'shopping', 'Süt').title, /^Sevgilin alışveriş/);
  assert.equal(h.message('tr', 'shopping', 'Süt').body, 'Süt');
  assert.match(h.message('en', 'bucket', 'Paris').title, /^Your love added a new dream/);
  assert.equal(h.message('tr', 'reunionChanged', '20 Kasım', 'İzmir').body, '20 Kasım · İzmir');
  assert.equal(h.message('en', 'reunionChanged', 'November 20', '').body, 'November 20');
  assert.match(h.message('tr', 'reunionRemoved').title, /kaldırdı/);
  assert.equal(h.message('tr', 'reunionTomorrow', '').body, 'Geri sayım bitmek üzere.');
  assert.match(h.message('en', 'specialDayToday', 'Birthday').title, /Today: Birthday/);
});

test('yearly special days remind every year, also across new year', () => {
  assert.equal(h.yearlyReminderFor('2019-06-10', '2026-06-10'), 'today');
  assert.equal(h.yearlyReminderFor('2019-06-10', '2026-06-09'), 'tomorrow');
  assert.equal(h.yearlyReminderFor('2019-01-01', '2026-12-31'), 'tomorrow');
  assert.equal(h.yearlyReminderFor('2019-06-10', '2026-06-11'), null);
});

test('a yearly 29 February is kept on 28 February in other years', () => {
  assert.equal(h.yearlyReminderFor('2024-02-29', '2027-02-27'), 'tomorrow');
  assert.equal(h.yearlyReminderFor('2024-02-29', '2027-02-28'), 'today');
  assert.equal(h.yearlyReminderFor('2024-02-29', '2027-03-01'), null);
  assert.equal(h.yearlyReminderFor('2024-02-29', '2028-02-28'), 'tomorrow');
  assert.equal(h.yearlyReminderFor('2024-02-29', '2028-02-29'), 'today');
  const yearly = { targetDate: '2024-02-29T00:00:00.000', repeat: 'yearly' };
  assert.equal(h.countdownReminderFor(yearly, '2027-02-28'), 'today');
});

test('pulse pushes are throttled when the same sender taps repeatedly', () => {
  const p = (sec, sender = 'a') => ({ senderId: sender, iso: `2026-01-01T00:00:${String(sec).padStart(2, '0')}Z` });
  assert.equal(h.shouldPushPulse(p(0), null), true);
  assert.equal(h.shouldPushPulse(p(10), p(0)), false);
  assert.equal(h.shouldPushPulse(p(30), p(0)), true);
  assert.equal(h.shouldPushPulse(p(5, 'b'), p(0, 'a')), true);
  assert.equal(h.shouldPushPulse(p(0), p(0)), false);
});

test('a different signal right after a heart is still pushed', () => {
  const p = (sec, kind) => ({ senderId: 'a', kind, iso: `2026-01-01T00:00:${String(sec).padStart(2, '0')}Z` });
  assert.equal(h.shouldPushPulse(p(5, 'hug'), p(0, 'heart')), true);
  assert.equal(h.shouldPushPulse(p(5, 'night'), p(0)), true);
  assert.equal(h.shouldPushPulse(p(5, 'hug'), p(0, 'hug')), false);
  assert.equal(h.shouldPushPulse(p(5, 'heart'), p(0)), false);
});

test('bookkeeping-only couple writes are ignored', () => {
  assert.equal(h.onlyBookkeepingChanged({ a: 1, remindedDay: {} }, { a: 1, remindedDay: { x: '2026-01-01' } }), true);
  assert.equal(h.onlyBookkeepingChanged({ a: 1 }, { a: 2 }), false);
});

test('notification prefs: defaults, muted categories and quiet hours across midnight', () => {
  assert.deepEqual(h.notifPrefsOf({}, 'a'), { off: [], on: [], quiet: true, quietStart: 23, quietEnd: 8 });
  const prefs = h.notifPrefsOf({ notifPrefs: { a: { off: ['pulse', 'nope'], quiet: false, quietStart: 99 } } }, 'a');
  assert.deepEqual(prefs, { off: ['pulse'], on: [], quiet: false, quietStart: 23, quietEnd: 8 });

  const night = { quiet: true, quietStart: 23, quietEnd: 8 };
  assert.equal(h.isQuietHour(23, night), true);
  assert.equal(h.isQuietHour(3, night), true);
  assert.equal(h.isQuietHour(8, night), false);
  assert.equal(h.isQuietHour(12, night), false);
  assert.equal(h.isQuietHour(14, { quiet: true, quietStart: 13, quietEnd: 15 }), true);
  assert.equal(h.isQuietHour(3, { ...night, quiet: false }), false);

  const noon = Date.UTC(2026, 10, 16, 12, 0);
  const c = { notifPrefs: { a: { off: ['pulse'] } } };
  assert.equal(h.shouldNotify(c, 'a', 'thinking_of_you', noon), false);
  assert.equal(h.shouldNotify(c, 'a', 'memory', noon), true);
  assert.equal(h.shouldNotify(c, 'a', 'mode', noon), true); // kapatılamayan tür
  assert.equal(h.shouldNotify(c, 'a', 'memory', Date.UTC(2026, 10, 16, 2, 0)), false); // sessiz saat
  assert.equal(h.shouldNotify(c, 'a', 'celebration', noon), true);
});

test('timed events are reminded once, one hour before, in the member wall clock', () => {
  assert.equal(h.isTimedEvent({ date: '2026-11-20T14:30:00.000' }), true);
  assert.equal(h.isTimedEvent({ date: '2026-11-20T00:00:00.000' }), false);
  assert.equal(h.isTimedEvent({ date: '2026-11-20T14:30:00.000', isAllDay: true }), false);
  assert.equal(h.isTimedEvent({}), false);

  const ev = '2026-11-20T15:00:00.000';
  assert.equal(h.eventReminderDue(ev, { day: '2026-11-20', hour: 14, minute: 0 }), true);
  assert.equal(h.eventReminderDue(ev, { day: '2026-11-20', hour: 13, minute: 45 }), false);
  assert.equal(h.eventReminderDue(ev, { day: '2026-11-20', hour: 14, minute: 15 }), false);
  // 15 dakikalık her çalışmada yalnızca biri yakalar.
  const runs = [0, 15, 30, 45].map((m) => h.eventReminderDue('2026-11-20T15:10:00.000', { day: '2026-11-20', hour: 14, minute: m }));
  assert.deepEqual(runs, [false, true, false, false]);
  // Gece yarısını aşan plan.
  assert.equal(h.eventReminderDue('2026-11-21T00:30:00.000', { day: '2026-11-20', hour: 23, minute: 30 }), true);
  assert.equal(h.eventTimeText(ev), '15:00');

  const range = h.eventQueryRange(Date.UTC(2026, 10, 20, 12, 0));
  assert.deepEqual(range, { from: '2026-11-19T21:00', to: '2026-11-21T04:00' });
  assert.match(h.message('tr', 'eventSoon', 'Sinema', '15:00').title, /^1 saat sonra: Sinema/);
  assert.equal(h.message('en', 'eventSoon', 'Cinema', '15:00').body, 'At 15:00');
});

test('reunion memory push: once, 2 hours after the reunion time', () => {
  const reunion = '2026-12-20T18:30:00.000';
  const runs = [15, 30, 45, 60].map((m) =>
    h.reunionMemoryDue(reunion, { day: '2026-12-20', hour: m === 60 ? 21 : 20, minute: m % 60 }),
  );
  assert.deepEqual(runs, [false, true, false, false]);
  assert.equal(h.reunionMemoryDue(reunion, { day: '2026-12-20', hour: 18, minute: 30 }), false);
  // Gece yarısını aşan.
  assert.equal(h.reunionMemoryDue('2026-12-20T23:00:00.000', { day: '2026-12-21', hour: 1, minute: 0 }), true);
  assert.match(h.message('tr', 'reunionMemory').title, /nasıl geçti/);
});

test('birthday reminders: a week, a day and on the day, also across new year and Feb 29', () => {
  assert.equal(h.birthdayReminderFor('1998-06-10', '2026-06-03'), 'week');
  assert.equal(h.birthdayReminderFor('1998-06-10', '2026-06-09'), 'tomorrow');
  assert.equal(h.birthdayReminderFor('1998-06-10', '2026-06-10'), 'today');
  assert.equal(h.birthdayReminderFor('1998-06-10', '2026-06-05'), null);
  assert.equal(h.birthdayReminderFor('1998-01-03', '2026-12-27'), 'week');
  assert.equal(h.birthdayReminderFor('2000-02-29', '2027-02-28'), 'today');
  assert.equal(h.birthdayReminderFor('2000-02-29', '2028-02-29'), 'today');
  assert.equal(h.birthdayReminderFor(undefined, '2026-06-10'), null);
  assert.match(h.message('tr', 'partnerBirthdayWeek').title, /1 hafta/);
  assert.match(h.message('en', 'birthdayOwn').title, /Happy birthday/);
});

test('mode change is reported only when a member changed it', () => {
  const base = { memberIds: ['a', 'b'], mode: 'long_distance' };
  assert.equal(h.modeChangedBy(base, { ...base, mode: 'co_living', modeUpdatedBy: 'a' }), 'a');
  assert.equal(h.modeChangedBy(base, { ...base, modeUpdatedBy: 'a' }), null);
  assert.equal(h.modeChangedBy(base, { ...base, mode: 'co_living', modeUpdatedBy: 'x' }), null);
  assert.equal(h.modeChangedBy(null, { ...base, mode: 'co_living', modeUpdatedBy: 'a' }), null);
  assert.match(h.message('tr', 'modeChanged', 'co_living').body, /Birlikte Yaşıyoruz/);
});

test('ready-made signals pick their own message, unknown kinds fall back to the heart', () => {
  assert.equal(h.pulseMessageKey({ kind: 'morning' }), 'pulseMorning');
  assert.equal(h.pulseMessageKey({ kind: 'hug' }), 'pulseHug');
  assert.equal(h.pulseMessageKey({}), 'thinking');
  assert.equal(h.pulseMessageKey({ kind: 'evil' }), 'thinking');
  assert.match(h.message('tr', 'pulseNight').title, /Sevgilinden/);
});

test('good morning / good night pulses ignore quiet hours but not a turned-off category', () => {
  assert.equal(h.ignoresQuietHours({ type: 'thinking_of_you', kind: 'morning' }), true);
  assert.equal(h.ignoresQuietHours({ type: 'thinking_of_you', kind: 'night' }), true);
  assert.equal(h.ignoresQuietHours({ type: 'thinking_of_you', kind: 'heart' }), false);
  assert.equal(h.ignoresQuietHours({ type: 'thinking_of_you', kind: 'hug' }), false);
  assert.equal(h.ignoresQuietHours({ type: 'memory', kind: 'night' }), false);

  const night = Date.UTC(2026, 10, 16, 23, 30); // varsayılan sessiz saat (UTC)
  assert.equal(h.shouldNotify({}, 'a', 'thinking_of_you', night), false);
  assert.equal(h.shouldNotify({}, 'a', 'thinking_of_you', night, { ignoreQuiet: true }), true);
  const off = { notifPrefs: { a: { off: ['pulse'] } } };
  assert.equal(h.shouldNotify(off, 'a', 'thinking_of_you', night, { ignoreQuiet: true }), false);
});

test('nudges are pushed once per member and UTC day', () => {
  const now = Date.UTC(2026, 10, 27, 12);
  const base = { memberIds: ['a', 'b'] };
  const n = (day, kind = 'daily') => ({ day, kind, iso: 'x' });
  assert.deepEqual(h.newNudges(base, { ...base, nudges: { a: n('2026-11-27') } }, now), [
    { uid: 'a', kind: 'daily', messageKey: 'nudgeDaily' },
  ]);
  // Same day again (another kind too): no second push.
  assert.deepEqual(
    h.newNudges({ ...base, nudges: { a: n('2026-11-27') } }, { ...base, nudges: { a: n('2026-11-27', 'quiz') } }, now),
    [],
  );
  // Yesterday's nudge stays, a new day is allowed.
  assert.equal(h.newNudges({ ...base, nudges: { a: n('2026-11-26') } }, { ...base, nudges: { a: n('2026-11-27', 'quiz') } }, now).length, 1);
  // Not today, unknown kind or non-member: ignored.
  assert.deepEqual(h.newNudges(base, { ...base, nudges: { a: n('2026-11-28') } }, now), []);
  assert.deepEqual(h.newNudges(base, { ...base, nudges: { a: n('2026-11-27', 'spam') } }, now), []);
  assert.deepEqual(h.newNudges(base, { ...base, nudges: { z: n('2026-11-27') } }, now), []);
  assert.equal(h.shouldNotify({ notifPrefs: { b: { off: ['dailyQuestion'] } } }, 'b', 'nudge', now), false);
});

test('reactions: new emoji or comment is reported, removal and read receipts are not', () => {
  assert.deepEqual(h.reactionTarget('memory_abc'), { target: 'memory', id: 'abc' });
  assert.deepEqual(h.reactionTarget('answer_dq1@2026-11-27'), { target: 'answer', id: 'dq1@2026-11-27' });
  assert.equal(h.reactionTarget('other_abc'), null);

  assert.deepEqual(h.reactionChanges(null, { a: { emoji: '❤️', comment: null } }), [{ uid: 'a', emoji: '❤️', comment: null }]);
  assert.deepEqual(h.reactionChanges({ a: { emoji: '❤️' } }, { a: { emoji: '❤️', comment: ' Çok güzel ' } }), [
    { uid: 'a', emoji: null, comment: 'Çok güzel' },
  ]);
  assert.deepEqual(h.reactionChanges({ a: { emoji: '❤️' } }, { a: { emoji: null } }), []);
  assert.deepEqual(h.reactionChanges({ a: { emoji: '❤️' } }, { a: { emoji: '❤️' }, seen_b: 'x' }), []);
  assert.deepEqual(h.reactionChanges(null, { a: { emoji: '💩' } }), []);
  assert.equal(h.reactionChanges(null, { a: { comment: 'x'.repeat(300) } })[0].comment.length, 140);

  assert.equal(h.message('tr', 'reaction', 'note', '🔥').title, 'Sevgilin notuna 🔥 bıraktı');
  assert.equal(h.message('en', 'reactionComment', 'answer', 'aw').body, 'aw');
  assert.equal(h.shouldNotify({ notifPrefs: { b: { off: ['memories'] } } }, 'b', 'reaction_memory', Date.UTC(2026, 0, 1, 12)), false);
});

test('completed tasks / bought items: opt-in, reported only on the false → true change', () => {
  assert.equal(h.completedBy('tasks', { isCompleted: false }, { isCompleted: true, completedBy: 'a' }), 'a');
  assert.equal(h.completedBy('tasks', { isCompleted: true }, { isCompleted: true, completedBy: 'a' }), null);
  assert.equal(h.completedBy('shopping', { isBought: false }, { isBought: true, completedBy: 'b' }), 'b');
  assert.equal(h.completedBy('shopping', { isBought: false }, { isBought: true }), null);
  assert.equal(h.completedBy('events', {}, { isCompleted: true, completedBy: 'a' }), null);

  const noon = Date.UTC(2026, 0, 1, 12);
  assert.equal(h.shouldNotify({}, 'a', 'task_done', noon), false); // varsayılan kapalı
  assert.equal(h.shouldNotify({ notifPrefs: { a: { on: ['completed'] } } }, 'a', 'shopping_done', noon), true);
  assert.match(h.message('tr', 'shoppingBought', 'Süt').title, /Süt/);
});

test('time capsules: locked text is sealed, opened only when due', () => {
  const now = 1_000_000;
  const locked = { content: 'Seni seviyorum', authorId: 'a', unlockAtMs: now + 1 };
  assert.deepEqual(h.sealingFor(locked, now), {
    sealed: { content: 'Seni seviyorum', authorId: 'a', unlockAtMs: now + 1 },
    note: { content: '', sealed: true },
  });
  assert.equal(h.sealingFor({ ...locked, content: '' }, now), null); // zaten mühürlü
  assert.equal(h.sealingFor({ ...locked, unlockAtMs: now }, now), null); // açık
  assert.equal(h.sealingFor({ content: 'not', authorId: 'a' }, now), null); // kapsül değil

  assert.equal(h.unsealingFor({ content: 'x', unlockAtMs: now + 1 }, now), null);
  assert.deepEqual(h.unsealingFor({ content: 'x', unlockAtMs: now }, now), { content: 'x', sealed: false });
});

test('MEMBER_KEYED_FIELDS covers every per-member map', () => {
  for (const field of ['tokens', 'photos', 'notifPrefs', 'birthdays', 'nudges', 'langs', 'tz', 'pulseCount', 'remindedDay']) {
    assert.ok(h.MEMBER_KEYED_FIELDS.includes(field), field);
  }
});

test('coupleStoragePath reads only paths inside the couple space', () => {
  const url =
    'https://firebasestorage.googleapis.com/v0/b/demo.appspot.com/o/couples%2Fc1%2Favatars%2Fa.jpg?alt=media&token=t';
  assert.equal(h.coupleStoragePath(url, 'c1'), 'couples/c1/avatars/a.jpg');
  assert.equal(h.coupleStoragePath('gs://demo.appspot.com/couples/c1/avatars/a.jpg', 'c1'), 'couples/c1/avatars/a.jpg');
  assert.equal(h.coupleStoragePath(url, 'c2'), null);
  assert.equal(
    h.coupleStoragePath('https://firebasestorage.googleapis.com/v0/b/x/o/couples%2Fc1%2F..%2Fc2%2Fa.jpg', 'c1'),
    null,
  );
  assert.equal(h.coupleStoragePath('not a url', 'c1'), null);
  assert.equal(h.coupleStoragePath(null, 'c1'), null);
});

test('countdownReminderFor: one-off and yearly days a day ahead, weekly and monthly on the day', () => {
  const once = { targetDate: '2026-03-10T00:00:00.000' };
  assert.equal(h.countdownReminderFor(once, '2026-03-09'), 'tomorrow');
  assert.equal(h.countdownReminderFor(once, '2026-03-10'), 'today');
  assert.equal(h.countdownReminderFor(once, '2027-03-10'), null);

  // Older app versions only write isAnniversary.
  const legacyYearly = { targetDate: '1995-03-10T00:00:00.000', isAnniversary: true };
  assert.equal(h.countdownReminderFor(legacyYearly, '2026-03-09'), 'tomorrow');
  assert.equal(h.countdownReminderFor({ ...legacyYearly, repeat: 'yearly' }, '2026-03-10'), 'today');

  const monthly = { targetDate: '2025-10-31T00:00:00.000', repeat: 'monthly', isAnniversary: false };
  assert.equal(h.countdownReminderFor(monthly, '2026-01-31'), 'today');
  assert.equal(h.countdownReminderFor(monthly, '2026-02-28'), 'today');
  assert.equal(h.countdownReminderFor(monthly, '2026-04-30'), 'today');
  assert.equal(h.countdownReminderFor(monthly, '2026-01-30'), null);
  assert.equal(h.countdownReminderFor(monthly, '2025-09-30'), null);

  const weekly = { targetDate: '2026-03-13T00:00:00.000', repeat: 'weekly' };
  assert.equal(h.countdownReminderFor(weekly, '2026-03-13'), 'today');
  assert.equal(h.countdownReminderFor(weekly, '2026-12-11'), 'today');
  assert.equal(h.countdownReminderFor(weekly, '2026-03-12'), null);
  assert.equal(h.countdownReminderFor(weekly, '2026-03-06'), null);
  assert.equal(h.countdownReminderFor(weekly, '2026-03-14'), null);
});

test('on this day: newest earlier-year memory of today, with how many more', () => {
  const memories = [
    { id: 'm1', title: 'Kapadokya', date: '2024-12-22T09:00:00.000' },
    { id: 'm2', title: 'İlk kar', date: '2025-12-22T18:30:00.000' },
    { id: 'm3', title: 'Bugün', date: '2026-12-22T10:00:00.000' }, // bu yıl: sayılmaz
    { id: 'm4', title: 'Ertesi gün', date: '2025-12-23T10:00:00.000' },
  ];
  assert.deepEqual(h.onThisDayFor(memories, '2026-12-22'), { id: 'm2', title: 'İlk kar', years: 1, more: 1 });
  assert.equal(h.onThisDayFor(memories, '2026-12-24'), null);
  assert.equal(h.onThisDayFor([], '2026-12-22'), null);
  assert.equal(h.onThisDayFor([{ id: 'x', title: 'Bozuk' }], '2026-12-22'), null);
  // 29 Şubat anısı artık yıl olmayan yıllarda 28 Şubat'ta hatırlanır.
  const leap = [{ id: 'l', title: 'Artık gün', date: '2024-02-29T12:00:00.000' }];
  assert.equal(h.onThisDayFor(leap, '2027-02-28').years, 3);
  assert.equal(h.onThisDayFor(leap, '2028-02-28'), null);
  assert.equal(h.onThisDayFor(leap, '2028-02-29').years, 4);
});

test('on this day messages say how long ago and count the rest', () => {
  assert.deepEqual(h.message('tr', 'onThisDay', 2, 'Kapadokya', 0), { title: '2 yıl önce bugün 📸', body: 'Kapadokya' });
  assert.equal(h.message('tr', 'onThisDay', 1, 'Kapadokya', 2).body, 'Kapadokya (+2 anı daha)');
  assert.equal(h.message('en', 'onThisDay', 1, 'Cappadocia', 0).title, '1 year ago today 📸');
  assert.equal(h.message('en', 'onThisDay', 3, 'Cappadocia', 1).body, 'Cappadocia (+1 more)');
});

test('on this day pushes follow the memories setting', () => {
  const noon = Date.parse('2026-06-10T09:00:00Z');
  const off = { ...couple, notifPrefs: { a: { off: ['memories'] } } };
  assert.equal(h.shouldNotify(off, 'a', 'on_this_day', noon), false);
  assert.equal(h.shouldNotify(couple, 'a', 'on_this_day', noon), true);
});

test('on this day reads only today\'s date in earlier years', () => {
  const r = h.onThisDayRanges('2026-12-22', '2024-02-14T00:00:00.000');
  assert.equal(r.length, 7); // 2025 … 2019: başlangıçtan 5 yıl öncesine kadar
  assert.deepEqual(r[0], { from: '2025-12-22', to: '2025-12-22\uffff' });
  assert.equal(r[6].from, '2019-12-22');
  const inRange = (d, x) => d >= x.from && d < x.to;
  assert.equal(inRange('2025-12-22T18:30:00.000', r[0]), true);
  assert.equal(inRange('2025-12-23T00:00:00.000', r[0]), false);
  assert.equal(inRange('2025-12-21T23:59:00.000', r[0]), false);
  // Artık yıl olmayan yılın 28 Şubat'ı 29 Şubat anılarını da kapsar.
  const feb = h.onThisDayRanges('2027-02-28', '2020-01-01');
  assert.equal(inRange('2024-02-29T12:00:00.000', feb.find((x) => x.from.startsWith('2024'))), true);
  assert.equal(h.onThisDayRanges('2026-12-22', undefined).length, 10);
  assert.deepEqual(h.onThisDayRanges(null, '2024-02-14'), []);
});
