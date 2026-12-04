// Emulator tests for firestore.rules. Run with `npm test` (needs Java 11+).
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc, deleteDoc, collection, query, where, getDocs } from 'firebase/firestore';

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-mashtal',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});

after(() => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'users/admin'), { phone: '+966500000001', name: 'Admin', city: 'riyadh', role: 'admin' });
    await setDoc(doc(db, 'users/n1owner'), { phone: '+966500000002', name: 'Rawdah', city: 'riyadh', role: 'nursery', partnerId: 'n1' });
    await setDoc(doc(db, 'users/n5owner'), { phone: '+966500000003', name: 'Fajr', city: 'riyadh', role: 'nursery', partnerId: 'n5' });
    await setDoc(doc(db, 'users/pr1owner'), { phone: '+966500000004', name: 'Abdullah', city: 'riyadh', role: 'professional', partnerId: 'pr1' });
    await setDoc(doc(db, 'professionals/pr1'), { nameEn: 'Abdullah', status: 'verified', services: ['planting'], cities: ['riyadh'] });
    await setDoc(doc(db, 'users/cust'), { phone: '+966500000005', name: 'Sara', city: 'riyadh', role: 'customer' });
    await setDoc(doc(db, 'plants/p01'), { nameAr: 'الغاف', nameEn: 'Ghaf tree' });
    await setDoc(doc(db, 'plants/p05'), { nameAr: 'الأثل', nameEn: 'Athel tamarisk' });
    await setDoc(doc(db, 'nurseries/n1'), { nameEn: 'Al Rawdah Nursery', status: 'verified' });
    await setDoc(doc(db, 'nurseries/n5'), { nameEn: 'Al Fajr Nursery', status: 'pending' });
    await setDoc(doc(db, 'listings/l1'), { nurseryId: 'n1', plantId: 'p01', price: 180, quantity: 12, hidden: false, public: true });
    await setDoc(doc(db, 'listings/l2'), { nurseryId: 'n5', plantId: 'p01', price: 170, quantity: 10, hidden: false, public: false });
  });
});

const guest = () => env.unauthenticatedContext().firestore();
// The app signs in to an Email/Password account named after the phone (TF-03).
const as = (uid, phone) =>
  env.authenticatedContext(uid, phone ? { email: `${phone.slice(1)}@phone.mashtal.app` } : {}).firestore();

describe('US-02 sign-up', () => {
  test('a new user can create their own customer profile', async () => {
    await assertSucceeds(setDoc(doc(as('new', '+966551112222'), 'users/new'), { phone: '+966551112222', name: 'Noura', city: 'riyadh', role: 'customer' }));
  });

  test('a user cannot make themselves admin or a nursery', async () => {
    await assertFails(setDoc(doc(as('new', '+966551112222'), 'users/new'), { phone: '+966551112222', name: 'X', city: 'riyadh', role: 'admin' }));
    await assertFails(updateDoc(doc(as('cust'), 'users/cust'), { role: 'admin' }));
  });

  test('a user cannot create a profile for another uid or phone', async () => {
    await assertFails(setDoc(doc(as('new', '+966551112222'), 'users/other'), { phone: '+966551112222', name: 'X', city: 'riyadh', role: 'customer' }));
    await assertFails(setDoc(doc(as('new', '+966551112222'), 'users/new'), { phone: '+966559999999', name: 'X', city: 'riyadh', role: 'customer' }));
  });

  test('users can read and edit only their own profile name and city', async () => {
    await assertSucceeds(updateDoc(doc(as('cust'), 'users/cust'), { name: 'Sara A', city: 'jeddah' }));
    await assertFails(getDoc(doc(as('cust'), 'users/n1owner')));
  });
});

describe('TF-03 partner accounts', () => {
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'partnerAccounts/+966551113333'), { role: 'nursery', partnerId: 'n5' });
    });
  });

  test('a number the admin made a partner signs up with that role', async () => {
    const db = as('np', '+966551113333');
    await assertSucceeds(getDoc(doc(db, 'partnerAccounts/+966551113333')));
    await assertFails(setDoc(doc(db, 'users/np'), { phone: '+966551113333', name: 'N', city: 'riyadh', role: 'customer' }));
    await assertFails(setDoc(doc(db, 'users/np'), { phone: '+966551113333', name: 'N', city: 'riyadh', role: 'nursery', partnerId: 'n1' }));
    await assertSucceeds(setDoc(doc(db, 'users/np'), { phone: '+966551113333', name: 'N', city: 'riyadh', role: 'nursery', partnerId: 'n5' }));
  });

  test('an existing customer takes the role the admin gave later', async () => {
    const db = as('np', '+966551113333');
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'users/np'), { phone: '+966551113333', name: 'N', city: 'riyadh', role: 'customer' });
    });
    await assertFails(updateDoc(doc(db, 'users/np'), { role: 'admin' }));
    await assertSucceeds(updateDoc(doc(db, 'users/np'), { role: 'nursery', partnerId: 'n5' }));
  });

  test('only the admin writes partner accounts; others cannot read them', async () => {
    await assertFails(setDoc(doc(as('cust', '+966500000005'), 'partnerAccounts/+966500000005'), { role: 'admin' }));
    await assertFails(getDoc(doc(as('cust', '+966500000005'), 'partnerAccounts/+966551113333')));
    await assertSucceeds(setDoc(doc(as('admin', '+966500000001'), 'partnerAccounts/+966551114444'), { role: 'professional', partnerId: 'pr1' }));
    await assertSucceeds(deleteDoc(doc(as('admin', '+966500000001'), 'partnerAccounts/+966551114444')));
  });

  test('the admin uploads demo listings and removes them', async () => {
    const db = as('admin');
    await assertSucceeds(setDoc(doc(db, 'listings/l9'), { nurseryId: 'n1', plantId: 'p05', price: 50, quantity: 3, hidden: false, public: true }));
    await assertSucceeds(deleteDoc(doc(db, 'listings/l9')));
    await assertSucceeds(setDoc(doc(db, 'meta/seed'), { at: 1 }));
    await assertFails(setDoc(doc(as('cust'), 'meta/seed'), { at: 2 }));
  });
});

