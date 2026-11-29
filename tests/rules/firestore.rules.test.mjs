// Tests for firestore.rules. They run against the Firestore emulator (see .github/workflows/ci.yml):
//
//   npx firebase-tools emulators:exec --only firestore --project demo-amerikano "npm --prefix tests/rules test"
//
// The people in these tests: `host` hosts the rooms, `alice` is a player in them, `bob` and `carol` are strangers.

import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  addDoc, collection, deleteDoc, doc, getDoc, getDocs, query, setDoc, updateDoc, where,
} from 'firebase/firestore';

const rules = readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8');
let env;

const lobby = (over = {}) => ({
  hostUid: 'host', status: 'lobby', isPublic: false, maxPlayers: 4,
  seats: '[]', config: '{}', memberUids: ['host'], humanCount: 1, ...over,
});

const as = (uid) => env.authenticatedContext(uid).firestore();
const signedOut = () => env.unauthenticatedContext().firestore();

before(async () => {
  env = await initializeTestEnvironment({ projectId: 'demo-amerikano', firestore: { rules } });
});

after(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'rooms/PUBLC'), lobby({ isPublic: true }));
    await setDoc(doc(db, 'rooms/PRIVT'), lobby());
    await setDoc(doc(db, 'rooms/GOING'), lobby({ status: 'playing', memberUids: ['host', 'alice'], humanCount: 2 }));
    await setDoc(doc(db, 'rooms/PRIVT/views/alice'), { state: '{}' });
    await setDoc(doc(db, 'rooms/PRIVT/actions/a1'), { uid: 'alice', action: '{}' });
  });
});

describe('rooms: creating and opening', () => {
  it('a signed-in person can host a new lobby', async () => {
    await assertSucceeds(setDoc(doc(as('carol'), 'rooms/NEWRM'), lobby({ hostUid: 'carol', memberUids: ['carol'] })));
  });

  it('nobody can create a room in somebody else\'s name', async () => {
    await assertFails(setDoc(doc(as('carol'), 'rooms/NEWRM'), lobby({ hostUid: 'host' })));
  });

  it('a new room must start in the lobby', async () => {
    await assertFails(setDoc(doc(as('carol'), 'rooms/NEWRM'), lobby({ hostUid: 'carol', status: 'playing' })));
  });

  it('signed-out visitors can neither read nor create rooms', async () => {
    await assertFails(getDoc(doc(signedOut(), 'rooms/PRIVT')));
    await assertFails(setDoc(doc(signedOut(), 'rooms/NEWRM'), lobby()));
  });

  it('any signed-in person can open a room by its code (that is how joining works)', async () => {
    await assertSucceeds(getDoc(doc(as('bob'), 'rooms/PRIVT')));
  });

  it('a code that does not exist reads as "missing", not as an error', async () => {
    const snap = await assertSucceeds(getDoc(doc(as('bob'), 'rooms/NOPE0')));
    assert.equal(snap.exists(), false);
  });
});

describe('rooms: joining, leaving and take-over attempts', () => {
  it('a joiner can change the seat list of a lobby', async () => {
    await assertSucceeds(updateDoc(doc(as('bob'), 'rooms/PRIVT'),
      { seats: '[1]', memberUids: ['host', 'bob'], humanCount: 2 }));
  });

  it('a joiner cannot take the room over', async () => {
    await assertFails(updateDoc(doc(as('bob'), 'rooms/PRIVT'), { hostUid: 'bob' }));
  });

  it('a joiner cannot slip a take-over in next to a legitimate seat change', async () => {
    await assertFails(updateDoc(doc(as('bob'), 'rooms/PRIVT'),
      { seats: '[1]', memberUids: ['host', 'bob'], humanCount: 2, hostUid: 'bob' }));
  });

  it('a joiner cannot start the game, open the room to everyone or change the rules', async () => {
    await assertFails(updateDoc(doc(as('bob'), 'rooms/PRIVT'), { status: 'playing' }));
    await assertFails(updateDoc(doc(as('bob'), 'rooms/PRIVT'), { isPublic: true }));
    await assertFails(updateDoc(doc(as('bob'), 'rooms/PRIVT'), { config: '{"cheat":true}' }));
    await assertFails(updateDoc(doc(as('bob'), 'rooms/PRIVT'), { maxPlayers: 2 }));
  });

  it('once the game has started only the host can change the room', async () => {
    await assertFails(updateDoc(doc(as('bob'), 'rooms/GOING'), { seats: '[]', memberUids: [], humanCount: 0 }));
    await assertFails(updateDoc(doc(as('alice'), 'rooms/GOING'), { status: 'finished' }));
    await assertSucceeds(updateDoc(doc(as('host'), 'rooms/GOING'), { status: 'finished' }));
  });

  it('the host can change anything in the lobby', async () => {
    await assertSucceeds(updateDoc(doc(as('host'), 'rooms/PRIVT'),
      { status: 'playing', isPublic: true, maxPlayers: 5, config: '{"a":1}' }));
  });

  it('only the host can delete a room', async () => {
    await assertFails(deleteDoc(doc(as('bob'), 'rooms/PRIVT')));
    await assertSucceeds(deleteDoc(doc(as('host'), 'rooms/PRIVT')));
  });
});

