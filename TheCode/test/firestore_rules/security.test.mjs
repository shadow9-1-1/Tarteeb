import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { after, before, beforeEach, test } from 'node:test';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, collectionGroup, deleteDoc, deleteField, doc, documentId,
  getDoc, getDocs, query, runTransaction, serverTimestamp, setDoc, Timestamp,
  updateDoc, where, writeBatch,
} from 'firebase/firestore';

// A fixed demo project and loopback endpoint prevent accidental live testing.
const projectId = 'demo-tarteeb-rules';
const root = new URL('../../', import.meta.url);
const examples = JSON.parse(await readFile(new URL('docs/schema/examples.json', root), 'utf8'));
const instantFields = new Set(['createdAt', 'updatedAt', 'dueAt', 'startsAt', 'endsAt', 'startedAt', 'endedAt']);
const kinds = ['users', 'tasks', 'courses', 'courseResources', 'meetings', 'habits', 'goals', 'projects', 'quickNotes', 'routines', 'focusSessions', 'calendarEvents'];
let environment;

function exampleFor(kind) {
  return examples.find(({ path }) => (path.split('/')[2] ?? 'users') === kind);
}

function dataFor(kind, uid, { create = false } = {}) {
  const source = exampleFor(kind).data;
  const result = Object.fromEntries(Object.entries(source).map(([key, value]) => [
    key, value !== null && instantFields.has(key) ? Timestamp.fromDate(new Date(value)) : value,
  ]));
  result.ownerId = uid;
  if (create) result.createdAt = result.updatedAt = serverTimestamp();
  return result;
}

function pathFor(kind, uid, fresh = false) {
  return kind === 'users' ? `users/${uid}`
    : `users/${uid}/${kind}/${fresh ? 'new-record' : exampleFor(kind).path.split('/').at(-1)}`;
}

function db(uid) {
  return uid === null ? environment.unauthenticatedContext().firestore()
    : environment.authenticatedContext(uid).firestore();
}

async function freshTarget(kind, uid) {
  // Profiles have no separate record ID; remove only the target profile in setup
  // so a set() genuinely tests create, rather than failing update validation.
  if (kind === 'users') {
    await environment.withSecurityRulesDisabled(async (context) => {
      await deleteDoc(doc(context.firestore(), pathFor(kind, uid)));
    });
  }
  return pathFor(kind, uid, true);
}

before(async () => {
  environment = await initializeTestEnvironment({
    projectId,
    firestore: {
      host: '127.0.0.1', port: 8085,
      rules: await readFile(new URL('firestore.rules', root), 'utf8'),
    },
  });
});

beforeEach(async () => {
  await environment.clearFirestore();
  // Only fixture setup bypasses rules. Every assertion uses an ordinary client.
  await environment.withSecurityRulesDisabled(async (context) => {
    const batch = writeBatch(context.firestore());
    for (const uid of ['alice', 'bob']) {
      for (const example of examples) {
        const parts = example.path.split('/');
        const kind = parts[2] ?? 'users';
        const data = Object.fromEntries(Object.entries(example.data).map(([key, value]) => [
          key, value !== null && instantFields.has(key) ? Timestamp.fromDate(new Date(value)) : value,
        ]));
        batch.set(doc(context.firestore(), parts.length === 2 ? `users/${uid}`
          : `users/${uid}/${kind}/${parts[3]}`), { ...data, ownerId: uid });
      }
    }
    batch.set(doc(context.firestore(), 'users/bob/courses/bob-only'), dataFor('courses', 'bob'));
    await batch.commit();
  });
});

after(async () => { await environment?.cleanup(); });

test('every planning fixture has owner isolation tests', () => {
  assert.deepEqual(new Set(kinds), new Set(examples.map(({ path }) => path.split('/')[2] ?? 'users')));
});

test('FR-C14 resources require a web URL or note and stay with one active course', async () => {
  const client = db('alice');
  const target = doc(client, 'users/alice/courseResources/new-record');
  const draft = dataFor('courseResources', 'alice', {create: true});
  for (const changes of [
    {url: null, notes: ' \n '}, {notes: 'x'.repeat(10001)}, {url: 'https://example.org/' + 'x'.repeat(2048)},
    {mode: 'personal'}, {courseId: 'missing'}, {courseId: 'bob-only'}, {courseId: null},
    ...['javascript:alert(1)', 'file:///tmp/f', 'https://', 'example.org', 'https://x y',
      'https://user@example.org', 'https://example.org:65536', 'https://x/path\\bad'].map(url => ({url})),
  ]) {
    await assertFails(setDoc(target, {...draft, ...changes}));
  }
  await assertSucceeds(setDoc(target, {...draft, url: null, notes: 'Week 1\nRead chapter 2'}));
  const edit = (fields) => updateDoc(target, {...fields, updatedAt: serverTimestamp()});
  await assertSucceeds(edit({url: 'https://example.org:8443/week?q=2#lab', notes: ''}));
  await assertSucceeds(edit({url: 'http://example.org', notes: 'Updated'}));
  await assertSucceeds(setDoc(doc(client, 'users/alice/courses/second'), dataFor('courses', 'alice', {create: true})));
  await assertFails(edit({courseId: 'second'}));
  await assertSucceeds(updateDoc(doc(client, pathFor('courses', 'alice')), {archived: true, updatedAt: serverTimestamp()}));
  await assertFails(edit({notes: 'Stale'}));
  await assertFails(setDoc(doc(client, 'users/alice/courseResources/late'), draft));
});

test('FR-C13 GPA scale and grades are owner-scoped and bounded', async () => {
  const client = db('alice');
  const profile = doc(client, 'users/alice');
  const course = doc(client, pathFor('courses', 'alice'));
  const setScale = (gradingScale) => updateDoc(profile, { gradingScale, updatedAt: serverTimestamp() });
  const grade = (grade) => updateDoc(course, { grade, updatedAt: serverTimestamp() });
  const newCourse = doc(client, pathFor('courses', 'alice', true));
  const draft = dataFor('courses', 'alice', { create: true });
  await assertFails(setDoc(newCourse, { ...draft, grade: 'HD' }));
  await assertSucceeds(setDoc(newCourse, { ...draft, grade: 'B' }));
  await assertSucceeds(grade('A-'));
  await assertFails(grade('HD'));
  const full = Object.fromEntries(Array.from({length: 16}, (_, i) => ['G' + i, i]));
  for (const invalid of [null, {}, {A: 4}, {P: 0, F: 0}, {' ': 4, F: 0}, {A: '4', F: 0},
      {A: 4, F: -1}, {A: 101, F: 0}, {A: NaN, F: 0}, {...full, X: 1}]) {
    await assertFails(setScale(invalid));
  }
  await assertFails(setScale({ ...full, G15: -1 }));
  await assertSucceeds(setScale(full));
  await assertSucceeds(updateDoc(profile, {timeZone: 'America/Chicago',
    focusSettings: {sessionMinutes:25,shortBreakMinutes:5,longBreakMinutes:15,sessionsBeforeLongBreak:4,
      autoStartBreaks:false,autoStartSessions:false,soundEnabled:true},updatedAt:serverTimestamp()}));
  await assertSucceeds(setScale({HD: 5, P: 2.5, F: 0}));
  await assertSucceeds(updateDoc(course, {credits: 0, updatedAt: serverTimestamp()}));
  await assertSucceeds(grade('HD'));
  await assertFails(grade('B'));
  await assertFails(grade(null));
  await assertFails(updateDoc(doc(db('bob'), profile.path), {gradingScale:{P: 2,F: 0},updatedAt:serverTimestamp()}));
  await assertFails(updateDoc(doc(db('bob'), course.path), {grade:'F',updatedAt:serverTimestamp()}));
  await assertSucceeds(grade(deleteField()));
});