describe('US-16 reservations', () => {
  const item = { listingId: 'l1', plantId: 'p01', quantity: 2, price: 180 };
  const res = (over = {}) => ({
    customerId: 'cust', customerName: 'Sara', customerPhone: '0500000005', nurseryId: 'n1',
    items: [item], createdAt: '2026-11-17T10:00:00.000Z', status: 'pending', ...over,
  });

  test('a customer reserves for themselves, as pending', async () => {
    const db = as('cust', '+966500000005');
    await assertSucceeds(setDoc(doc(db, 'reservations/r1'), res()));
    await assertFails(setDoc(doc(db, 'reservations/r2'), res({ status: 'accepted' })));
    await assertFails(setDoc(doc(db, 'reservations/r3'), res({ customerId: 'other' })));
    await assertFails(setDoc(doc(db, 'reservations/r4'), res({ customerPhone: '0559999999' })));
    await assertFails(setDoc(doc(db, 'reservations/r5'), res({ items: [] })));
  });

  test('guests and partners cannot reserve', async () => {
    await assertFails(setDoc(doc(guest(), 'reservations/r1'), res()));
    await assertFails(setDoc(doc(as('n1owner', '+966500000002'), 'reservations/r1'), res({ customerId: 'n1owner', customerPhone: '0500000002' })));
  });

  test('the customer and that nursery read it; others cannot', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'reservations/r1'), res());
    });
    await assertSucceeds(getDoc(doc(as('cust'), 'reservations/r1')));
    await assertSucceeds(getDoc(doc(as('n1owner'), 'reservations/r1')));
    await assertFails(getDoc(doc(as('n5owner'), 'reservations/r1')));
    await assertSucceeds(getDocs(query(collection(as('cust'), 'reservations'), where('customerId', '==', 'cust'))));
    await assertSucceeds(getDocs(query(collection(as('n1owner'), 'reservations'), where('nurseryId', '==', 'n1'))));
  });
});

describe('US-17 accept or reject', () => {
  const pending = { customerId: 'cust', customerName: 'Sara', customerPhone: '0500000005', nurseryId: 'n1',
    items: [{ listingId: 'l1', plantId: 'p01', quantity: 1, price: 180 }], createdAt: '2026-11-17T10:00:00.000Z', status: 'pending' };
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'reservations/r1'), pending);
    });
  });

  test('the nursery accepts with acceptedAt', async () => {
    await assertSucceeds(updateDoc(doc(as('n1owner'), 'reservations/r1'), { status: 'accepted', acceptedAt: '2026-11-17T11:00:00.000Z' }));
  });

  test('the nursery rejects with a known reason only', async () => {
    await assertFails(updateDoc(doc(as('n1owner'), 'reservations/r1'), { status: 'rejected', rejectReason: 'bored' }));
    await assertSucceeds(updateDoc(doc(as('n1owner'), 'reservations/r1'), { status: 'rejected', rejectReason: 'outOfStock' }));
  });

  test('other nurseries and the customer cannot decide; nor can items change', async () => {
    await assertFails(updateDoc(doc(as('n5owner'), 'reservations/r1'), { status: 'accepted', acceptedAt: 'x' }));
    await assertFails(updateDoc(doc(as('cust'), 'reservations/r1'), { status: 'accepted', acceptedAt: 'x' }));
    await assertFails(updateDoc(doc(as('n1owner'), 'reservations/r1'), { status: 'accepted', acceptedAt: 'x', items: [] }));
  });

  test('a decided reservation cannot be decided again', async () => {
    await updateDoc(doc(as('n1owner'), 'reservations/r1'), { status: 'accepted', acceptedAt: 'x' });
    await assertFails(updateDoc(doc(as('n1owner'), 'reservations/r1'), { status: 'rejected', rejectReason: 'other' }));
  });
});

describe('US-03 verification', () => {
  test('guests see verified nurseries but not pending ones', async () => {
    await assertSucceeds(getDoc(doc(guest(), 'nurseries/n1')));
    await assertFails(getDoc(doc(guest(), 'nurseries/n5')));
  });

  test('a pending nursery can see its own record', async () => {
    await assertSucceeds(getDoc(doc(as('n5owner'), 'nurseries/n5')));
  });

  test('only the admin can verify a nursery', async () => {
    await assertFails(updateDoc(doc(as('cust'), 'nurseries/n5'), { status: 'verified' }));
    await assertFails(updateDoc(doc(as('n5owner'), 'nurseries/n5'), { status: 'verified' }));
    await assertSucceeds(updateDoc(doc(as('admin'), 'nurseries/n5'), { status: 'verified' }));
  });

  test('new nurseries must start as pending', async () => {
    await assertFails(setDoc(doc(as('admin'), 'nurseries/n9'), { nameEn: 'New', status: 'verified' }));
    await assertSucceeds(setDoc(doc(as('admin'), 'nurseries/n9'), { nameEn: 'New', status: 'pending' }));
  });

  test('listings of a pending nursery are hidden from customers', async () => {
    await assertFails(getDoc(doc(as('cust'), 'listings/l2')));
    await assertSucceeds(getDocs(query(collection(guest(), 'listings'), where('public', '==', true))));
    await assertFails(getDocs(collection(guest(), 'listings')));
  });
});

