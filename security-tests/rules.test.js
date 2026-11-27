'use strict';

// Firestore + Storage güvenlik kuralı testleri. Çalıştırmak için: npm test
// (Firebase emülatörlerini başlatır, testleri koşar ve kapatır.)

const { test, before, after, beforeEach } = require('node:test');
const fs = require('node:fs');
const path = require('node:path');
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require('@firebase/rules-unit-testing');
const {
  doc,
  getDoc,
  setDoc,
  updateDoc,
  deleteDoc,
  collection,
  getDocs,
  serverTimestamp,
  deleteField,
  query,
  where,
} = require('firebase/firestore');
const { ref, uploadString, getBytes } = require('firebase/storage');

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-yanyana',
    firestore: { rules: fs.readFileSync(path.join(__dirname, '..', 'firestore.rules'), 'utf8') },
    storage: { rules: fs.readFileSync(path.join(__dirname, '..', 'storage.rules'), 'utf8') },
  });
});

after(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
});

const db = (uid) => env.authenticatedContext(uid).firestore();
const anonDb = () => env.unauthenticatedContext().firestore();

/** Aynı istemci akışı: çift alanını ve davet kodunu oluştur. */
async function createSpace(uid, coupleId = 'cpl_a', code = 'CFT-AAAAAA') {
  await setDoc(doc(db(uid), 'couples', coupleId), {
    coupleId,
    inviteCode: code,
    user1Id: uid,
    user1Name: 'Ayşe',
    user2Id: null,
    user2Name: null,
    memberIds: [uid],
    tokens: { [uid]: 'token-a' },
    mode: 'long_distance',
    startDate: '2024-01-01T00:00:00.000',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
  await setDoc(doc(db(uid), 'invites', code), {
    coupleId,
    ownerId: uid,
    ownerName: 'Ayşe',
    updatedAt: serverTimestamp(),
  });
}

function joinUpdate(uid, code = 'CFT-AAAAAA', owner = 'alice') {
  return {
    user2Id: uid,
    user2Name: 'Berk',
    memberIds: [owner, uid],
    [`tokens.${uid}`]: 'token-b',
    joinCode: code,
    pairedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

async function pairedCouple() {
  await createSpace('alice');
  await updateDoc(doc(db('bob'), 'couples', 'cpl_a'), joinUpdate('bob'));
}

// --- Çift alanı oluşturma ---

test('a user can create their own couple space and invite', async () => {
  await assertSucceeds(createSpace('alice'));
});

test('a couple space cannot be created with someone else inside', async () => {
  await assertFails(
    setDoc(doc(db('alice'), 'couples', 'cpl_x'), {
      user1Id: 'alice',
      user2Id: null,
      memberIds: ['alice', 'victim'],
      tokens: {},
    }),
  );
});

test('clients cannot grant themselves premium', async () => {
  await assertFails(
    setDoc(doc(db('alice'), 'couples', 'cpl_x'), {
      user1Id: 'alice',
      user2Id: null,
      memberIds: ['alice'],
      tokens: {},
      premiumUntil: new Date(2100, 0, 1),
    }),
  );
  await createSpace('alice');
  await assertFails(updateDoc(doc(db('alice'), 'couples', 'cpl_a'), { premiumUntil: new Date(2100, 0, 1) }));
  await assertFails(setDoc(doc(db('alice'), 'users', 'alice'), { premiumUntil: new Date(2100, 0, 1) }));
});

test("an invite cannot point to someone else's couple space", async () => {
  await createSpace('alice');
  await assertFails(
    setDoc(doc(db('mallory'), 'invites', 'CFT-MMMMMM'), { coupleId: 'cpl_a', ownerId: 'mallory' }),
  );
  // ...and an existing invite cannot be hijacked.
  await assertFails(
    setDoc(doc(db('mallory'), 'invites', 'CFT-AAAAAA'), { coupleId: 'cpl_m', ownerId: 'mallory' }),
  );
});

// --- Gizlilik ---

test('couples cannot be listed or read by strangers', async () => {
  await createSpace('alice');
  await assertFails(getDocs(collection(db('mallory'), 'couples')));
  await assertFails(getDocs(query(collection(db('mallory'), 'couples'), where('inviteCode', '==', 'CFT-AAAAAA'))));
  await assertFails(getDoc(doc(db('mallory'), 'couples', 'cpl_a')));
  await assertFails(getDoc(doc(anonDb(), 'invites', 'CFT-AAAAAA')));
  await assertFails(getDocs(collection(db('mallory'), 'invites')));
});

test('an invite can be read by code but not listed', async () => {
  await createSpace('alice');
  await assertSucceeds(getDoc(doc(db('bob'), 'invites', 'CFT-AAAAAA')));
});

// --- Eşleşme ---

test('a partner can join with the invite code', async () => {
  await createSpace('alice');
  await assertSucceeds(updateDoc(doc(db('bob'), 'couples', 'cpl_a'), joinUpdate('bob')));
  await assertSucceeds(getDoc(doc(db('bob'), 'couples', 'cpl_a')));
});

test('a taken seat cannot be stolen', async () => {
  await pairedCouple();
  await assertFails(updateDoc(doc(db('mallory'), 'couples', 'cpl_a'), joinUpdate('mallory')));
});

test('joining requires the matching invite code', async () => {
  await createSpace('alice');
  await createSpace('carol', 'cpl_c', 'CFT-CCCCCC');
  await assertFails(updateDoc(doc(db('bob'), 'couples', 'cpl_a'), joinUpdate('bob', 'CFT-CCCCCC')));
  await assertFails(updateDoc(doc(db('bob'), 'couples', 'cpl_a'), joinUpdate('bob', 'CFT-NOPE00')));
});

test("a joiner cannot touch other fields or the owner's token", async () => {
  await createSpace('alice');
  await assertFails(
    updateDoc(doc(db('bob'), 'couples', 'cpl_a'), { ...joinUpdate('bob'), premiumUntil: new Date(2100, 0, 1) }),
  );
  await assertFails(
    updateDoc(doc(db('bob'), 'couples', 'cpl_a'), { ...joinUpdate('bob'), 'tokens.alice': 'hijacked' }),
  );
  await assertFails(updateDoc(doc(db('bob'), 'couples', 'cpl_a'), { ...joinUpdate('bob'), mode: 'co_living' }));
});

test('the owner cannot join their own space as the partner', async () => {
  await createSpace('alice');
  await assertFails(updateDoc(doc(db('alice'), 'couples', 'cpl_a'), joinUpdate('alice')));
});

// --- Üye işlemleri ---

test('members share settings and content; strangers cannot', async () => {
  await pairedCouple();
  await assertSucceeds(
    updateDoc(doc(db('bob'), 'couples', 'cpl_a'), {
      'tz.bob': { name: 'Europe/London', offsetMinutes: 0 },
      reunionDate: '2030-01-01T00:00:00.000',
    }),
  );
  await assertSucceeds(setDoc(doc(db('alice'), 'couples', 'cpl_a', 'memories', 'm1'), { id: 'm1', title: 'İlk' }));
  await assertSucceeds(getDoc(doc(db('bob'), 'couples', 'cpl_a', 'memories', 'm1')));
  await assertFails(getDoc(doc(db('mallory'), 'couples', 'cpl_a', 'memories', 'm1')));
  await assertFails(setDoc(doc(db('mallory'), 'couples', 'cpl_a', 'memories', 'm2'), { id: 'm2' }));
  await assertFails(updateDoc(doc(db('mallory'), 'couples', 'cpl_a'), { mode: 'co_living' }));
});

test('a member cannot add a third person', async () => {
  await pairedCouple();
  await assertFails(updateDoc(doc(db('alice'), 'couples', 'cpl_a'), { memberIds: ['alice', 'bob', 'mallory'] }));
  await assertFails(updateDoc(doc(db('alice'), 'couples', 'cpl_a'), { memberIds: ['alice', 'mallory'] }));
});

test('leaving: the remaining partner keeps the space', async () => {
  await pairedCouple();
  await assertSucceeds(
    updateDoc(doc(db('alice'), 'couples', 'cpl_a'), {
      memberIds: ['bob'],
      user1Id: 'bob',
      user1Name: 'Berk',
      user2Id: null,
      user2Name: null,
      'tokens.alice': deleteField(),
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(getDoc(doc(db('alice'), 'couples', 'cpl_a', 'memories', 'm1')));
  await assertSucceeds(getDoc(doc(db('bob'), 'couples', 'cpl_a')));
});

test('a member cannot kick the partner out', async () => {
  await pairedCouple();
  await assertFails(
    updateDoc(doc(db('alice'), 'couples', 'cpl_a'), {
      memberIds: ['alice'],
      user1Id: 'alice',
      user2Id: null,
      user2Name: null,
    }),
  );
});

test("a member can change only their own token, photo, counters, notification prefs and birthday", async () => {
  await pairedCouple();
  await assertSucceeds(
    updateDoc(doc(db('alice'), 'couples', 'cpl_a'), {
      'tokens.alice': 'new',
      'photos.alice': 'https://example.com/a.jpg',
      'pulseCount.alice': { day: '2030-01-01', n: 1 },
      'notifPrefs.alice': { off: ['pulse'], quiet: true, quietStart: 23, quietEnd: 8 },
      'birthdays.alice': '1998-06-10',
      'nudges.alice': { day: '2030-01-01', kind: 'daily', iso: '2030-01-01T10:00:00Z' },
    }),
  );
  await assertFails(updateDoc(doc(db('alice'), 'couples', 'cpl_a'), { 'nudges.bob': { day: '2030-01-01', kind: 'daily' } }));
  await assertFails(updateDoc(doc(db('alice'), 'couples', 'cpl_a'), { 'tokens.bob': 'stolen' }));
  await assertFails(updateDoc(doc(db('alice'), 'couples', 'cpl_a'), { 'notifPrefs.bob': { off: ['pulse'] } }));
  await assertFails(updateDoc(doc(db('alice'), 'couples', 'cpl_a'), { 'birthdays.bob': '2000-01-01' }));
  await assertFails(updateDoc(doc(db('alice'), 'couples', 'cpl_a'), { 'photos.bob': 'x' }));
  await assertFails(updateDoc(doc(db('alice'), 'couples', 'cpl_a'), { 'remindedDay.alice': '2030-01-01' }));
});

test('nobody can join while the invite is paused after a partner left', async () => {
  await pairedCouple();
  await assertSucceeds(
    updateDoc(doc(db('bob'), 'couples', 'cpl_a'), {
      memberIds: ['alice'],
      user2Id: null,
      user2Name: null,
      'tokens.bob': deleteField(),
      invitePaused: true,
    }),
  );
  await assertFails(updateDoc(doc(db('carol'), 'couples', 'cpl_a'), joinUpdate('carol')));
  // The remaining partner decides; then a new partner can join.
  await assertSucceeds(updateDoc(doc(db('alice'), 'couples', 'cpl_a'), { invitePaused: false }));
  await assertSucceeds(updateDoc(doc(db('carol'), 'couples', 'cpl_a'), joinUpdate('carol')));
});

test('a shared couple cannot be deleted; the last member can delete it', async () => {
  await pairedCouple();
  await assertFails(deleteDoc(doc(db('alice'), 'couples', 'cpl_a')));
  await createSpace('carol', 'cpl_c', 'CFT-CCCCCC');
  await assertSucceeds(deleteDoc(doc(db('carol'), 'couples', 'cpl_c')));
});

test('a user can find only their own couples and invites (account restore)', async () => {
  await pairedCouple();
  await createSpace('carol', 'cpl_c', 'CFT-CCCCCC');
  const mine = await assertSucceeds(
    getDocs(query(collection(db('bob'), 'couples'), where('memberIds', 'array-contains', 'bob'))),
  );
  if (mine.docs.map((d) => d.id).join() !== 'cpl_a') throw new Error('unexpected couples');
  await assertFails(
    getDocs(query(collection(db('mallory'), 'couples'), where('memberIds', 'array-contains', 'bob'))),
  );
  await assertSucceeds(getDocs(query(collection(db('alice'), 'invites'), where('ownerId', '==', 'alice'))));
  await assertFails(getDocs(query(collection(db('mallory'), 'invites'), where('ownerId', '==', 'alice'))));
});

test('users can read only their own subscription document', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users', 'alice'), { premiumUntil: new Date(2100, 0, 1) });
  });
  await assertSucceeds(getDoc(doc(db('alice'), 'users', 'alice')));
  await assertFails(getDoc(doc(db('bob'), 'users', 'alice')));
});

// --- Storage ---

test('only couple members can upload and view photos', async () => {
  await pairedCouple();
  const photo = (uid) => ref(env.authenticatedContext(uid).storage(), 'couples/cpl_a/memories/p.jpg');
  await assertSucceeds(uploadString(photo('alice'), 'data', 'raw', { contentType: 'image/jpeg' }));
  await assertSucceeds(getBytes(photo('bob')));
  await assertFails(getBytes(photo('mallory')));
  await assertFails(uploadString(photo('mallory'), 'data', 'raw', { contentType: 'image/jpeg' }));
  await assertFails(
    uploadString(ref(env.authenticatedContext('alice').storage(), 'couples/cpl_a/memories/x.exe'), 'data', 'raw', {
      contentType: 'application/octet-stream',
    }),
  );
  await assertFails(
    uploadString(ref(env.authenticatedContext('alice').storage(), 'memories/alice/old.jpg'), 'data', 'raw', {
      contentType: 'image/jpeg',
    }),
  );
});

// --- Zaman kapsülü ---

const future = () => Date.now() + 7 * 24 * 60 * 60 * 1000;

test('a locked capsule keeps its text out of the shared note', async () => {
  await pairedCouple();
  const note = { id: 'n1', title: 'Gelecek', authorId: 'alice', unlockAtMs: future() };
  await assertFails(setDoc(doc(db('alice'), 'couples', 'cpl_a', 'notes', 'n1'), { ...note, content: 'Gizli' }));
  await assertSucceeds(
    setDoc(doc(db('alice'), 'couples', 'cpl_a', 'notes', 'n1'), { ...note, content: '', sealed: true }),
  );
  // Ortak not açıkken metin serbest.
  await assertSucceeds(
    setDoc(doc(db('alice'), 'couples', 'cpl_a', 'notes', 'n2'), { id: 'n2', content: 'Merhaba', unlockAtMs: null }),
  );
});

test('only the author can read a sealed capsule text', async () => {
  await pairedCouple();
  const sealedRef = (uid) => doc(db(uid), 'couples', 'cpl_a', 'sealed', 'n1');
  await assertFails(setDoc(sealedRef('bob'), { content: 'x', authorId: 'alice', unlockAtMs: future() }));
  await assertSucceeds(setDoc(sealedRef('alice'), { content: 'Gizli', authorId: 'alice', unlockAtMs: future() }));
  await assertSucceeds(getDoc(sealedRef('alice')));
  await assertFails(getDoc(sealedRef('bob')));
  await assertFails(getDocs(collection(db('bob'), 'couples', 'cpl_a', 'sealed')));
  await assertFails(getDoc(sealedRef('mallory')));
  // Partner mührü kendine geçiremez.
  await assertFails(updateDoc(sealedRef('bob'), { authorId: 'bob' }));
  await assertFails(setDoc(sealedRef('bob'), { content: 'x', authorId: 'bob', unlockAtMs: 0 }));
});

// --- Anı başına foto sınırı ---

const photos = (n) => Array.from({ length: n }, (_, i) => `https://example.com/${i}.jpg`);

test('free couples can add up to 3 photos per memory', async () => {
  await pairedCouple();
  const ref = (uid, id) => doc(db(uid), 'couples', 'cpl_a', 'memories', id);
  await assertSucceeds(setDoc(ref('alice', 'm1'), { id: 'm1', imageUrls: photos(3) }));
  await assertFails(setDoc(ref('alice', 'm2'), { id: 'm2', imageUrls: photos(4) }));
  await assertFails(updateDoc(ref('bob', 'm1'), { imageUrls: photos(4) }));
});

test('premium couples can add up to 20 photos per memory', async () => {
  await pairedCouple();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), 'couples', 'cpl_a'), { premiumUntil: new Date(Date.now() + 86400000) });
  });
  const ref = (id) => doc(db('bob'), 'couples', 'cpl_a', 'memories', id);
  await assertSucceeds(setDoc(ref('m1'), { id: 'm1', imageUrls: photos(20) }));
  await assertFails(setDoc(ref('m2'), { id: 'm2', imageUrls: photos(21) }));
});

test("a user's own fresh subscription counts before the couple is updated", async () => {
  await pairedCouple();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users', 'alice'), { premiumUntil: new Date(Date.now() + 86400000) });
  });
  await assertSucceeds(
    setDoc(doc(db('alice'), 'couples', 'cpl_a', 'memories', 'm1'), { id: 'm1', imageUrls: photos(10) }),
  );
});

test('old memories over the limit can still be edited without adding photos', async () => {
  await pairedCouple();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'couples', 'cpl_a', 'memories', 'old'), { id: 'old', imageUrls: photos(8) });
  });
  const ref = doc(db('alice'), 'couples', 'cpl_a', 'memories', 'old');
  await assertSucceeds(updateDoc(ref, { title: 'Yeni başlık' }));
  await assertSucceeds(updateDoc(ref, { imageUrls: photos(7) }));
  await assertFails(updateDoc(ref, { imageUrls: photos(9) }));
});
