import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
  RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  doc, getDoc, setDoc, updateDoc, deleteDoc, getDocs, collection,
  serverTimestamp, Timestamp, Bytes,
} from 'firebase/firestore';
import { readFileSync } from 'fs';
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';

let env: RulesTestEnvironment;
const OWNER = 'owner1';
const OTHER = 'other1';

const owner = () => env.authenticatedContext(OWNER, { firebase: { sign_in_provider: 'password' } }).firestore();
const other = () => env.authenticatedContext(OTHER, { firebase: { sign_in_provider: 'password' } }).firestore();
const anon = () => env.authenticatedContext(OWNER, { firebase: { sign_in_provider: 'anonymous' } }).firestore();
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
  it('owner can delete own item; anonymous cannot', async () => {
    await seed('bucket_list_items/i1', item({ timestamp: Timestamp.now() }));
    await assertFails(deleteDoc(doc(anon(), 'bucket_list_items/i1')));
    await assertSucceeds(deleteDoc(doc(owner(), 'bucket_list_items/i1')));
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