describe('US-04 server-side roles (NFR-05)', () => {
  test('a customer cannot write admin or nursery data', async () => {
    await assertFails(setDoc(doc(as('cust'), 'plants/p99'), { nameEn: 'Fake' }));
    await assertFails(setDoc(doc(as('cust'), 'listings/x'), { nurseryId: 'n1', plantId: 'p01', price: 1, quantity: 1, hidden: false, public: true }));
    await assertFails(setDoc(doc(as('cust'), 'priceRanges/pruning'), { min: 1, max: 2 }));
  });
});

describe('US-06 nursery listings', () => {
  const listing = (over = {}) => ({ nurseryId: 'n1', plantId: 'p05', price: 140, quantity: 6, hidden: false, public: true, ...over });

  test('a verified nursery adds a listing for a plant in the knowledge base', async () => {
    await assertSucceeds(setDoc(doc(as('n1owner'), 'listings/new'), listing()));
  });

  test('the plant must exist and values must be valid', async () => {
    await assertFails(setDoc(doc(as('n1owner'), 'listings/new'), listing({ plantId: 'nope' })));
    await assertFails(setDoc(doc(as('n1owner'), 'listings/new'), listing({ price: 0 })));
    await assertFails(setDoc(doc(as('n1owner'), 'listings/new'), listing({ quantity: -1 })));
  });

  test('a nursery cannot list for another nursery', async () => {
    await assertFails(setDoc(doc(as('n5owner'), 'listings/new'), listing({ nurseryId: 'n1' })));
  });

  test('a pending nursery cannot make its listing public', async () => {
    await assertFails(setDoc(doc(as('n5owner'), 'listings/new'), listing({ nurseryId: 'n5', public: true })));
    await assertSucceeds(setDoc(doc(as('n5owner'), 'listings/new'), listing({ nurseryId: 'n5', public: false })));
  });

  test('hiding a listing or setting quantity to 0 is allowed; hidden listings stay public (US-15 AC-02)', async () => {
    await assertSucceeds(updateDoc(doc(as('n1owner'), 'listings/l1'), { quantity: 0 }));
    await assertFails(updateDoc(doc(as('n1owner'), 'listings/l1'), { hidden: true, public: false }));
    await assertSucceeds(updateDoc(doc(as('n1owner'), 'listings/l1'), { hidden: true }));
    // Customers can still read it, so their cart shows it as not available.
    await assertSucceeds(getDoc(doc(as('cust'), 'listings/l1')));
  });

  test('a nursery cannot edit another nursery\'s listing', async () => {
    await assertFails(updateDoc(doc(as('n5owner'), 'listings/l1'), { price: 1 }));
  });
});

describe('review feedback', () => {
  const newPlant = (extra = {}) => ({ nameAr: 'نبتة', nameEn: 'Test plant', guideBacked: false, addedBy: 'n1', ...extra });

  test('a nursery adds a plant that is not in the list, marked as not guide-backed', async () => {
    await assertSucceeds(setDoc(doc(as('n1owner'), 'plants/c1'), newPlant()));
    await assertFails(setDoc(doc(as('n1owner'), 'plants/c2'), newPlant({ guideBacked: true })));
    await assertFails(setDoc(doc(as('n1owner'), 'plants/c3'), newPlant({ addedBy: 'n5' })));
    await assertFails(setDoc(doc(as('cust'), 'plants/c4'), newPlant()));
  });

  test('only the nursery that added a plant, or the admin, can delete it', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'plants/c1'), newPlant()));
    await assertFails(deleteDoc(doc(as('n5owner'), 'plants/c1')));
    await assertFails(deleteDoc(doc(as('n1owner'), 'plants/p01')));
    await assertSucceeds(deleteDoc(doc(as('n1owner'), 'plants/c1')));
    await assertSucceeds(deleteDoc(doc(as('admin'), 'plants/p05')));
  });

  test('a nursery deletes its own listing only', async () => {
    await assertFails(deleteDoc(doc(as('n5owner'), 'listings/l1')));
    await assertSucceeds(deleteDoc(doc(as('n1owner'), 'listings/l1')));
  });

  test('a listing can carry the nursery\'s own photo', async () => {
    await assertSucceeds(updateDoc(doc(as('n1owner'), 'listings/l1'), { photo: '/9j/4AAQSkZJRg==' }));
  });

  test('the admin edits and deletes partners and price ranges', async () => {
    await assertSucceeds(updateDoc(doc(as('admin'), 'nurseries/n1'), { nameEn: 'Renamed' }));
    await assertSucceeds(deleteDoc(doc(as('admin'), 'professionals/pr1')));
    await assertSucceeds(setDoc(doc(as('admin'), 'priceRanges/pruning'), { min: 60, max: 300 }));
    await assertFails(setDoc(doc(as('n1owner'), 'priceRanges/pruning'), { min: 60, max: 300 }));
  });

  test('a professional edits only their own services and cities', async () => {
    await assertSucceeds(updateDoc(doc(as('pr1owner'), 'professionals/pr1'), { services: ['planting', 'treatment'], cities: ['riyadh', 'jeddah'] }));
    await assertFails(updateDoc(doc(as('pr1owner'), 'professionals/pr1'), { status: 'verified', nameEn: 'X' }));
    await assertFails(updateDoc(doc(as('pr1owner'), 'professionals/pr1'), { services: [] }));
  });
});