describe('rooms: listing', () => {
  it('open lobbies can be listed ("Rastgele oda bul")', async () => {
    const q = query(collection(as('bob'), 'rooms'), where('status', '==', 'lobby'), where('isPublic', '==', true));
    const snap = await assertSucceeds(getDocs(q));
    assert.deepEqual(snap.docs.map((d) => d.id), ['PUBLC']);
  });

  it('rooms cannot be listed without a filter, so private rooms stay private', async () => {
    await assertFails(getDocs(collection(as('bob'), 'rooms')));
  });

  it('a person can list the rooms they host, nobody else can', async () => {
    await assertSucceeds(getDocs(query(collection(as('host'), 'rooms'), where('hostUid', '==', 'host'))));
    await assertFails(getDocs(query(collection(as('bob'), 'rooms'), where('hostUid', '==', 'host'))));
  });

  it('a person can list the rooms they sit in, nobody else can', async () => {
    await assertSucceeds(getDocs(query(collection(as('alice'), 'rooms'), where('memberUids', 'array-contains', 'alice'))));
    await assertFails(getDocs(query(collection(as('bob'), 'rooms'), where('memberUids', 'array-contains', 'alice'))));
  });
});

describe('views (each player\'s private copy of the game)', () => {
  it('a player reads only their own view', async () => {
    await assertSucceeds(getDoc(doc(as('alice'), 'rooms/PRIVT/views/alice')));
    await assertFails(getDoc(doc(as('bob'), 'rooms/PRIVT/views/alice')));
  });

  it('only the host writes views', async () => {
    await assertSucceeds(setDoc(doc(as('host'), 'rooms/PRIVT/views/alice'), { state: '{"hand":[]}' }));
    await assertFails(setDoc(doc(as('alice'), 'rooms/PRIVT/views/alice'), { state: '{"hand":["cheat"]}' }));
    await assertFails(setDoc(doc(as('bob'), 'rooms/PRIVT/views/bob'), { state: '{}' }));
  });
});

describe('actions (moves sent to the host)', () => {
  it('a player can send a move as themselves, but not as somebody else', async () => {
    await assertSucceeds(addDoc(collection(as('alice'), 'rooms/PRIVT/actions'), { uid: 'alice', action: '{}' }));
    await assertFails(addDoc(collection(as('bob'), 'rooms/PRIVT/actions'), { uid: 'alice', action: '{}' }));
  });

  it('only the host reads and clears moves', async () => {
    await assertSucceeds(getDocs(collection(as('host'), 'rooms/PRIVT/actions')));
    await assertFails(getDocs(collection(as('alice'), 'rooms/PRIVT/actions')));
    await assertFails(deleteDoc(doc(as('alice'), 'rooms/PRIVT/actions/a1')));
    await assertSucceeds(deleteDoc(doc(as('host'), 'rooms/PRIVT/actions/a1')));
  });
});

describe('reports ("Bu oyuncuyu bildir")', () => {
  const report = (reporterUid) => ({
    reporterUid, reportedUid: 'alice', reportedName: 'Alice', roomCode: 'PRIVT',
  });

  it('a signed-in person can report another player', async () => {
    await assertSucceeds(addDoc(collection(as('bob'), 'reports'), report('bob')));
  });

  it('a report cannot be filed in somebody else\'s name', async () => {
    await assertFails(addDoc(collection(as('bob'), 'reports'), report('carol')));
  });

  it('signed-out visitors cannot report', async () => {
    await assertFails(addDoc(collection(signedOut(), 'reports'), report('bob')));
  });

  it('reports cannot be read back from the app', async () => {
    let id;
    await env.withSecurityRulesDisabled(async (ctx) => {
      id = (await addDoc(collection(ctx.firestore(), 'reports'), report('bob'))).id;
    });
    await assertFails(getDoc(doc(as('bob'), `reports/${id}`)));
    await assertFails(getDocs(collection(as('bob'), 'reports')));
  });
});
