import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
  RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  doc, getDoc, setDoc, updateDoc, deleteDoc, getDocs, collection,
  serverTimestamp, Timestamp, Bytes, writeBatch,
} from 'firebase/firestore';
import { readFileSync } from 'fs';
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';

let env: RulesTestEnvironment;
const OWNER = 'owner1';
const OTHER = 'other1';

const owner = () => env.authenticatedContext(OWNER, { firebase: { sign_in_provider: 'password' } }).firestore();
const other = () => env.authenticatedContext(OTHER, { firebase: { sign_in_provider: 'password' } }).firestore();
const anon = () => env.authenticatedContext(OWNER, { firebase: { sign_in_provider: 'anonymous' } }).firestore();
const anonOther = () => env.authenticatedContext(OTHER, { firebase: { sign_in_provider: 'anonymous' } }).firestore();
const unauth = () => env.unauthenticatedContext().firestore();

const item = (over: Record<string, unknown> = {}) => ({
  userId: OWNER, item: 'Visit Japan', price: 100, details: 'd', complete: false,
  shareable: false, image: null, isDeleted: false, tags: ['a'],
  lastModified: Timestamp.now(), timestamp: serverTimestamp(), ...over,
});

const seed = (path: string, data: Record<string, unknown>) =>
  env.withSecurityRulesDisabled(async (c) => { await setDoc(doc(c.firestore(), path), data); });

const bytes = (n: number) => Bytes.fromUint8Array(new Uint8Array(n));
const imgDoc = (over: Record<string, unknown> = {}) => ({
  userId: OWNER, data: bytes(10), updatedAt: serverTimestamp(), ...over,
});

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-dreambucket',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8'), host: '127.0.0.1', port: 8080 },
  });
});
afterAll(() => env.cleanup());
beforeEach(() => env.clearFirestore());