describe('US-14 plant data edits', () => {
  const edit = (editorId) => ({ plantId: 'p01', field: 'water', oldValue: 'low', newValue: 'medium', editorId, editorName: 'Admin', at: '2026-11-02T10:00:00Z' });

  test('the admin edits a plant and logs the change as themselves', async () => {
    await assertSucceeds(updateDoc(doc(as('admin'), 'plants/p01'), { water: 'medium' }));
    await assertSucceeds(setDoc(doc(as('admin'), 'plantEdits/e1'), edit('admin')));
  });

  test('nobody else edits plants or writes the log, and the log cannot be changed', async () => {
    await assertFails(updateDoc(doc(as('n1owner'), 'plants/p01'), { water: 'medium' }));
    await assertFails(setDoc(doc(as('cust'), 'plantEdits/e2'), edit('cust')));
    await assertFails(setDoc(doc(as('admin'), 'plantEdits/e3'), edit('someoneElse')));
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'plantEdits/e4'), edit('admin')));
    await assertFails(updateDoc(doc(as('admin'), 'plantEdits/e4'), { newValue: 'high' }));
    await assertFails(deleteDoc(doc(as('admin'), 'plantEdits/e4')));
    await assertFails(getDoc(doc(as('cust'), 'plantEdits/e4')));
  });
});

describe('US-21 My Garden', () => {
  const plant = (extra = {}) => ({ ownerId: 'cust', plantId: 'p01', addedAt: '2026-11-20T10:00:00Z', source: 'manual', quantity: 1, ...extra });

  test('a customer adds a plant by hand to their own garden', async () => {
    await assertSucceeds(setDoc(doc(as('cust'), 'garden/g1'), plant()));
    await assertFails(setDoc(doc(as('cust'), 'garden/g2'), plant({ ownerId: 'someoneElse' })));
    await assertFails(setDoc(doc(as('cust'), 'garden/g3'), plant({ plantId: 'nope' })));
    await assertFails(setDoc(doc(as('n1owner'), 'garden/g4'), plant({ ownerId: 'n1owner' })));
  });

  test('only the owner reads it or records a watering', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'garden/g1'), plant()));
    await assertSucceeds(getDocs(query(collection(as('cust'), 'garden'), where('ownerId', '==', 'cust'))));
    await assertFails(getDoc(doc(as('n1owner'), 'garden/g1')));
    await assertSucceeds(updateDoc(doc(as('cust'), 'garden/g1'), { lastWateredAt: '2026-11-21T08:00:00Z' }));
    await assertFails(updateDoc(doc(as('cust'), 'garden/g1'), { plantId: 'p05' }));
    await assertFails(deleteDoc(doc(as('n1owner'), 'garden/g1')));
    await assertSucceeds(deleteDoc(doc(as('cust'), 'garden/g1')));
  });

  test('the owner sets where it lives and says the soil is still moist', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'garden/g1'), plant()));
    await assertSucceeds(setDoc(doc(as('cust'), 'garden/g2'), plant({ home: 'smallPot' })));
    await assertFails(setDoc(doc(as('cust'), 'garden/g3'), plant({ home: 'roof' })));
    await assertSucceeds(updateDoc(doc(as('cust'), 'garden/g1'), { home: 'bigPot' }));
    await assertFails(updateDoc(doc(as('cust'), 'garden/g1'), { home: 'roof' }));
    await assertSucceeds(updateDoc(doc(as('cust'), 'garden/g1'), { lastCheckedAt: '2026-11-21T08:00:00Z', pace: 1.15 }));
    await assertFails(updateDoc(doc(as('cust'), 'garden/g1'), { lastCheckedAt: '2026-11-22T08:00:00Z', pace: 5 }));
    await assertFails(updateDoc(doc(as('n1owner'), 'garden/g1'), { home: 'indoor' }));
  });
});

describe('US-20 picked up into My Garden', () => {
  const res = (status) => ({ customerId: 'cust', customerName: 'Sara', customerPhone: '0500000005', nurseryId: 'n1', items: [{ listingId: 'l1', plantId: 'p01', quantity: 1, price: 180 }], createdAt: '2026-11-20T10:00:00Z', status, acceptedAt: '2026-11-20T11:00:00Z' });
  const fromPickup = (extra = {}) => ({ ownerId: 'cust', plantId: 'p01', addedAt: '2026-11-21T10:00:00Z', source: 'pickup', quantity: 1, reservationId: 'r1', nurseryId: 'n1', ...extra });

  test('the nursery marks only an accepted reservation picked up', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'reservations/r1'), res('accepted'));
      await setDoc(doc(ctx.firestore(), 'reservations/r2'), res('pending'));
    });
    await assertFails(updateDoc(doc(as('n5owner'), 'reservations/r1'), { status: 'pickedUp', pickedUpAt: '2026-11-21T10:00:00Z' }));
    await assertFails(updateDoc(doc(as('cust'), 'reservations/r1'), { status: 'pickedUp', pickedUpAt: '2026-11-21T10:00:00Z' }));
    await assertFails(updateDoc(doc(as('n1owner'), 'reservations/r2'), { status: 'pickedUp', pickedUpAt: '2026-11-21T10:00:00Z' }));
    await assertSucceeds(updateDoc(doc(as('n1owner'), 'reservations/r1'), { status: 'pickedUp', pickedUpAt: '2026-11-21T10:00:00Z' }));
  });

  test('the customer adds plants only from their own picked-up reservation', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'reservations/r1'), res('pickedUp'));
      await setDoc(doc(ctx.firestore(), 'reservations/r2'), res('accepted'));
    });
    await assertFails(setDoc(doc(as('cust'), 'garden/g2'), fromPickup({ reservationId: 'r2' })));
    await assertFails(setDoc(doc(as('cust'), 'garden/g3'), fromPickup({ nurseryId: 'n5' })));
    await assertSucceeds(setDoc(doc(as('cust'), 'garden/g1'), fromPickup()));
    await assertSucceeds(updateDoc(doc(as('cust'), 'garden/g1'), { removedAt: '2026-11-22T10:00:00Z' }));
  });
});

