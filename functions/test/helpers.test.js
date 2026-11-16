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
  assert.match(h.message('tr', 'thinking', 'Ayşe').title, /seni düşünüyor/);
  assert.match(h.message('en', 'thinking', 'Ayşe').title, /thinking of you/);
  assert.match(h.message('xx', 'note', 'Ayşe', true).body, /Zaman kapsülü/);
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
  assert.deepEqual(h.localNow(zoned, 'a', now), { day: '2026-11-17', hour: 1 });
  assert.deepEqual(h.localNow(zoned, 'b', now), { day: '2026-11-16', hour: 17 });
  assert.deepEqual(h.localNow({}, 'a', now), { day: '2026-11-16', hour: 22 });
  assert.deepEqual(h.localNow({ tz: { a: { name: 'Not/AZone', offsetMinutes: 60 } } }, 'a', now), {
    day: '2026-11-16',
    hour: 23,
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
  assert.match(h.message('tr', 'shopping', 'Ayşe', 'Süt').title, /Ayşe alışveriş/);
  assert.equal(h.message('tr', 'shopping', 'Ayşe', 'Süt').body, 'Süt');
  assert.match(h.message('en', 'bucket', 'Berk', 'Paris').title, /Berk added a new dream/);
  assert.equal(h.message('tr', 'reunionChanged', 'Ayşe', '20 Kasım', 'İzmir').body, '20 Kasım · İzmir');
  assert.equal(h.message('en', 'reunionChanged', 'Ayşe', 'November 20', '').body, 'November 20');
  assert.equal(h.message('tr', 'reunionTomorrow', '').body, 'Geri sayım bitmek üzere.');
  assert.match(h.message('en', 'specialDayToday', 'Birthday').title, /Today: Birthday/);
});