function checklistFor(items, order = Object.keys(items)) { return { items, order }; }

test('dated assignments validate month lengths and leap centuries', async () => {
  const task = doc(db('alice'), pathFor('tasks', 'alice'));
  const date = dueDate => updateDoc(task, {dueDate, dueAt: null, updatedAt: serverTimestamp()});
  for (const valid of ['0001-01-01', '0400-02-29', '2000-02-29', '2024-02-29', '2026-04-30', '9999-12-31']) {
    await assertSucceeds(date(valid));
  }
  for (const invalid of ['0000-01-01', '1900-02-29', '2100-02-29', '2026-02-29', '2024-02-30',
      '2026-04-31', '2026-09-31', '2026-01-00', '2026-13-01', '2026-1-1', 20260101]) {
    await assertFails(date(invalid));
  }
});

test('FR-C16 only course-linked Campus assignments accept independent subtasks', async () => {
  const client = db('alice');
  const target = doc(client, 'users/alice/tasks/assignment');
  const steps = { outline: { title: 'Outline', completed: true }, review: { title: 'Review', completed: false } };
  const draft = { ...dataFor('tasks', 'alice', { create: true }), subtasks: checklistFor(steps) };
  for (const invalid of [
    { courseId: null }, { courseId: 'bob-only' }, { mode: 'personal', courseId: null },
    { checklist: draft.subtasks }, { subtasks: null },
    { subtasks: checklistFor(steps, ['review', 'review']) },
    { subtasks: checklistFor({ a: { title: ' ', completed: false } }) },
    { subtasks: checklistFor({ a: { title: 'X', completed: 1 } }) },
    { subtasks: checklistFor(Object.fromEntries(Array.from({length: 9}, (_, i) => ['id' + i, steps.review]))) },
  ]) {
    await assertFails(setDoc(target, { ...draft, ...invalid }));
  }
  await assertSucceeds(setDoc(target, draft));
  const patch = { 'subtasks.items.review.completed': true, updatedAt: serverTimestamp() };
  await assertFails(updateDoc(doc(db('bob'), target.path), patch));
  await assertFails(updateDoc(doc(db(null), target.path), patch));
  await assertSucceeds(updateDoc(target, patch));
  const saved = (await getDoc(target)).data();
  assert.equal(saved.status, draft.status);
  assert.equal(saved.subtasks.items.outline.completed, true);
  assert.equal(saved.subtasks.items.review.completed, true);
  await assertSucceeds(updateDoc(target, { subtasks: checklistFor({}), updatedAt: serverTimestamp() }));
});