describe('US-22 plant history', () => {
  const entry = (extra = {}) => ({ ownerId: 'cust', gardenPlantId: 'g1', kind: 'note', at: '2026-11-21T10:00:00Z', text: 'Moved it', ...extra });
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'garden/g1'), { ownerId: 'cust', plantId: 'p01', addedAt: '2026-11-20T10:00:00Z', source: 'manual', quantity: 1 });
      await setDoc(doc(ctx.firestore(), 'garden/g9'), { ownerId: 'someoneElse', plantId: 'p01', addedAt: '2026-11-20T10:00:00Z', source: 'manual', quantity: 1 });
    });
  });

  test('the owner adds waterings and notes to their own plants', async () => {
    await assertSucceeds(setDoc(doc(as('cust'), 'history/h1'), entry()));
    await assertSucceeds(setDoc(doc(as('cust'), 'history/h2'), { ownerId: 'cust', gardenPlantId: 'g1', kind: 'watered', at: '2026-11-21T10:00:00Z' }));
    await assertFails(setDoc(doc(as('cust'), 'history/h3'), entry({ gardenPlantId: 'g9' })));
    await assertFails(setDoc(doc(as('cust'), 'history/h4'), entry({ kind: 'proFeedback' })));
    await assertFails(setDoc(doc(as('cust'), 'history/h5'), entry({ text: 'x'.repeat(281) })));
  });

  test('the owner adds growth photos, size-limited, only as photo entries', async () => {
    const photo = { ownerId: 'cust', gardenPlantId: 'g1', kind: 'photo', at: '2026-11-21T10:00:00Z', photo: 'abc' };
    await assertSucceeds(setDoc(doc(as('cust'), 'history/p1'), photo));
    await assertFails(setDoc(doc(as('cust'), 'history/p2'), { ...photo, photo: 'x'.repeat(400001) }));
    await assertFails(setDoc(doc(as('cust'), 'history/p3'), { ownerId: 'cust', gardenPlantId: 'g1', kind: 'photo', at: '2026-11-21T10:00:00Z' }));
    await assertFails(setDoc(doc(as('cust'), 'history/p4'), entry({ photo: 'abc' })));
    await assertFails(setDoc(doc(as('cust'), 'history/p5'), { ...photo, gardenPlantId: 'g9' }));
  });

  test('history is private and cannot be rewritten', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'history/h1'), entry()));
    await assertFails(getDoc(doc(as('n1owner'), 'history/h1')));
    await assertFails(updateDoc(doc(as('cust'), 'history/h1'), { text: 'changed' }));
    await assertSucceeds(getDocs(query(collection(as('cust'), 'history'), where('ownerId', '==', 'cust'))));
  });
});

describe('US-22 AC-02 professional reads the plant history', () => {
  const job = (over = {}) => ({
    customerId: 'cust', professionalId: 'pr1', service: 'planting', gardenPlantId: 'g1', plantId: 'p01',
    visitAt: '2026-12-10T05:00:00.000Z', slot: 'morning', createdAt: '2026-12-04T10:00:00.000Z', status: 'accepted', ...over,
  });
  const access = (over = {}) => ({ professionalId: 'pr1', gardenPlantId: 'g1', bookingId: 'b1', ...over });
  const pro = () => as('pr1owner', '+966500000004');
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'users/pr2owner'), { phone: '+966500000006', name: 'Other', city: 'riyadh', role: 'professional', partnerId: 'pr2' });
      await setDoc(doc(db, 'garden/g1'), { ownerId: 'cust', plantId: 'p01', addedAt: '2026-11-20T10:00:00Z', source: 'manual', quantity: 1 });
      await setDoc(doc(db, 'garden/g9'), { ownerId: 'someoneElse', plantId: 'p01', addedAt: '2026-11-20T10:00:00Z', source: 'manual', quantity: 1 });
      await setDoc(doc(db, 'history/h1'), { ownerId: 'cust', gardenPlantId: 'g1', kind: 'note', at: '2026-11-21T10:00:00Z', text: 'Moved it' });
      await setDoc(doc(db, 'history/h9'), { ownerId: 'someoneElse', gardenPlantId: 'g9', kind: 'note', at: '2026-11-21T10:00:00Z', text: 'x' });
      await setDoc(doc(db, 'bookings/b1'), job());
      await setDoc(doc(db, 'bookings/b2'), job({ status: 'requested' }));
      await setDoc(doc(db, 'bookings/b3'), job({ status: 'rejected' }));
    });
  });

  test('with an accepted job the professional opens that plant and its history', async () => {
    await assertSucceeds(setDoc(doc(pro(), 'historyAccess/g1_pr1'), access()));
    await assertSucceeds(getDoc(doc(pro(), 'garden/g1')));
    await assertSucceeds(getDocs(query(collection(pro(), 'history'), where('gardenPlantId', '==', 'g1'))));
    await assertSucceeds(getDoc(doc(pro(), 'history/h1')));
  });

  test('no access before acceptance, after rejection, for another plant or another professional', async () => {
    await assertFails(getDoc(doc(pro(), 'garden/g1')));
    await assertFails(getDocs(query(collection(pro(), 'history'), where('gardenPlantId', '==', 'g1'))));
    await assertFails(setDoc(doc(pro(), 'historyAccess/g1_pr1'), access({ bookingId: 'b2' })));
    await assertFails(setDoc(doc(pro(), 'historyAccess/g1_pr1'), access({ bookingId: 'b3' })));
    await assertFails(setDoc(doc(pro(), 'historyAccess/g9_pr1'), access({ gardenPlantId: 'g9' })));
    await assertFails(setDoc(doc(as('pr2owner', '+966500000006'), 'historyAccess/g1_pr2'), access({ professionalId: 'pr2' })));
    await assertFails(setDoc(doc(as('cust'), 'historyAccess/g1_pr1'), access()));
    await assertSucceeds(setDoc(doc(pro(), 'historyAccess/g1_pr1'), access()));
    await assertFails(getDoc(doc(pro(), 'garden/g9')));
    await assertFails(getDoc(doc(pro(), 'history/h9')));
    await assertFails(getDocs(query(collection(pro(), 'history'), where('gardenPlantId', '==', 'g9'))));
    await assertFails(getDoc(doc(as('pr2owner'), 'history/h1')));
  });

  test('read only: the professional cannot write the customer\'s plant or history', async () => {
    await assertSucceeds(setDoc(doc(pro(), 'historyAccess/g1_pr1'), access()));
    await assertFails(updateDoc(doc(pro(), 'garden/g1'), { lastWateredAt: '2026-12-05T10:00:00Z' }));
    await assertFails(setDoc(doc(pro(), 'history/h2'), { ownerId: 'cust', gardenPlantId: 'g1', kind: 'note', at: '2026-12-05T10:00:00Z', text: 'x' }));
  });
});

