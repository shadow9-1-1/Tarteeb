// Companion entry point for shadow9-1-1/SS-to-ical at 58ebf50.
// Copy beside scrap.js. Sign in only in the visible university browser.
const { createInterface } = require('node:readline/promises');
const { existsSync } = require('node:fs');

const origin = 'https://sisselfservice.zewailcity.edu.eg';
const schedulePage = origin + '/PowerCampusSelfService/Registration/Schedule';

function isSchedulePage(raw) {
  const url = new URL(raw);
  return url.origin === origin && !url.username && !url.password &&
    url.pathname.replace(/\/$/, '').toLowerCase() === new URL(schedulePage).pathname.toLowerCase();
}

// Runs inside My Schedule, so only scheduled fields leave the browser.
// Tests pass a synthetic English List view.
function readList(text = document.body.innerText) {
  const lines = text.split('\n').map(x => x.trim()).filter(Boolean);
  const count = lines.find(l => /^Registered: \d+$/.test(l));
  const days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
  const clock = /^(\d{1,2}):(\d\d) (AM|PM) - (\d{1,2}):(\d\d) (AM|PM)$/;
  const rows = [];
  let untimed = 0;
  let registered = 0;
  for (const [i, line] of lines.entries()) {
    if (!line.startsWith('Subtype:')) continue;
    const title = /^([^:]+): (.+)$/.exec(lines[i - 1]);
    const kind = /^Subtype: (.+?) \| Section:/.exec(line);
    const dates = /^Duration: (\d+\/\d+\/\d{4}) - (\d+\/\d+\/\d{4})$/.exec(lines[i + 2]);
    const end = lines.indexOf('REGISTERED', i);
    if (!title || !kind || !dates || end < 0 ||
        lines.slice(i + 1, end).some(l => l.startsWith('Subtype:'))) {
      throw new Error('Unexpected section.');
    }
    registered++;
    const slots = lines.slice(i + 3, end);
    if (slots[0] === 'No schedule') {
      untimed++;
      continue;
    }
    if (!clock.test(slots[0])) throw new Error('Missing meeting.');
    for (const [j, value] of slots.entries()) {
      const time = clock.exec(value);
      if (!time) continue;
      const toClock = k => {
        const h = Number(time[k]), m = Number(time[k + 1]);
        if (h < 1 || h > 12 || m > 59) throw new Error('Invalid class time.');
        return [h % 12 + (time[k + 2] === 'PM' ? 12 : 0), m];
      };
      const scheduledStartTime = toClock(1), scheduledEndTime = toClock(4);
      const minute = ([h, m]) => h * 60 + m;
      const scheduledDays = slots[j + 1].split(/,\s*/).map(day => days.indexOf(day));
      const location = slots[j + 2].split(/\s*,\s*/);
      if (minute(scheduledStartTime) >= minute(scheduledEndTime) ||
          scheduledDays.includes(-1) || location.length !== 3 || !/^Room /i.test(location[2])) {
        throw new Error('Unexpected meeting format.');
      }
      const [orgName, bldgName, roomId] = location;
      rows.push({
        eventId: title[1], eventName: title[2], eventSubType: kind[1],
        startDate: dates[1], endDate: dates[2],
        schedules: [{ scheduledDays, scheduledStartTime, scheduledEndTime, orgName, bldgName, roomId }],
      });
    }
  }
  if (!rows.length || count !== 'Registered: ' + registered) {
    throw new Error('Missing or incomplete schedule.');
  }
  return { rows, untimed };
}

function termDate(value) {
  const [month, date, year] = value.split('/').map(Number);
  const parsed = new Date(year, month - 1, date);
  if (parsed.getFullYear() !== year || parsed.getMonth() !== month - 1 ||
      parsed.getDate() !== date) throw new Error('Invalid term date.');
  return parsed;
}

// scrap.js uses only scheduledDays[0] and adjusts dates within the same
// week. Give it one independent row per day, starting on the first class.
function calendarRows(sections) {
  const rows = [];
  for (const section of sections) {
    const start = termDate(section.startDate);
    const end = termDate(section.endDate);
    for (const meeting of section.schedules) {
      if (!Array.isArray(meeting.scheduledDays) || !meeting.scheduledDays.length) {
        throw new Error('Missing class day.');
      }
      for (const day of new Set(meeting.scheduledDays)) {
        if (!Number.isInteger(day) || day < 0 || day > 6) {
          throw new Error('Invalid class day.');
        }
        const first = new Date(start);
        first.setDate(start.getDate() + (day - start.getDay() + 7) % 7);
        if (first > end) throw new Error('Class outside term.');
        rows.push({
          ...section,
          startDate: [first.getMonth() + 1, first.getDate(), first.getFullYear()].join('/'),
          schedules: [{ ...meeting, scheduledDays: [day] }],
        });
      }
    }
  }
  if (!rows.length) throw new Error('No weekly classes.');
  return { data: { schedule: [{ sections: [[], [], [], rows] }] } };
}

async function main() {
  if (existsSync('calendar.ics')) {
    console.error('Move the existing calendar.ics before exporting again.');
    process.exitCode = 1;
    return;
  }
  process.env.TZ = 'Africa/Cairo';
  const puppeteer = require('puppeteer');
  const { createCalendar } = require('./scrap');
  const browser = await puppeteer.launch({ headless: false });
  const input = createInterface({ input: process.stdin, output: process.stdout });
  try {
    const page = await browser.newPage();
    await page.goto(schedulePage, { waitUntil: 'domcontentloaded', timeout: 60000 });
    await input.question('Sign in on Self-Service. Choose the period, open List in English and wait for classes to load. Then press Enter here. ');
    if (!isSchedulePage(page.url())) throw new Error('Unexpected site.');
    const { rows, untimed } = await page.evaluate(readList);
    const data = calendarRows(rows);
    createCalendar(data);
    console.log('Created calendar.ics. Weekly classes:', data.data.schedule[0].sections[3].length);
    console.log('Skipped sections without a schedule:', untimed);
  } finally {
    input.close();
    await browser.close();
  }
}

module.exports = { schedulePage, isSchedulePage, readList, calendarRows };
if (require.main === module) {
  main().catch(() => {
    console.error('Export failed. Check the selected period in My Schedule. Use the English List with only registered weekly classes.');
    process.exitCode = 1;
  });
}