describe('bucket_list_items', () => {
  it('owner can create and read own item', async () => {
    await assertSucceeds(setDoc(doc(owner(), 'bucket_list_items/i1'), item()));
    await assertSucceeds(getDoc(doc(owner(), 'bucket_list_items/i1')));
  });
  it('anonymous user cannot create item', async () => {
    await assertFails(setDoc(doc(anon(), 'bucket_list_items/i1'), item()));
  });
  it('non-owner cannot read private item', async () => {
    await seed('bucket_list_items/i1', item({ timestamp: Timestamp.now() }));
    await assertFails(getDoc(doc(other(), 'bucket_list_items/i1')));
  });
  it('non-owner cannot read deleted shareable item', async () => {
    await seed('bucket_list_items/i1', item({ shareable: true, isDeleted: true, timestamp: Timestamp.now() }));
    await assertFails(getDoc(doc(other(), 'bucket_list_items/i1')));
  });
  it('signed-in non-owner can read shareable item', async () => {
    await seed('bucket_list_items/i1', item({ shareable: true, timestamp: Timestamp.now() }));
    await assertSucceeds(getDoc(doc(other(), 'bucket_list_items/i1')));
  });
  it('shared legacy item without isDeleted is readable by id', async () => {
    const { isDeleted, ...legacy } = item({ shareable: true, timestamp: Timestamp.now() });
    await seed('bucket_list_items/i1', legacy);
    await seed('item_images/i1', { userId: OWNER, data: bytes(1) });
    await assertSucceeds(getDoc(doc(other(), 'bucket_list_items/i1')));
    await assertSucceeds(getDoc(doc(other(), 'item_images/i1')));
  });
  it('non-owner can get shared item by id', async () => {
    await seed('bucket_list_items/i1', item({ shareable: true, timestamp: Timestamp.now() }));
    await assertSucceeds(getDoc(doc(other(), 'bucket_list_items/i1')));
  });
  it('non-owner cannot list shareable items', async () => {
    await seed('bucket_list_items/i1', item({ shareable: true, timestamp: Timestamp.now() }));
    await assertFails(getDocs(collection(other(), 'bucket_list_items')));
  });
  it('owner cannot change userId on update', async () => {
    await seed('bucket_list_items/i1', item({ timestamp: Timestamp.now() }));
    await assertFails(updateDoc(doc(owner(), 'bucket_list_items/i1'), { userId: OTHER }));
  });
  it('rejects unknown field', async () => {
    await assertFails(setDoc(doc(owner(), 'bucket_list_items/i1'), item({ extra: 1 })));
  });
  it('rejects missing required fields', async () => {
    const { complete, ...rest } = item();
    await assertFails(setDoc(doc(owner(), 'bucket_list_items/i1'), rest));
  });
  it('rejects item longer than 200 chars', async () => {
    await assertFails(setDoc(doc(owner(), 'bucket_list_items/i1'), item({ item: 'x'.repeat(201) })));
  });
  it('tombstone write (isDeleted true, image null, shareable false) is allowed', async () => {
    await seed('bucket_list_items/i1', item({ shareable: true, image: 'firestore-image:i1/v', timestamp: Timestamp.now() }));
    await assertSucceeds(setDoc(doc(owner(), 'bucket_list_items/i1'),
      item({ isDeleted: true, shareable: false, image: null }), { merge: true }));
  });
  it('old-client write with server-time lastModified is allowed', async () => {
    await assertSucceeds(setDoc(doc(owner(), 'bucket_list_items/i1'),
      item({ lastModified: serverTimestamp() })));
  });
  // A1: 1.0.1+13 hard-deletes every private item another phone backed up.
  it('owner hard-delete of a live private item is denied', async () => {
    await seed('bucket_list_items/i1', item({ timestamp: Timestamp.now() }));
    await assertFails(deleteDoc(doc(owner(), 'bucket_list_items/i1')));
    await assertFails(deleteDoc(doc(anon(), 'bucket_list_items/i1')));
  });
  it('delete after removing marker is allowed', async () => {
    await seed('bucket_list_items/i1', item({ timestamp: Timestamp.now() }));
    await assertSucceeds(updateDoc(doc(owner(), 'bucket_list_items/i1'), { removing: true }));
    await assertSucceeds(deleteDoc(doc(owner(), 'bucket_list_items/i1')));
  });
  it('removing marker and delete in one batch is denied', async () => {
    // Rules see the pre-batch document for the delete: two writes are needed.
    await seed('bucket_list_items/i1', item({ timestamp: Timestamp.now() }));
    const db = owner();
    const b = writeBatch(db);
    b.update(doc(db, 'bucket_list_items/i1'), { removing: true });
    b.delete(doc(db, 'bucket_list_items/i1'));
    await assertFails(b.commit());
  });
  it('removing marker must be a bool', async () => {
    await seed('bucket_list_items/i1', item({ timestamp: Timestamp.now() }));
    await assertFails(updateDoc(doc(owner(), 'bucket_list_items/i1'), { removing: 'yes' }));
  });
  it('delete of shared or tombstoned item is allowed', async () => {
    await seed('bucket_list_items/s', item({ shareable: true, timestamp: Timestamp.now() }));
    await seed('bucket_list_items/t', item({ isDeleted: true, timestamp: Timestamp.now() }));
    await assertSucceeds(deleteDoc(doc(owner(), 'bucket_list_items/s')));
    await assertSucceeds(deleteDoc(doc(owner(), 'bucket_list_items/t')));
  });
  it('non-owner cannot delete a shared item', async () => {
    await seed('bucket_list_items/s', item({ shareable: true, timestamp: Timestamp.now() }));
    await assertFails(deleteDoc(doc(other(), 'bucket_list_items/s')));
  });
  it('deleting a missing item doc succeeds', async () => {
    await assertSucceeds(deleteDoc(doc(owner(), 'bucket_list_items/nope')));
  });
  // A2: old clients write isDeleted: false on every set().
  it('cannot un-tombstone an item', async () => {
    await seed('bucket_list_items/i1', item({ isDeleted: true, timestamp: Timestamp.now() }));
    await assertFails(setDoc(doc(owner(), 'bucket_list_items/i1'),
      item({ shareable: true, lastModified: serverTimestamp() })));
    await assertSucceeds(updateDoc(doc(owner(), 'bucket_list_items/i1'), { removing: true }));
  });
  // A3: items shared by anonymous 1.0.1+13 users must be removable after upgrade.
  it('anonymous owner can delete own shared item/share doc', async () => {
    await seed('bucket_list_items/s', item({ shareable: true, timestamp: Timestamp.now() }));
    await seed('item_images/s', { userId: OWNER, data: bytes(1) });
    await seed(`shares/${OWNER}`, { itemIds: ['s'] });
    const db = anon();
    const b = writeBatch(db);
    b.delete(doc(db, 'bucket_list_items/s'));
    b.delete(doc(db, 'item_images/s'));
    await assertSucceeds(b.commit());
    await assertSucceeds(deleteDoc(doc(db, `shares/${OWNER}`)));
  });
  it('anonymous non-owner cannot', async () => {
    await seed('bucket_list_items/s', item({ shareable: true, timestamp: Timestamp.now() }));
    await seed('item_images/s', { userId: OWNER, data: bytes(1) });
    await seed(`shares/${OWNER}`, { itemIds: ['s'] });
    await assertFails(deleteDoc(doc(anonOther(), 'bucket_list_items/s')));
    await assertFails(deleteDoc(doc(anonOther(), 'item_images/s')));
    await assertFails(deleteDoc(doc(anonOther(), `shares/${OWNER}`)));
  });
  it('anonymous owner still cannot update an item', async () => {
    await seed('bucket_list_items/s', item({ shareable: true, timestamp: Timestamp.now() }));
    await assertFails(updateDoc(doc(anon(), 'bucket_list_items/s'), { removing: true }));
  });
  // A6: legacy over-limit shared items must stay unsharable/tombstonable.
  it('unchanged over-limit legacy fields pass on update', async () => {
    await seed('bucket_list_items/i1', item({
      shareable: true, item: 'x'.repeat(300), details: 'd'.repeat(2500),
      tags: Array.from({ length: 25 }, (_, i) => `t${i}`), image: 'i'.repeat(600),
      timestamp: Timestamp.now(),
    }));
    await assertSucceeds(updateDoc(doc(owner(), 'bucket_list_items/i1'), { shareable: false }));
    await assertSucceeds(updateDoc(doc(owner(), 'bucket_list_items/i1'), { isDeleted: true, image: null }));
  });
  it('changed over-limit values are still rejected on update', async () => {
    await seed('bucket_list_items/i1', item({ item: 'x'.repeat(300), timestamp: Timestamp.now() }));
    await assertFails(updateDoc(doc(owner(), 'bucket_list_items/i1'), { item: 'y'.repeat(300) }));
    await assertFails(updateDoc(doc(owner(), 'bucket_list_items/i1'), { details: 'd'.repeat(2001) }));
  });
});