describe('US-25 Ask Mashtal check', () => {
  const check = (extra = {}) => ({ ownerId: 'cust', gardenPlantId: 'g1', kind: 'check', at: '2026-12-04T10:00:00Z', text: 'Too much water', ...extra });
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'garden/g1'), { ownerId: 'cust', plantId: 'p01', addedAt: '2026-11-20T10:00:00Z', source: 'manual', quantity: 1 });
      await setDoc(doc(ctx.firestore(), 'garden/g9'), { ownerId: 'someoneElse', plantId: 'p01', addedAt: '2026-11-20T10:00:00Z', source: 'manual', quantity: 1 });
    });
  });

  test('the owner saves a check, with or without its photo, on their own plant', async () => {
    await assertSucceeds(setDoc(doc(as('cust'), 'history/c1'), check()));
    await assertSucceeds(setDoc(doc(as('cust'), 'history/c2'), check({ photo: 'abc' })));
    await assertFails(setDoc(doc(as('cust'), 'history/c3'), check({ photo: 'x'.repeat(400001) })));
    await assertFails(setDoc(doc(as('cust'), 'history/c4'), check({ gardenPlantId: 'g9' })));
    await assertFails(setDoc(doc(as('n1owner'), 'history/c5'), check({ ownerId: 'n1owner' })));
  });
});

describe('US-19 notice times', () => {
  test('a rejection records when it happened', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'reservations/r1'), {
      customerId: 'cust', customerName: 'Sara', customerPhone: '0500000005', nurseryId: 'n1',
      items: [{ listingId: 'l1', plantId: 'p01', quantity: 1, price: 180 }], createdAt: '2026-11-20T10:00:00Z', status: 'pending',
    }));
    await assertSucceeds(updateDoc(doc(as('n1owner'), 'reservations/r1'), { status: 'rejected', rejectReason: 'other', rejectedAt: '2026-11-20T11:00:00Z' }));
  });
});

describe('US-29 request a professional', () => {
  const request = (over = {}) => ({
    customerId: 'cust', customerName: 'Sara', customerPhone: '0500000005', professionalId: 'pr1', service: 'planting',
    gardenPlantId: 'g1', plantId: 'p01', visitAt: '2026-12-10T05:00:00.000Z', slot: 'morning',
    createdAt: '2026-12-04T10:00:00.000Z', status: 'requested', ...over,
  });
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'garden/g1'), { ownerId: 'cust', plantId: 'p01', addedAt: '2026-11-20T10:00:00Z', source: 'manual', quantity: 1 });
      await setDoc(doc(db, 'garden/g2'), { ownerId: 'someoneElse', plantId: 'p01', addedAt: '2026-11-20T10:00:00Z', source: 'manual', quantity: 1 });
      await setDoc(doc(db, 'professionals/pr9'), { nameEn: 'Pending pro', status: 'pending', services: ['planting'], cities: ['riyadh'] });
    });
  });

  test('a customer sends a request for their own plant, as requested', async () => {
    const db = as('cust', '+966500000005');
    await assertSucceeds(setDoc(doc(db, 'bookings/b1'), request()));
    await assertFails(setDoc(doc(db, 'bookings/b2'), request({ status: 'accepted' })));
    await assertFails(setDoc(doc(db, 'bookings/b3'), request({ customerId: 'other' })));
    await assertFails(setDoc(doc(db, 'bookings/b4'), request({ customerPhone: '0559999999' })));
    await assertFails(setDoc(doc(db, 'bookings/b5'), request({ slot: 'midnight' })));
    await assertFails(setDoc(doc(db, 'bookings/b6'), request({ price: 100 })));
  });

  test('only to a verified professional who offers the service, and only for the customer\'s own plant', async () => {
    const db = as('cust', '+966500000005');
    await assertFails(setDoc(doc(db, 'bookings/b1'), request({ professionalId: 'pr9' })));
    await assertFails(setDoc(doc(db, 'bookings/b2'), request({ service: 'pruning' })));
    await assertFails(setDoc(doc(db, 'bookings/b3'), request({ gardenPlantId: 'g2' })));
  });

  test('guests and partners cannot request', async () => {
    await assertFails(setDoc(doc(guest(), 'bookings/b1'), request()));
    await assertFails(setDoc(doc(as('pr1owner', '+966500000004'), 'bookings/b1'), request({ customerId: 'pr1owner', customerPhone: '0500000004' })));
  });

  test('the customer and that professional read it; others cannot', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'bookings/b1'), request()));
    await assertSucceeds(getDoc(doc(as('cust'), 'bookings/b1')));
    await assertSucceeds(getDoc(doc(as('pr1owner'), 'bookings/b1')));
    await assertSucceeds(getDoc(doc(as('admin'), 'bookings/b1')));
    await assertFails(getDoc(doc(as('n1owner'), 'bookings/b1')));
    await assertSucceeds(getDocs(query(collection(as('cust'), 'bookings'), where('customerId', '==', 'cust'))));
    await assertSucceeds(getDocs(query(collection(as('pr1owner'), 'bookings'), where('professionalId', '==', 'pr1'))));
  });

  test('the customer cannot change a request, and a professional cannot accept without a price', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'bookings/b1'), request()));
    await assertFails(updateDoc(doc(as('cust'), 'bookings/b1'), { slot: 'evening' }));
    await assertFails(updateDoc(doc(as('pr1owner'), 'bookings/b1'), { status: 'accepted' }));
  });
});