test('FR-C16 full assignment supports eight subtasks, ten tags and parent status changes', async () => {
  const target = doc(db('alice'), 'users/alice/tasks/full-assignment');
  const items = Object.fromEntries(Array.from({ length: 8 }, (_, i) => ['step-' + i, { title: 'x'.repeat(160), completed: false }]));
  await assertSucceeds(setDoc(target, {
    ...dataFor('tasks', 'alice', { create: true }), tags: Array.from({ length: 10 }, (_, i) => 'tag-' + i),
    subtasks: checklistFor(items), dueAt: null, dueDate: '2000-02-29', category: 'x'.repeat(80),
    startsAt: Timestamp.fromDate(new Date('2026-12-04T08:00:00Z')),
    endsAt: Timestamp.fromDate(new Date('2026-12-04T09:00:00Z')),
  }));
  await assertSucceeds(updateDoc(target, { status: 'completed', completedAt: serverTimestamp(), updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(target, { 'subtasks.items.step-7.completed': true, updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(target, { status: 'inProgress', completedAt: null, updatedAt: serverTimestamp() }));
});

function deletionClient(uid, age = 0, provider = 'password') {
  return environment.authenticatedContext(uid, {
    auth_time: Math.floor(Date.now() / 1000) - age,
    firebase: { sign_in_provider: provider },
  }).firestore();
}

function deletionRequest() {
  return { status: 'queued', confirmed: true, requestedAt: serverTimestamp(), attemptAfter: serverTimestamp() };
}

test('FR-S22 requests require recent password authentication, own profile and explicit confirmation', async () => {
  const path = 'accountDeletions/alice';
  const target = doc(deletionClient('alice'), path);
  for (const client of [db(null), deletionClient('bob'), deletionClient('alice', 301),
    deletionClient('alice', -60), deletionClient('alice', 0, 'anonymous')]) {
    await assertFails(setDoc(doc(client, path), deletionRequest()));
  }
  await assertFails(setDoc(doc(deletionClient('missing'), 'accountDeletions/missing'), deletionRequest()));
  for (const patch of [{ confirmed: false }, { status: 'complete' }, { ownerId: 'bob' },
    { requestedAt: Timestamp.fromMillis(0) }, { attemptAfter: Timestamp.fromMillis(0) }]) {
    await assertFails(setDoc(target, { ...deletionRequest(), ...patch }));
  }
  await assertSucceeds(setDoc(target, deletionRequest()));
  assert.equal((await getDoc(target)).data().status, 'queued');
  await assertFails(getDoc(doc(db('bob'), path)));
  await assertFails(getDocs(collection(db('alice'), 'accountDeletions')));
  await assertFails(updateDoc(target, { status: 'complete' }));
  await assertFails(deleteDoc(target));
});

for (const [target, other] of [['alice', 'bob'], ['bob', 'alice']]) {
  test(`accountDeletions: only ${target} may submit and read their immutable request`, async () => {
    const path = 'accountDeletions/' + target;
    const owner = deletionClient(target);
    const outsiders = [deletionClient(other), db(null)];
    for (const client of outsiders) {
      await assertFails(setDoc(doc(client, path), deletionRequest()));
    }
    await assertSucceeds(setDoc(doc(owner, path), deletionRequest()));
    for (const client of [owner, ...outsiders]) {
      const ref = doc(client, path);
      if (client === owner) assert.equal((await getDoc(ref)).data().status, 'queued');
      else await assertFails(getDoc(ref));
      await assertFails(getDocs(collection(client, 'accountDeletions')));
      await assertFails(getDocs(query(collection(client, 'accountDeletions'), where(documentId(), '==', target))));
      await assertFails(updateDoc(ref, { confirmed: false }));
      await assertFails(setDoc(ref, deletionRequest()));
      await assertFails(deleteDoc(ref));
    }
  });
}

test('FR-S22 a batch cannot queue deletion and mutate the owner tree together', async () => {
  const client = deletionClient('alice');
  const request = doc(client, 'accountDeletions/alice');
  const task = doc(client, 'users/alice/tasks/new-record');
  const batch = writeBatch(client);
  batch.set(request, deletionRequest());
  batch.set(task, dataFor('tasks', 'alice', { create: true }));
  await assertFails(batch.commit());
  assert.equal((await getDoc(request)).exists(), false);
  assert.equal((await getDoc(task)).exists(), false);
});

test('FR-S22 an accepted request freezes only that owner, including nested and archived records', async () => {
  const alice = deletionClient('alice');
  const bob = db('bob');
  await assertSucceeds(setDoc(doc(alice, 'accountDeletions/alice'), deletionRequest()));
  for (const kind of kinds) {
    await assertFails(getDoc(doc(alice, pathFor(kind, 'alice'))));
    await assertSucceeds(getDoc(doc(bob, pathFor(kind, 'bob'))));
    await assertFails(updateDoc(doc(alice, pathFor(kind, 'alice')), { updatedAt: serverTimestamp() }));
    if (kind !== 'users') {
      await assertFails(getDocs(collection(alice, 'users/alice/' + kind)));
      await assertFails(setDoc(doc(alice, pathFor(kind, 'alice', true)), dataFor(kind, 'alice', { create: true })));
    }
  }
  await assertSucceeds(setDoc(doc(bob, 'users/bob/tasks/new'), dataFor('tasks', 'bob', { create: true })));
});

test('FR-C03 meetings require valid Campus times, weekdays and a stable active course', async () => {
  const client = db('alice');
  const target = doc(client, 'users/alice/meetings/weekly');
  const meeting = { ...dataFor('meetings', 'alice', { create: true }),
    weekday: 7, startMinute: 540, endMinute: 600, room: 'B12', kind: 'lab' };
  for (const patch of [{ weekday: 0 }, { weekday: 8 }, { weekday: 2.5 }, { weekday: 'Mon' },
    { startMinute: -1 }, { endMinute: 1441 }, { endMinute: 540 }, { endMinute: 539 },
    { mode: 'personal' }, { kind: 'exam' }, { courseId: 'bob-only' }]) {
    await assertFails(setDoc(target, { ...meeting, ...patch }));
  }
  await assertSucceeds(setDoc(target, meeting));
  await assertSucceeds(updateDoc(target, { kind: 'tutorial', weekday: 1, updatedAt: serverTimestamp() }));
  const saved = (await getDoc(target)).data();
  assert.deepEqual([saved.kind, saved.weekday, saved.startMinute, saved.endMinute, saved.room],
    ['tutorial', 1, 540, 600, 'B12']);
  await assertSucceeds(setDoc(doc(client, 'users/alice/courses/other'), dataFor('courses', 'alice', { create: true })));
  await assertFails(updateDoc(target, { courseId: 'other', updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(doc(client, 'users/alice/courses/' + meeting.courseId),
    { archived: true, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(target, { room: 'A10', updatedAt: serverTimestamp() }));
  await assertFails(setDoc(doc(client, 'users/alice/meetings/late'), meeting));
});

test('FR-C07 exams require an active owned course, exact positive minutes and location', async () => {
  const client = db('alice');
  const target = doc(client, 'users/alice/calendarEvents/exam-1');
  const course = doc(client, pathFor('courses', 'alice'));
  const exam = { ...dataFor('calendarEvents', 'alice', { create: true }),
    mode: 'campus', sourceType: 'course', sourceId: course.id, eventType: 'exam',
    startsAt: Timestamp.fromMillis(1800000000000), endsAt: Timestamp.fromMillis(1800005400000),
    durationMinutes: 90, location: 'Hall A' };
  for (const patch of [{ sourceId: null }, { sourceId: 'bob-only' }, { sourceType: null, sourceId: null },
    { sourceType: 'task', sourceId: exampleFor('tasks').path.split('/').at(-1) },
    { mode: 'personal' }, { eventType: 'other' }, { durationMinutes: 0 }, { durationMinutes: -1 },
    { durationMinutes: 89 }, { durationMinutes: 90.5 }, { durationMinutes: '90' },
    { location: '   ' }, { location: 'x'.repeat(161) }, { endsAt: exam.startsAt }]) {
    await assertFails(setDoc(target, { ...exam, ...patch }));
  }
  for (const field of ['eventType', 'location', 'durationMinutes', 'sourceId']) {
    const partial = { ...exam };
    delete partial[field];
    await assertFails(setDoc(target, partial));
  }
  await assertSucceeds(setDoc(target, exam));
  assert.equal((await getDoc(target)).data().location, 'Hall A');
  await assertFails(getDoc(doc(db('bob'), target.path)));
  await assertSucceeds(setDoc(doc(client, 'users/alice/courses/other'), dataFor('courses', 'alice', { create: true })));
  await assertFails(updateDoc(target, { sourceId: 'other', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(target, { eventType: deleteField(), durationMinutes: deleteField(),
    location: deleteField(), updatedAt: serverTimestamp() }));
  const batch = writeBatch(client);
  batch.update(course, { archived: true, updatedAt: serverTimestamp() });
  batch.set(doc(client, 'users/alice/calendarEvents/late'), exam);
  await assertFails(batch.commit());
  await assertSucceeds(updateDoc(course, { archived: true, updatedAt: serverTimestamp() }));
  await assertFails(setDoc(doc(client, 'users/alice/calendarEvents/late'), exam));
});

test('FR-C09 study plans require an active course and matching Campus focus receipts', async () => {
  const client = db('alice');
  const course = doc(client, pathFor('courses', 'alice'));
  const target = doc(client, 'users/alice/calendarEvents/study');
  const plan = { ...dataFor('calendarEvents', 'alice', { create: true }),
    mode: 'campus', sourceType: 'course', sourceId: course.id, eventType: 'studySession',
    startsAt: Timestamp.fromMillis(1800000000000), endsAt: Timestamp.fromMillis(1800001800000),
    durationMinutes: 30 };
  for (const patch of [{ sourceId: null }, { sourceId: 'bob-only' }, { mode: 'personal' },
    { sourceType: 'task' }, { durationMinutes: 0 }, { durationMinutes: 2.5 }, { durationMinutes: 31 },
    { durationMinutes: 181, endsAt: Timestamp.fromMillis(1800010860000) },
    { location: 'Hall' }, { actualMinutes: 20 }]) {
    await assertFails(setDoc(target, { ...plan, ...patch }));
  }
  await assertSucceeds(setDoc(target, plan));
  await assertFails(getDoc(doc(db('bob'), target.path)));
  await assertSucceeds(setDoc(doc(client, 'users/alice/courses/second'), dataFor('courses', 'alice', { create: true })));
  await assertFails(updateDoc(target, { sourceId: 'second', updatedAt: serverTimestamp() }));
  const receipt = doc(client, 'users/alice/focusSessions/actual');
  const focus = { ...dataFor('focusSessions', 'alice', { create: true }), mode: 'campus',
    taskId: null, courseId: course.id, studySessionId: 'study' };
  for (const patch of [{ mode: 'personal' }, { courseId: 'second' }, { courseId: null },
    { studySessionId: 'missing' }, { studySessionId: 'event-1' }]) {
    await assertFails(setDoc(receipt, { ...focus, ...patch }));
  }
  await assertSucceeds(setDoc(receipt, focus));
  await assertFails(updateDoc(receipt, { studySessionId: deleteField(), updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(course, { archived: true, updatedAt: serverTimestamp() }));
  await assertFails(setDoc(doc(client, 'users/alice/calendarEvents/late'), plan));
});

test('FR-S20 completion dates are server recorded, owner scoped and stable through edits', async () => {
  const target = doc(db('alice'), 'users/alice/tasks/summary-task');
  await assertSucceeds(setDoc(target, { ...dataFor('tasks', 'alice', { create: true }),
    status: 'completed', completedAt: serverTimestamp() }));
  const first = (await getDoc(target)).data().completedAt;
  await assertSucceeds(updateDoc(target, { title: 'Renamed', updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(target, { status: 'completed', updatedAt: serverTimestamp() }));
  assert.ok((await getDoc(target)).data().completedAt.isEqual(first));
  await assertFails(updateDoc(target, { completedAt: serverTimestamp(), updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(target, { completedAt: null, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(target, { status: 'toDo', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(db('bob'), target.path), { status: 'toDo', completedAt: null, updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(target, { status: 'toDo', completedAt: null, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(target, { status: 'completed', completedAt: first, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(target, { status: 'completed', updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(target, { status: 'completed', completedAt: serverTimestamp(), updatedAt: serverTimestamp() }));
  assert.ok((await getDoc(target)).data().completedAt.toMillis() > first.toMillis());
});

test('FR-S20 legacy completed tasks keep unknown dates; new completed tasks need a timestamp', async () => {
  const target = doc(db('alice'), 'users/alice/tasks/legacy-summary');
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), target.path), { ...dataFor('tasks', 'alice'), status: 'completed' });
  });
  await assertSucceeds(updateDoc(target, { title: 'Legacy edit', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(target, { completedAt: serverTimestamp(), updatedAt: serverTimestamp() }));
  await assertFails(setDoc(doc(db('alice'), 'users/alice/tasks/undated-new'), {
    ...dataFor('tasks', 'alice', { create: true }), status: 'completed' }));
  await assertFails(setDoc(doc(db('alice'), 'users/alice/tasks/backdated-new'), {
    ...dataFor('tasks', 'alice', { create: true }), status: 'completed', completedAt: Timestamp.fromMillis(0) }));
});

for (const count of [0, 1, 2, 3, 4, 5, 6, 7, 8]) {
  test(`FR-P02 accepts ${count} checklist items`, async () => {
    await assertSucceeds(setDoc(doc(db('alice'), `users/alice/tasks/size-${count}`), {
      ...dataFor('tasks', 'alice', { create: true }), mode: 'personal', courseId: null,
      checklist: checklistFor(Object.fromEntries(Array.from({ length: count }, (_, index) => [`item-${index}`, { title: 'Step', completed: false }]))),
    }));
  });
}

test('FR-P02 checklists are owner-scoped Personal-only, bounded and strictly validated', async () => {
  const own = doc(db('alice'), 'users/alice/tasks/checklist');
  const steps = Object.fromEntries(Array.from({ length: 8 }, (_, index) => [`step-${index}`, { title: `Step ${index}`, completed: false }]));
  const base = { ...dataFor('tasks', 'alice', { create: true }), mode: 'personal', courseId: null, dueAt: null,
    dueDate: '2026-12-04', checklist: checklistFor(steps) };
  await assertSucceeds(setDoc(own, base));
  const patch = { checklist: checklistFor({ ...steps, 'step-0': { ...steps['step-0'], completed: true } }), updatedAt: serverTimestamp() };
  await assertFails(updateDoc(doc(db('bob'), 'users/alice/tasks/checklist'), patch));
  await assertFails(updateDoc(doc(db(null), 'users/alice/tasks/checklist'), patch));
  await assertSucceeds(updateDoc(own, patch));
  assert.equal((await getDoc(own)).data().checklist.items['step-0'].completed, true);
  for (const invalid of [null, 'bad', [], checklistFor({ ...steps, overflow: { title: 'Step', completed: false } }),
    checklistFor({ a: { title: ' ', completed: false } }), checklistFor({ a: { title: '\u00a0', completed: false } }), checklistFor({ a: { title: 'x'.repeat(161), completed: false } }),
    checklistFor({ a: { title: 'A', completed: 'yes' } }), checklistFor({ 'a,b': { title: 'A', completed: false } }), checklistFor({ 'bad/id': { title: 'A', completed: false } }),
    checklistFor({ a: { title: 'A', completed: false, extra: true } }),
    checklistFor(steps, ['step-0', 'step-0']), checklistFor(steps, ['missing']),
    checklistFor({ a: { title: 'A' } }), { items: {}, order: [], extra: true }]) {
    await assertFails(updateDoc(own, { checklist: invalid, updatedAt: serverTimestamp() }));
  }
  await assertSucceeds(updateDoc(own, { checklist: checklistFor({}), updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(own, { checklist: deleteField(), updatedAt: serverTimestamp() }));
  await assertFails(setDoc(doc(db('alice'), 'users/alice/tasks/campus-checklist'), { ...base, mode: 'campus' }));
});

test('FR-P02 eight steps coexist with maximum tags and scheduled dated task fields', async () => {
  const maxCount = 8;
  const items = Object.fromEntries(Array.from({ length: maxCount }, (_, index) => [`item-${index}`, { title: 'x'.repeat(160), completed: false }]));
  await assertSucceeds(setDoc(doc(db('alice'), 'users/alice/tasks/full-checklist'), {
    ...dataFor('tasks', 'alice', { create: true }), mode: 'personal', courseId: null,
    tags: Array.from({ length: 10 }, (_, index) => `tag-${index}`),
    checklist: checklistFor(items), dueAt: null, dueDate: '2000-02-29', category: 'x'.repeat(80),
    startsAt: Timestamp.fromDate(new Date('2026-12-04T08:00:00Z')),
    endsAt: Timestamp.fromDate(new Date('2026-12-04T09:00:00Z')),
  }));
  await assertSucceeds(updateDoc(doc(db('alice'), 'users/alice/tasks/full-checklist'), { status: 'completed', completedAt: serverTimestamp(), updatedAt: serverTimestamp() }));
  // Exercise every completion branch at the maximum task size as well.
  await assertSucceeds(updateDoc(doc(db('alice'), 'users/alice/tasks/full-checklist'), { title: 'Renamed full task', updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(doc(db('alice'), 'users/alice/tasks/full-checklist'), { status: 'completed', updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(doc(db('alice'), 'users/alice/tasks/full-checklist'), { status: 'inProgress', completedAt: null, updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(doc(db('alice'), 'users/alice/tasks/full-checklist'), { status: 'completed', completedAt: serverTimestamp(), updatedAt: serverTimestamp() }));
});

test('FR-S17 profile edits preserve owner identity and enforce name and preference validation', async () => {
  const own = doc(db('alice'), 'users/alice');
  const patch = { displayName: 'آية Smith', theme: 'dark', notificationsEnabled: true, updatedAt: serverTimestamp() };
  await assertFails(updateDoc(doc(db('bob'), 'users/alice'), patch));
  await assertFails(updateDoc(doc(db(null), 'users/alice'), patch));
  await assertSucceeds(updateDoc(own, patch));
  const saved = (await getDoc(own)).data();
  assert.equal(saved.displayName, 'آية Smith');
  assert.equal(saved.ownerId, 'alice');
  for (const invalid of [{ displayName: '' }, { displayName: '   ' }, { displayName: 'x'.repeat(81) },
    { ownerId: 'bob' }, { notificationsEnabled: 'true' }, { theme: 'custom' }]) {
    await assertFails(updateDoc(own, { ...invalid, updatedAt: serverTimestamp() }));
  }
  await assertSucceeds(updateDoc(own, { displayName: 'x'.repeat(80), theme: 'system', notificationsEnabled: false, updatedAt: serverTimestamp() }));
  assert.equal((await getDoc(doc(db('bob'), 'users/bob'))).data().displayName, dataFor('users', 'bob').displayName);
});

test('restored preferences are owner-only and enforce modes, enums and focus ranges', async () => {
  const own = doc(db('alice'), 'users/alice');
  const focus = { sessionMinutes: 45, shortBreakMinutes: 7, longBreakMinutes: 20,
    sessionsBeforeLongBreak: 3, autoStartBreaks: true, autoStartSessions: true, soundEnabled: false };
  const patch = { lastMode: 'personal', theme: 'dark', timeZone: 'Africa/Cairo', notificationsEnabled: true,
    focusSettings: focus, updatedAt: serverTimestamp() };
  await assertFails(updateDoc(doc(db('bob'), 'users/alice'), patch));
  await assertFails(updateDoc(doc(db(null), 'users/alice'), patch));
  await assertSucceeds(updateDoc(own, patch));
  const restored = (await getDoc(own)).data();
  assert.equal(restored.lastMode, 'personal'); assert.deepEqual(restored.focusSettings, focus);
  for (const invalid of [{ lastMode: 'both' }, { theme: 'rainbow' }, { timeZone: 'Not/AZone' },
    { focusSettings: { ...focus, sessionMinutes: 0 } }, { focusSettings: { ...focus, longBreakMinutes: 61 } },
    { focusSettings: { ...focus, autoStartBreaks: 'true' } }, { focusSettings: { ...focus, unknown: true } }]) {
    await assertFails(updateDoc(own, { ...invalid, updatedAt: serverTimestamp() }));
  }
  assert.equal((await getDoc(doc(db('bob'), 'users/bob'))).data().lastMode, undefined);
});

test('default mode selection is owner-scoped, single-valued and cannot become incomplete again', async () => {
  const own = doc(db('alice'), 'users/alice');
  for (const invalid of ['both', null, ['campus', 'personal']]) {
    await assertFails(updateDoc(own, { defaultMode: invalid, defaultModeSelected: true, updatedAt: serverTimestamp() }));
  }
  await assertFails(updateDoc(own, { defaultModeSelected: 'true', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(db('bob'), 'users/alice'), { defaultMode: 'personal', defaultModeSelected: true, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(db(null), 'users/alice'), { defaultMode: 'personal', defaultModeSelected: true, updatedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(own, { defaultMode: 'personal', defaultModeSelected: true, updatedAt: serverTimestamp() }));
  assert.equal((await getDoc(own)).data().defaultMode, 'personal');
  assert.equal((await getDoc(doc(db('bob'), 'users/bob'))).data().defaultMode, dataFor('users', 'bob').defaultMode);
  await assertFails(updateDoc(own, { defaultModeSelected: false, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(own, { defaultModeSelected: deleteField(), updatedAt: serverTimestamp() }));
});

test('FR-P12 Personal deadlines have one completion per repeat date', async () => {
  const target = doc(db('alice'), 'users/alice/tasks/repeated');
  const repeat = {frequency: 'daily', start: '2028-02-29', completed: []};
  const task = {...dataFor('tasks', 'alice', {create: true}), mode: 'personal',
    dueAt: null, dueDate: repeat.start, courseId: null, repeat};
  for (const patch of [{mode: 'campus'}, {dueDate: null}, {repeat: null},
    {repeat: {...repeat, frequency: 'monthly'}}, {repeat: {...repeat, start:'2027-02-29'}},
    {repeat: {...repeat, completed:['2028-03-01']}}]) {
    await assertFails(setDoc(target, {...task, ...patch}));
  }
  await assertSucceeds(setDoc(target, task));
  const finish = (dueDate, completed) => updateDoc(target, {dueDate, status:'completed',
    repeat: {...repeat, completed}, updatedAt: serverTimestamp(), completedAt: serverTimestamp()});
  await assertSucceeds(finish(repeat.start, [repeat.start]));
  await assertFails(finish('2028-03-01', [repeat.start, repeat.start, '2028-03-01']));
  await assertFails(finish('2028-03-01', ['2028-03-01']));
  await assertSucceeds(finish('2028-03-01', [repeat.start, '2028-03-01']));
  await assertSucceeds(updateDoc(target, {repeat: {...repeat, frequency: 'weekly'},
    dueDate: repeat.start, status:'toDo', completedAt:null, updatedAt:serverTimestamp()}));
  await assertSucceeds(updateDoc(target, {repeat:deleteField(),updatedAt:serverTimestamp()}));
});

test('FR-P11 routines require a valid Personal template, date and ordered steps', async () => {
  const target = doc(db('alice'), 'users/alice/routines/new');
  const draft = dataFor('routines', 'alice', {create: true});
  for (const patch of [
    {mode: 'campus'}, {title: ' '}, {type: 'afternoon'}, {progressDate: '2026-02-29'},
    {steps: {order: [], items: {}}},
    {steps: {...draft.steps, order: ['missing']}},
    {steps: {order: ['water'], items: {water: {title: 'Drink', completed: 1}}}},
  ]) {
    await assertFails(setDoc(target, {...draft, ...patch}));
  }
  await assertSucceeds(setDoc(target, {...draft, type: 'evening'}));
  await assertSucceeds(updateDoc(target, {
    type: 'custom', 'steps.items.water.completed': true, updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(target, {type: 'weekly', updatedAt: serverTimestamp()}));
});

test('FR-P15 quick notes are independent or link to an active Personal task of this owner', async () => {
  const alice = db('alice');
  const note = doc(alice, 'users/alice/quickNotes/new');
  const draft = dataFor('quickNotes', 'alice', {create: true});
  await assertSucceeds(setDoc(doc(db('bob'), 'users/bob/tasks/foreign'),
    {...dataFor('tasks', 'bob', {create: true}), mode: 'personal', courseId: null}));
  for (const patch of [{body: '  \n '}, {body: 'x'.repeat(10001)}, {mode: 'campus'},
    {taskId: 'task-1'}, {taskId: 'foreign'}, {taskId: 'bad/id'}, {taskId: ''}, {taskId: 'missing'}]) {
    await assertFails(setDoc(note, {...draft, ...patch}));
  }
  await assertSucceeds(setDoc(note, {...draft, taskId: 'personal-task'}));
  const task = doc(alice, 'users/alice/tasks/personal-task');
  await assertSucceeds(updateDoc(task, {archived: true, updatedAt: serverTimestamp()}));
  assert.equal((await getDoc(note)).data().body, draft.body);
  await assertFails(setDoc(doc(alice, 'users/alice/quickNotes/late'), {...draft, taskId: 'personal-task'}));
  await assertSucceeds(updateDoc(note, {taskId: null, updatedAt: serverTimestamp()}));
  await assertSucceeds(setDoc(doc(alice, 'users/alice/quickNotes/standalone'), draft));
});

test('FR-P10 projects and task membership require an active Personal project owned by the caller', async () => {
  const alice = db('alice');
  const project = doc(alice, 'users/alice/projects/second');
  const draft = dataFor('projects', 'alice', {create: true});
  for (const patch of [{mode: 'campus'}, {title: '  '}, {title: 'x'.repeat(161)}, {tasks: ['t']}]) {
    await assertFails(setDoc(project, {...draft, ...patch}));
  }
  await assertSucceeds(setDoc(project, draft));
  const details = {group: 'Study', description: 'Review notes', symbol: 2,
    startDate: '2026-12-01', endDate: '2026-12-31', updatedAt: serverTimestamp()};
  await assertSucceeds(updateDoc(project, details));
  for (const invalid of [{group: ''}, {symbol: 5}, {description: 'a'.repeat(10001)},
    {startDate: '2026-02-29'}, {endDate: '2026-11-30'}]) {
    await assertFails(updateDoc(project, {...details, ...invalid}));
  }
  await assertSucceeds(setDoc(doc(db('bob'), 'users/bob/projects/foreign'),
    dataFor('projects', 'bob', {create: true})));
  const task = doc(alice, 'users/alice/tasks/personal-task');
  const assign = projectId => updateDoc(task, {projectId, updatedAt: serverTimestamp()});
  for (const invalid of [null, '', 'missing', 'foreign', 'bad/id']) await assertFails(assign(invalid));
  await assertFails(updateDoc(doc(alice, 'users/alice/tasks/task-1'),
    {projectId: 'second', updatedAt: serverTimestamp()}));
  await assertSucceeds(assign('project-1'));
  await assertSucceeds(assign('second'));
  await assertSucceeds(updateDoc(project, {archived: true, updatedAt: serverTimestamp()}));
  await assertSucceeds(updateDoc(task, {title: 'Still editable', updatedAt: serverTimestamp()}));
  await assertSucceeds(assign(deleteField()));
  await assertFails(assign('second'));
  assert.equal((await getDoc(task)).data().projectId, undefined);
});

test('FR-P10 project links coexist with full checklists, tags and completion stamps', async () => {
  const task = doc(db('alice'), 'users/alice/tasks/full-project');
  const items = Object.fromEntries(Array.from({length: 8}, (_, i) => ['m' + i, {title: 'Step', completed: true}]));
  await assertSucceeds(setDoc(task, {
    ...dataFor('tasks', 'alice', {create: true}), mode: 'personal', courseId: null, projectId: 'project-1',
    dueAt: null, dueDate: '2000-02-29', tags: Array.from({length: 10}, (_, i) => 'tag, number ' + i),
    checklist: checklistFor(items), category: 'Home',
    startsAt: Timestamp.fromMillis(1000), endsAt: Timestamp.fromMillis(2000),
  }));
  await assertSucceeds(updateDoc(task, {status: 'completed', completedAt: serverTimestamp(), updatedAt: serverTimestamp()}));
  await assertSucceeds(updateDoc(task, {title: 'Renamed', updatedAt: serverTimestamp()}));
  await assertSucceeds(updateDoc(task, {repeat: {frequency:'weekly',start:'2000-02-29',completed:['2000-02-29']},
    updatedAt:serverTimestamp()}));
});

test('FR-P08 goals require Personal dates and well-formed, owned milestones', async () => {
  const target = doc(db('alice'), 'users/alice/goals/new-goal');
  const goal = dataFor('goals', 'alice', {create: true});
  const step = {title: 'Choose a book', completed: false};
  const milestones = value => ({order: ['a'], items: {a: value}});
  for (const invalid of [
    {mode: 'campus'}, {title: ' '}, {description: ''}, {targetDate: '2026-02-29'},
    {milestones: milestones({title: 'Choose a book'})},
    {milestones: milestones({...step, completed: 0})},
    {milestones: milestones({...step, goalId: 'another'})},
    {milestones: milestones({...step, title: '  '})},
    {milestones: {order: ['a', 'a'], items: {a: step, b: step}}},
    {milestones: {order: ['b'], items: {a: step}}},
  ]) await assertFails(setDoc(target, {...goal, ...invalid}));
  await assertSucceeds(setDoc(target, {...goal, milestones: {order: [], items: {}}}));
  const order = Array.from({length: 8}, (_, i) => 'step-' + i);
  const items = Object.fromEntries(order.map(id => [id, step]));
  await assertSucceeds(updateDoc(target, {
    updatedAt: serverTimestamp(), targetDate: '2028-02-29', milestones: {order, items},
  }));
  await assertSucceeds(updateDoc(target, {
    updatedAt: serverTimestamp(), 'milestones.items.step-0.completed': true,
  }));
  await assertFails(updateDoc(target, {
    updatedAt: serverTimestamp(), milestones: {order: [...order, 'x'], items: {...items, x: step}},
  }));
});

for (const kind of kinds) {
  test(`${kind}: owner can get, create, update and archive; hard deletion stays denied`, async () => {
    const client = db('alice');
    const existing = doc(client, pathFor(kind, 'alice'));
    assert.equal((await assertSucceeds(getDoc(existing))).data().ownerId, 'alice');
    if (kind !== 'users') {
      const result = await assertSucceeds(getDocs(query(collection(client, `users/alice/${kind}`),
        where('mode', '==', dataFor(kind, 'alice').mode))));
      assert.ok(result.size > 0);
      assert.ok(result.docs.every((snapshot) => snapshot.data().ownerId === 'alice'));
      await assertSucceeds(updateDoc(existing, { archived: true, updatedAt: serverTimestamp() }));
    } else {
      await assertSucceeds(updateDoc(existing, { displayName: 'Owner edit', updatedAt: serverTimestamp() }));
    }
    await assertFails(deleteDoc(existing));
    const fresh = doc(client, await freshTarget(kind, 'alice'));
    await assertSucceeds(setDoc(fresh, dataFor(kind, 'alice', { create: true })));
    assert.equal((await getDoc(fresh)).data().ownerId, 'alice');
  });

  for (const [actor, target] of [['alice', 'bob'], ['bob', 'alice']]) {
    test(`${kind}: ${actor} cannot access ${target}'s records or create under their path`, async () => {
      const client = db(actor);
      const existing = doc(client, pathFor(kind, target));
      await assertFails(getDoc(existing));
      if (kind !== 'users') {
        await assertFails(getDocs(collection(client, `users/${target}/${kind}`)));
        // Rules cannot be bypassed by adding a filter that would return no rows.
        await assertFails(getDocs(query(collection(client, `users/${target}/${kind}`), where('ownerId', '==', actor))));
      }
      await assertFails(updateDoc(existing, { updatedAt: serverTimestamp() }));
      await assertFails(setDoc(existing, { ...dataFor(kind, target), updatedAt: serverTimestamp() }));
      await assertFails(deleteDoc(existing));
      const path = await freshTarget(kind, target);
      await assertFails(setDoc(doc(client, path), dataFor(kind, target, { create: true })));
      await assertFails(setDoc(doc(client, path), dataFor(kind, actor, { create: true })));
      assert.equal((await getDoc(doc(db(target), path))).exists(), false);
    });
  }

  test(`${kind}: unauthenticated get, list, create, update, overwrite and delete are denied`, async () => {
    const client = db(null);
    const existing = doc(client, pathFor(kind, 'alice'));
    await assertFails(getDoc(existing));
    await assertFails(getDocs(collection(client, kind === 'users' ? 'users' : `users/alice/${kind}`)));
    await assertFails(updateDoc(existing, { updatedAt: serverTimestamp() }));
    await assertFails(setDoc(existing, { ...dataFor(kind, 'alice'), updatedAt: serverTimestamp() }));
    await assertFails(deleteDoc(existing));
    const path = await freshTarget(kind, 'alice');
    await assertFails(setDoc(doc(client, path), dataFor(kind, 'alice', { create: true })));
  });

  test(`${kind}: path owner cannot be spoofed, transferred or removed`, async () => {
    const client = db('alice');
    const existing = doc(client, pathFor(kind, 'alice'));
    for (const ownerId of ['bob', deleteField()]) {
      await assertFails(updateDoc(existing, { ownerId, updatedAt: serverTimestamp() }));
    }
    const path = await freshTarget(kind, 'alice');
    await assertFails(setDoc(doc(client, path), dataFor(kind, 'bob', { create: true })));
  });
}

// Use past scheduled dates so an otherwise valid completion is never denied
// just because of the emulator's local date. Metadata is server-published.
async function nestedFixtures(uid) {
  const habit = pathFor('habits', uid);
  const course = pathFor('courses', uid);
  const completions = habit + '/completions';
  const materials = course + '/materials';
  const completion = (date) => ({
    schemaVersion: 1, ownerId: uid, mode: 'personal', habitId: habit.split('/').at(-1),
    date, timeZone: dataFor('habits', uid).timeZone, completed: true,
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  });
  const file = {
    ownerId: uid, courseId: course.split('/').at(-1), mode: 'campus', name: 'sample.pdf',
    type: 'application/pdf', size: 20, key: '00000000-0000-0000-0000-000000000001',
    sha256: '0'.repeat(64), createdAt: serverTimestamp(),
  };
  await environment.withSecurityRulesDisabled(async context => {
    const client = context.firestore();
    const batch = writeBatch(client);
    batch.update(doc(client, habit), { startDate: '2024-01-01', weekdays: [1, 3] });
    batch.set(doc(client, completions, '2024-01-01'), completion('2024-01-01'));
    batch.set(doc(client, materials, 'a'.repeat(20)), file);
    await batch.commit();
  });
  return [
    { path: completions, existing: '2024-01-01', fresh: '2024-01-03',
      create: completion('2024-01-03'), edit: { completed: false, updatedAt: serverTimestamp() } },
    { path: materials, existing: 'a'.repeat(20), fresh: 'b'.repeat(20),
      create: file, edit: { name: 'changed.pdf' } },
  ];
}

async function denyNestedAccess(client, fixture) {
  const { path, existing, fresh, create, edit } = fixture;
  const ref = doc(client, path, existing);
  await assertFails(getDoc(ref));
  await assertFails(getDocs(collection(client, path)));
  await assertFails(getDocs(query(collection(client, path), where('ownerId', '==', create.ownerId))));
  await assertFails(setDoc(doc(client, path, fresh), create));
  await assertFails(updateDoc(ref, edit));
  await assertFails(setDoc(ref, edit, { merge: true }));
  await assertFails(deleteDoc(ref));
}

for (const [target, other] of [['alice', 'bob'], ['bob', 'alice']]) {
  test(`completions and materials: ${target} alone can read, with writes limited by type`, async () => {
    const owner = db(target);
    const stranger = db(other);
    const outsiders = [stranger, db(null)];
    const fixtures = await nestedFixtures(target);
    for (const fixture of fixtures) {
      const { path, existing, fresh, create, edit } = fixture;
      for (const client of outsiders) await denyNestedAccess(client, fixture);
      const ref = doc(owner, path, existing);
      const saved = (await assertSucceeds(getDoc(ref))).data();
      assert.equal(saved.ownerId, target);
      assert.equal((await assertSucceeds(getDocs(collection(owner, path)))).size, 1);
      await assertFails(deleteDoc(ref));
      for (const client of outsiders) {
        await assertFails(setDoc(doc(client, path, existing), { ...saved, ...edit }));
      }
      const next = doc(owner, path, fresh);
      await assertFails(setDoc(doc(stranger, path, fresh), { ...create, ownerId: other }));
      if (path.endsWith('/completions')) {
        await assertFails(setDoc(next, { ...create, ownerId: other }));
        await assertFails(updateDoc(ref, { ...edit, ownerId: other }));
        await assertSucceeds(setDoc(next, create));
        await assertSucceeds(updateDoc(ref, edit));
      } else {
        await assertFails(setDoc(next, create));
        await assertFails(updateDoc(ref, edit));
        await assertFails(setDoc(ref, create));
        await assertSucceeds(updateDoc(doc(owner, pathFor('courses', target)),
          { archived: true, updatedAt: serverTimestamp() }));
        await assertFails(getDoc(ref));
        await assertFails(getDocs(collection(owner, path)));
      }
    }
  });
}

test('deletion locks populated nested collections through the removed state', async () => {
  const owner = deletionClient('alice');
  const fixtures = await nestedFixtures('alice');
  const path = 'accountDeletions/alice';
  await assertSucceeds(setDoc(doc(owner, path), deletionRequest()));
  for (const fixture of fixtures) await denyNestedAccess(owner, fixture);
  await environment.withSecurityRulesDisabled(async context => {
    await setDoc(doc(context.firestore(), path), { status: 'removed', retireAfter: serverTimestamp() });
  });
  assert.equal((await getDoc(doc(owner, path))).data().status, 'removed');
  for (const fixture of fixtures) await denyNestedAccess(owner, fixture);
  const profile = await freshTarget('users', 'alice');
  await assertFails(setDoc(doc(owner, profile), dataFor('users', 'alice', { create: true })));
  await assertFails(setDoc(doc(owner, 'users/alice/tasks/new'), dataFor('tasks', 'alice', { create: true })));
});

test('focus receipts preserve elapsed time and links when archived', async () => {
  const receipt = doc(db('alice'), pathFor('focusSessions', 'alice'));
  const saved = (await getDoc(receipt)).data();
  for (const patch of [{ durationSeconds: 1 }, { taskId: null },
    { endedAt: Timestamp.fromMillis(saved.endedAt.toMillis() + 1000) }]) {
    await assertFails(updateDoc(receipt, { ...patch, archived: true, updatedAt: serverTimestamp() }));
  }
  await assertSucceeds(updateDoc(receipt, { archived: true, updatedAt: serverTimestamp() }));
});

test('profiles cannot be listed, even with an own-UID filter', async () => {
  for (const uid of ['alice', 'bob', null]) {
    await assertFails(getDocs(collection(db(uid), 'users')));
    await assertFails(getDocs(query(collection(db(uid), 'users'), where(documentId(), '==', 'alice'))));
  }
  await assertSucceeds(getDoc(doc(db('alice'), 'users/alice')));
});

test('collection-group queries cannot enumerate owners, even with an ownerId filter', async () => {
  for (const kind of [...kinds, 'completions', 'materials', 'accountDeletions']) {
    await assertFails(getDocs(collectionGroup(db('alice'), kind)));
    await assertFails(getDocs(query(collectionGroup(db('alice'), kind), where('ownerId', '==', 'alice'))));
  }
});

test('unknown, root-level and nested collections default to deny', async () => {
  for (const path of ['tasks/root', 'users/alice/unknown/x', 'users/alice/habitEntries/x',
    'users/alice/tasks/task-1/comments/x', 'users/alice/calendarEvents/event-1/tokens/x']) {
    await assertFails(getDoc(doc(db('alice'), path)));
    await assertFails(setDoc(doc(db('alice'), path), dataFor('tasks', 'alice', { create: true })));
  }
});

test('custom admin claims do not bypass private owner paths', async () => {
  const client = environment.authenticatedContext('alice', { admin: true, role: 'admin' }).firestore();
  await assertFails(getDoc(doc(client, 'users/bob/tasks/task-1')));
  await assertFails(setDoc(doc(client, 'users/bob/tasks/admin-write'), dataFor('tasks', 'bob', { create: true })));
});

test('a mixed-owner batch is rejected atomically', async () => {
  const client = db('alice');
  const own = doc(client, 'users/alice/tasks/task-1');
  const before = (await getDoc(own)).data().title;
  const batch = writeBatch(client);
  batch.update(own, { title: 'Must not commit', updatedAt: serverTimestamp() });
  batch.set(doc(client, 'users/bob/tasks/batch-foreign'), dataFor('tasks', 'bob', { create: true }));
  await assertFails(batch.commit());
  assert.equal((await getDoc(own)).data().title, before);
  assert.equal((await getDoc(doc(db('bob'), 'users/bob/tasks/batch-foreign'))).exists(), false);
});

test('transactions allow own writes but deny a foreign read without committing', async () => {
  const client = db('alice');
  const own = doc(client, 'users/alice/tasks/task-1');
  await assertSucceeds(runTransaction(client, async (transaction) => {
    await transaction.get(own);
    transaction.update(own, { title: 'Own transaction', updatedAt: serverTimestamp() });
  }));
  await assertFails(runTransaction(client, async (transaction) => {
    await transaction.get(doc(client, 'users/bob/tasks/task-1'));
    transaction.update(own, { title: 'Must not commit', updatedAt: serverTimestamp() });
  }));
  assert.equal((await getDoc(own)).data().title, 'Own transaction');
});

test('links remain same-owner and same-mode; atomic own parent creation works', async () => {
  const client = db('alice');
  const task = doc(client, 'users/alice/tasks/task-1');
  for (const courseId of ['bob-only', 'missing', 'users/bob/courses/course-1']) {
    await assertFails(updateDoc(task, { courseId, updatedAt: serverTimestamp() }));
  }
  await assertFails(updateDoc(doc(client, 'users/alice/focusSessions/focus-1'), {
    taskId: 'personal-task', updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(task, { mode: 'personal', courseId: null, updatedAt: serverTimestamp() }));
  const batch = writeBatch(client);
  batch.set(doc(client, 'users/alice/courses/new-parent'), dataFor('courses', 'alice', { create: true }));
  batch.set(doc(client, 'users/alice/tasks/new-child'), {
    ...dataFor('tasks', 'alice', { create: true }), courseId: 'new-parent',
  });
  await assertSucceeds(batch.commit());
});

test('FR-C05 creates require an own active course; archive preserves existing assignment updates', async () => {
  const client = db('alice');
  const assignment = { ...dataFor('tasks', 'alice', { create: true }),
    title: 'Assignment report', dueAt: null, dueDate: '2027-01-01', status: 'inProgress', priority: 'high' };
  for (const [index, courseId] of ['bob-only', 'missing', 'users/bob/courses/course-1'].entries()) {
    const target = doc(client, `users/alice/tasks/rejected-${index}`);
    await assertFails(setDoc(target, { ...assignment, courseId }));
    assert.equal((await getDoc(target)).exists(), false);
  }
  await assertFails(setDoc(doc(client, 'users/alice/tasks/forged-owner'), { ...assignment, ownerId: 'bob' }));
  const target = doc(client, 'users/alice/tasks/new-assignment');
  await assertSucceeds(setDoc(target, assignment));
  assert.equal((await getDoc(target)).data().courseId, 'course-1');
  await assertSucceeds(updateDoc(doc(client, 'users/alice/courses/course-1'), { archived: true, updatedAt: serverTimestamp() }));
  await assertFails(setDoc(doc(client, 'users/alice/tasks/late-assignment'), assignment));
  await assertSucceeds(updateDoc(target, { status: 'completed', completedAt: serverTimestamp(), updatedAt: serverTimestamp() }));
});

test('audit fields and unknown privileged fields cannot be forged', async () => {
  for (const kind of kinds) {
    const existing = doc(db('alice'), pathFor(kind, 'alice'));
    for (const changes of [{ schemaVersion: 2 }, { isAdmin: true },
      { createdAt: Timestamp.fromMillis(0) }, { updatedAt: Timestamp.fromMillis(0) }]) {
      await assertFails(updateDoc(existing, { updatedAt: serverTimestamp(), ...changes }));
    }
  }
});