describe('item_images', () => {
  it('image doc over 700 KB rejected', async () => {
    await assertFails(setDoc(doc(owner(), 'item_images/i1'), imgDoc({ data: bytes(716801) })));
    await assertSucceeds(setDoc(doc(owner(), 'item_images/i1'), imgDoc({ data: bytes(716800) })));
  });
  it('owner can delete own image doc', async () => {
    await seed('item_images/i1', { userId: OWNER, data: bytes(1) });
    await assertSucceeds(deleteDoc(doc(owner(), 'item_images/i1')));
  });
  // 1.0.1+13 deletes the photo before its (now denied) item delete.
  it('photo of a live private item cannot be deleted on its own', async () => {
    await seed('bucket_list_items/i1', item({ image: 'firestore-image:i1/v', timestamp: Timestamp.now() }));
    await seed('item_images/i1', { userId: OWNER, data: bytes(1) });
    await assertFails(deleteDoc(doc(owner(), 'item_images/i1')));
  });
  it('photo goes with its item, a removed photo or a tombstone', async () => {
    const live = item({ image: 'firestore-image:i1/v', timestamp: Timestamp.now() });
    const del = async (write: (b: ReturnType<typeof writeBatch>, db: ReturnType<typeof owner>) => void) => {
      await seed('bucket_list_items/i1', live);
      await seed('item_images/i1', { userId: OWNER, data: bytes(1) });
      const db = owner();
      const b = writeBatch(db);
      write(b, db);
      b.delete(doc(db, 'item_images/i1'));
      await assertSucceeds(b.commit());
    };
    await del((b, db) => b.set(doc(db, 'bucket_list_items/i1'), { image: null }, { merge: true }));
    await del((b, db) => b.set(doc(db, 'bucket_list_items/i1'), { isDeleted: true, image: null }, { merge: true }));
    await seed('bucket_list_items/i1', live);
    await updateDoc(doc(owner(), 'bucket_list_items/i1'), { removing: true });
    await seed('item_images/i1', { userId: OWNER, data: bytes(1) });
    const db = owner();
    const b = writeBatch(db);
    b.delete(doc(db, 'bucket_list_items/i1'));
    b.delete(doc(db, 'item_images/i1'));
    await assertSucceeds(b.commit());
  });
  it('photo of a shared item can be deleted', async () => {
    await seed('bucket_list_items/i1', item({ shareable: true, image: 'firestore-image:i1/v', timestamp: Timestamp.now() }));
    await seed('item_images/i1', { userId: OWNER, data: bytes(1) });
    await assertSucceeds(deleteDoc(doc(owner(), 'item_images/i1')));
  });
  // Account deletion: each photo delete costs one getAfter/existsAfter lookup
  // when its item is not in the same batch; Firestore allows 20 per request.
  it('account deletion deletes orphan photos in batches of 20, not more', async () => {
    for (let i = 0; i < 25; i++) await seed(`item_images/o${i}`, { userId: OWNER, data: bytes(1) });
    const db = owner();
    const big = writeBatch(db);
    for (let i = 0; i < 25; i++) big.delete(doc(db, `item_images/o${i}`));
    await assertFails(big.commit());
    for (const start of [0, 20]) {
      const b = writeBatch(db);
      for (let i = start; i < Math.min(start + 20, 25); i++) b.delete(doc(db, `item_images/o${i}`));
      await assertSucceeds(b.commit());
    }
  });
  it('deleting a missing image doc succeeds', async () => {
    await assertSucceeds(deleteDoc(doc(owner(), 'item_images/nope')));
  });
  it('unauthenticated user cannot read shareable image', async () => {
    await seed('bucket_list_items/i1', item({ shareable: true, timestamp: Timestamp.now() }));
    await seed('item_images/i1', { userId: OWNER, data: bytes(1) });
    await assertFails(getDoc(doc(unauth(), 'item_images/i1')));
  });
  it('non-owner can read image of shareable item only', async () => {
    await seed('item_images/i1', { userId: OWNER, data: bytes(1) });
    await seed('bucket_list_items/i1', item({ shareable: false, timestamp: Timestamp.now() }));
    await assertFails(getDoc(doc(other(), 'item_images/i1')));
    await assertSucceeds(getDoc(doc(owner(), 'item_images/i1')));
  });
  it('image readable only while its item is shared', async () => {
    await seed('item_images/i1', { userId: OWNER, data: bytes(1) });
    await seed('bucket_list_items/i1', item({ shareable: true, timestamp: Timestamp.now() }));
    await assertSucceeds(getDoc(doc(other(), 'item_images/i1')));
    await seed('bucket_list_items/i1', item({ shareable: true, isDeleted: true, timestamp: Timestamp.now() }));
    await assertFails(getDoc(doc(other(), 'item_images/i1')));
    await seed('bucket_list_items/i1', item({ shareable: false, timestamp: Timestamp.now() }));
    await assertFails(getDoc(doc(other(), 'item_images/i1')));
  });
  it("non-owner cannot create image doc for another user's item", async () => {
    await seed('bucket_list_items/i1', item({ shareable: true, timestamp: Timestamp.now() }));
    await assertFails(setDoc(doc(other(), 'item_images/i1'), imgDoc({ userId: OTHER })));
  });
  it('owner can create image doc before the item exists', async () => {
    await assertSucceeds(setDoc(doc(owner(), 'item_images/new'), imgDoc()));
  });
  it('owner can create image doc for own existing item', async () => {
    await seed('bucket_list_items/i1', item({ timestamp: Timestamp.now() }));
    await assertSucceeds(setDoc(doc(owner(), 'item_images/i1'), imgDoc()));
  });
  it('non-owner cannot list images', async () => {
    await assertFails(getDocs(collection(other(), 'item_images')));
  });
  it('anonymous user cannot write image', async () => {
    await assertFails(setDoc(doc(anon(), 'item_images/i1'), imgDoc()));
  });
});