describe('US-30 professional accepts or rejects', () => {
  const requested = {
    customerId: 'cust', customerName: 'Sara', customerPhone: '0500000005', professionalId: 'pr1', service: 'planting',
    gardenPlantId: 'g1', plantId: 'p01', visitAt: '2026-12-10T05:00:00.000Z', slot: 'morning',
    createdAt: '2026-12-04T10:00:00.000Z', status: 'requested',
  };
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'priceRanges/planting'), { service: 'planting', min: 100, max: 300 });
      await setDoc(doc(db, 'bookings/b1'), requested);
      await setDoc(doc(db, 'users/pr2owner'), { phone: '+966500000006', name: 'Green', city: 'riyadh', role: 'professional', partnerId: 'pr2' });
    });
  });
  const at = '2026-12-04T12:00:00.000Z';

  test('AC-01 the professional accepts with a price inside the admin range only', async () => {
    const db = as('pr1owner');
    await assertFails(updateDoc(doc(db, 'bookings/b1'), { status: 'accepted', acceptedAt: at, price: 99 }));
    await assertFails(updateDoc(doc(db, 'bookings/b1'), { status: 'accepted', acceptedAt: at, price: 301 }));
    await assertFails(updateDoc(doc(db, 'bookings/b1'), { status: 'accepted', acceptedAt: at }));
    await assertSucceeds(updateDoc(doc(db, 'bookings/b1'), { status: 'accepted', acceptedAt: at, price: 300 }));
  });

  test('AC-02 the professional rejects', async () => {
    await assertSucceeds(updateDoc(doc(as('pr1owner'), 'bookings/b1'), { status: 'rejected', rejectedAt: at }));
  });

  test('another professional or the customer cannot answer; nor can other fields change', async () => {
    await assertFails(updateDoc(doc(as('pr2owner'), 'bookings/b1'), { status: 'rejected', rejectedAt: at }));
    await assertFails(updateDoc(doc(as('cust'), 'bookings/b1'), { status: 'accepted', acceptedAt: at, price: 200 }));
    await assertFails(updateDoc(doc(as('pr1owner'), 'bookings/b1'), { status: 'accepted', acceptedAt: at, price: 200, slot: 'evening' }));
  });

  test('an answered request cannot be answered again, and the agreed price cannot change', async () => {
    await updateDoc(doc(as('pr1owner'), 'bookings/b1'), { status: 'accepted', acceptedAt: at, price: 200 });
    await assertFails(updateDoc(doc(as('pr1owner'), 'bookings/b1'), { status: 'rejected', rejectedAt: at }));
    await assertFails(updateDoc(doc(as('pr1owner'), 'bookings/b1'), { price: 250 }));
  });
});

describe('US-13 AC-02 agreed price is kept', () => {
  test('after the admin changes the range, the accepted price stays and cannot be edited', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'priceRanges/planting'), { service: 'planting', min: 100, max: 300 });
      await setDoc(doc(db, 'bookings/b1'), {
        customerId: 'cust', customerName: 'Sara', customerPhone: '0500000005', professionalId: 'pr1', service: 'planting',
        gardenPlantId: 'g1', plantId: 'p01', visitAt: '2026-12-10T05:00:00.000Z', slot: 'morning',
        createdAt: '2026-12-04T10:00:00.000Z', status: 'accepted', price: 280, acceptedAt: '2026-12-04T12:00:00.000Z',
      });
    });
    await assertSucceeds(setDoc(doc(as('admin'), 'priceRanges/planting'), { service: 'planting', min: 100, max: 200 }));
    const snap = await assertSucceeds(getDoc(doc(as('cust'), 'bookings/b1')));
    if (snap.data().price !== 280) throw new Error('price changed');
    await assertFails(updateDoc(doc(as('pr1owner'), 'bookings/b1'), { price: 200 }));
    await assertFails(updateDoc(doc(as('admin'), 'bookings/b1'), { price: 200 }));
  });
});

