const test = require('node:test');
const assert = require('node:assert/strict');
const { schedulePage, isSchedulePage, readList, calendarRows } = require('./tarteeb.cjs');

test('use the direct schedule destination and restrict the page to the university', () => {
  assert.equal(schedulePage, 'https://sisselfservice.zewailcity.edu.eg/PowerCampusSelfService/Registration/Schedule');
  const url = schedulePage;
  assert.equal(isSchedulePage(url), true);
  assert.equal(isSchedulePage(url + '/?period=2027'), true);
  assert.equal(isSchedulePage(url.toLowerCase() + '?v=2'), true);
  assert.equal(isSchedulePage(url.replace('https:', 'http:')), false);
  assert.equal(isSchedulePage(url.replace('.eg/', '.eg.example.org/')), false);
  assert.equal(isSchedulePage(url + '/other'), false);
  assert.equal(isSchedulePage(url.replace('Registration/Schedule', 'Home/LogIn')), false);
});

const list = [
  'My Schedule', 'Personal details', 'Session Main',
  'CS 402: Engineering, Systems and Design', 'Subtype: Laboratory | Section: 02',
  'Type: Course | Credit type: Credit', 'Duration: 1/30/2027 - 5/15/2027',
  '12:00 PM - 1:59 PM', 'Sunday, Monday', 'University, Block A , Room 012',
  'Private name', '0.00', 'Credits', 'REGISTERED',
  'CS 404: Project', 'Subtype: Lecture | Section: 01',
  'Type: Course | Credit type: Credit', 'Duration: 1/30/2027 - 5/15/2027',
  'No schedule', '1.00', 'Credits', 'REGISTERED', 'Registered: 2',
].join('\n');

test('visible List yields timed rows only and reports unscheduled sections', () => {
  const result = readList(list);
  assert.equal(result.untimed, 1);
  assert.equal(result.rows.length, 1);
  assert.equal(result.rows[0].eventId, 'CS 402');
  assert.equal(result.rows[0].eventSubType, 'Laboratory');
  assert.deepEqual(result.rows[0].schedules[0].scheduledStartTime, [12, 0]);
  assert.deepEqual(result.rows[0].schedules[0].scheduledEndTime, [13, 59]);
  assert.doesNotMatch(JSON.stringify(result), /Private|Personal|Project/);
});

test('reject an incomplete or malformed registration list', () => {
  for (const text of ['', list.replace('Registered: 2', 'Registered: 3'),
    list.replace('REGISTERED', 'WAITLIST'), list.replace('Sunday', 'Missing'),
    list.replace('1:59 PM', '1:59 AM'), list.replace('Room 012', 'Unknown')]) {
    assert.throws(() => readList(text));
  }
});

test('split multi-day schedules and never start before the term', () => {
  const section = { startDate: '01/30/2027', endDate: '05/15/2027', schedules: [{ scheduledDays: [0, 1, 1] }] };
  const rows = calendarRows([section]).data.schedule[0].sections[3];
  assert.deepEqual(rows.map(r => r.startDate), ['1/31/2027', '2/1/2027']);
  assert.deepEqual(rows.map(r => r.schedules[0].scheduledDays), [[0], [1]]);
  assert.equal(section.startDate, '01/30/2027');
  assert.throws(() => calendarRows([{ ...section, endDate: '02/30/2027' }]));
  assert.throws(() => calendarRows([{ ...section, endDate: '01/30/2027' }]));
  section.schedules[0].scheduledDays = [8];
  assert.throws(() => calendarRows([section]));
});