describe('shares', () => {
  const share = (over: Record<string, unknown> = {}) => ({ itemIds: ['a'], lastModified: serverTimestamp(), ...over });
  it('signed-in user can get shares doc but not list shares', async () => {
    await seed(`shares/${OWNER}`, { itemIds: ['a'] });
    await assertSucceeds(getDoc(doc(other(), `shares/${OWNER}`)));
    await assertFails(getDocs(collection(other(), 'shares')));
  });
  it('owner can write own shares doc', async () => {
    await assertSucceeds(setDoc(doc(owner(), `shares/${OWNER}`), share()));
  });
  it('anonymous user cannot write shares doc', async () => {
    await assertFails(setDoc(doc(anon(), `shares/${OWNER}`), share()));
  });
  it('non-owner cannot write shares doc', async () => {
    await assertFails(setDoc(doc(other(), `shares/${OWNER}`), share()));
  });
});

describe('Phase G optional fields', () => {
  const path = 'bucket_list_items/i1';
  it('accepts a completedAt timestamp and every kind of unit', async () => {
    for (const unit of ['RON', 'items', 'days']) {
      await assertSucceeds(setDoc(doc(owner(), path), item({ completedAt: Timestamp.now(), unit })));
    }
  });
  it('accepts null values', async () => {
    await assertSucceeds(setDoc(doc(owner(), path), item({ completedAt: null, unit: null })));
  });
  it('still accepts legacy items without either field', async () => {
    await assertSucceeds(setDoc(doc(owner(), path), item()));
  });
  it('rejects a completedAt that is not a timestamp', async () => {
    await assertFails(setDoc(doc(owner(), path), item({ completedAt: '2026-05-01' })));
  });
  it('rejects a unit that is neither a currency code nor items/days', async () => {
    for (const unit of ['', 'ron', 'EURO', 'E1R', 'Items', 'hours', 42]) {
      await assertFails(setDoc(doc(owner(), path), item({ unit })));
    }
  });
});