describe('US-31 mark the job done with feedback', () => {
  const job = (over = {}) => ({
    customerId: 'cust', customerName: 'Sara', customerPhone: '0500000005', professionalId: 'pr1', service: 'planting',
    gardenPlantId: 'g1', plantId: 'p01', visitAt: '2026-12-10T05:00:00.000Z', slot: 'morning',
    createdAt: '2026-12-04T10:00:00.000Z', status: 'accepted', price: 200, acceptedAt: '2026-12-04T12:00:00.000Z', ...over,
  });
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'garden/g1'), { ownerId: 'cust', plantId: 'p01', addedAt: '2026-11-20T10:00:00Z', source: 'manual', quantity: 1 });
      await setDoc(doc(db, 'bookings/b1'), job());
      await setDoc(doc(db, 'bookings/b2'), job({ status: 'requested', price: null }));
    });
  });
  const done = { status: 'done', doneAt: '2026-12-10T09:00:00.000Z', workDone: 'Pruned', advice: 'Water weekly' };

  test('that professional marks an accepted job done with feedback', async () => {
    await assertFails(updateDoc(doc(as('pr1owner'), 'bookings/b1'), { ...done, workDone: '' }));
    await assertFails(updateDoc(doc(as('pr1owner'), 'bookings/b1'), { ...done, price: 999 }));
    await assertFails(updateDoc(doc(as('cust'), 'bookings/b1'), done));
    await assertFails(updateDoc(doc(as('pr1owner'), 'bookings/b2'), done), 'not an accepted job');
    await assertSucceeds(updateDoc(doc(as('pr1owner'), 'bookings/b1'), done));
    await assertFails(updateDoc(doc(as('pr1owner'), 'bookings/b1'), { workDone: 'Changed' }));
  });

  test('the customer copies a done job\'s feedback into that plant\'s history only', async () => {
    const entry = { ownerId: 'cust', gardenPlantId: 'g1', kind: 'proFeedback', at: '2026-12-10T09:00:00.000Z', text: 'Pruned\nWater weekly', sourceName: 'Abdullah', bookingId: 'b1' };
    await assertFails(setDoc(doc(as('cust'), 'history/h-b1'), entry), 'not done yet');
    await updateDoc(doc(as('pr1owner'), 'bookings/b1'), done);
    await assertFails(setDoc(doc(as('cust'), 'history/h-b2'), { ...entry, bookingId: 'b2' }));
    await assertFails(setDoc(doc(as('cust'), 'history/h-x'), { ...entry, gardenPlantId: 'g9' }));
    await assertFails(setDoc(doc(as('pr1owner'), 'history/h-b1'), { ...entry, ownerId: 'pr1owner' }));
    await assertSucceeds(setDoc(doc(as('cust'), 'history/h-b1'), entry));
  });
});

describe('US-32 confirm and rate', () => {
  const job = (over = {}) => ({
    customerId: 'cust', customerName: 'Sara', customerPhone: '0500000005', professionalId: 'pr1', service: 'planting',
    gardenPlantId: 'g1', plantId: 'p01', visitAt: '2026-12-10T05:00:00.000Z', slot: 'morning',
    createdAt: '2026-12-04T10:00:00.000Z', status: 'done', price: 200, acceptedAt: '2026-12-04T12:00:00.000Z',
    doneAt: '2026-12-10T09:00:00.000Z', workDone: 'Pruned', ...over,
  });
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'professionals/pr1'), { nameEn: 'Abdullah', status: 'verified', services: ['planting'], cities: ['riyadh'], rating: 4, jobsDone: 3 });
      await setDoc(doc(db, 'bookings/b1'), job());
      await setDoc(doc(db, 'bookings/b2'), job({ status: 'accepted' }));
    });
  });
  const confirm = { status: 'confirmed', confirmedAt: '2026-12-10T12:00:00.000Z', proRating: 5, jobRating: 4 };
  const batchConfirm = async (db, id, booking, pro) => {
    const { writeBatch } = await import('firebase/firestore');
    const batch = writeBatch(db);
    batch.update(doc(db, `bookings/${id}`), booking);
    batch.update(doc(db, 'professionals/pr1'), pro);
    return batch.commit();
  };

  test('AC-01 the customer confirms a done job once with 1-5 ratings', async () => {
    const db = as('cust');
    await assertFails(updateDoc(doc(db, 'bookings/b1'), { ...confirm, proRating: 6 }));
    await assertFails(updateDoc(doc(db, 'bookings/b1'), { ...confirm, jobRating: 0 }));
    await assertFails(updateDoc(doc(db, 'bookings/b2'), confirm), 'not done yet');
    await assertFails(updateDoc(doc(as('pr1owner'), 'bookings/b1'), confirm));
    await assertSucceeds(updateDoc(doc(db, 'bookings/b1'), confirm));
    await assertFails(updateDoc(doc(db, 'bookings/b1'), { proRating: 1 }), 'once only');
  });

  test('the professional\'s rating moves only with a matching confirmed job', async () => {
    const db = as('cust');
    // (4 * 3 + 5) / 4 = 4.25
    await assertFails(batchConfirm(db, 'b1', confirm, { rating: 5, jobsDone: 4, lastRatedBooking: 'b1' }));
    await assertFails(updateDoc(doc(db, 'professionals/pr1'), { rating: 4.25, jobsDone: 4, lastRatedBooking: 'b1' }), 'without confirming');
    await assertSucceeds(batchConfirm(db, 'b1', confirm, { rating: 4.25, jobsDone: 4, lastRatedBooking: 'b1' }));
    await assertFails(updateDoc(doc(db, 'professionals/pr1'), { rating: 4.4, jobsDone: 5, lastRatedBooking: 'b1' }), 'not twice');
  });
});
