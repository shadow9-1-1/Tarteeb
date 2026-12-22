# FR-C18 · Zewail City schedule import

## Decision record before implementation

The selected integration is [SS-to-ical](https://github.com/shadow9-1-1/SS-to-ical/tree/58ebf508577940179241d40486aaff642cb894e7)
for Zewail City PowerCampus Self-Service. The project owner selected this
exporter after the initial review. It replaces the proposed hosted connector.
The SRS limits university access to authorized integrations. The file flow
requires only the student's own authorized schedule export. Compatibility
with an export format does not establish official university endorsement
or authenticate the origin of an unsigned calendar.

| Review | Decision |
| --- | --- |
| Provider and licensing | The repository's LICENSE is MIT, copyright 2023 Mark Samuel. Its package manifest says ISC. Read the output contract and implement the decoder independently. Use FlutterFire, timezone, crypto and url_launcher (BSD-3-Clause) and file_picker (MIT). Preserve notices. University access remains subject to institutional terms. |
| Permissions | Offer only Zewail City PowerCampus through SS-to-ical. Open the fixed HTTPS schedule page in the system browser and select one calendar using the system picker. No calendar, broad file or device permissions. No registration changes, grades or write access to the university. |
| Privacy | Tarteeb never collects a portal password, token or cookie. Parse locally, preview before saving and discard the raw file. Store only Campus course and weekly meeting fields in the signed-in owner's existing Firestore collections. Never upload the source calendar, calendar UID or unrelated events. |
| Feasible acceptance | Generate a synthetic calendar through the pinned exporter. Verify term, day, time, room and course grouping in preview, safe cancellation and atomic persistence. Verify repeated exports with regenerated UIDs, rejected unsupported formats, account isolation, mode switching and reload. Live post-login testing requires the student's own sign-in. |

## Export from Self-Service

Use only where permitted by the university. The [schedule page](https://sisselfservice.zewailcity.edu.eg/PowerCampusSelfService/Registration/Schedule)
redirected to the original repository's login URL in the public check.
Opening that schedule page lets PowerCampus decide how to route sign-in.
The public redirect alone does not establish what the private schedule
service returns. The [original script](https://github.com/shadow9-1-1/SS-to-ical/blob/58ebf508577940179241d40486aaff642cb894e7/index.js)
compares a complete response URL and uses a period label from 2022.
The signed-in page confirmed that the destination still works, including
the period picker and a List view with durations, times and locations.
Before updating the companion, we chose that visible List as the data
source. It avoids relying on an unverified private endpoint or capturing
network responses. Only registered weekly classes may be exported.
The helper must reject incomplete lists and report untimed sections.

If you already have a current SS-to-ical export, skip to the app steps.
Otherwise, use an authorized local checkout of the linked repository
with its dependencies installed. Copy [tarteeb.cjs](../tool/ss_to_ical/tarteeb.cjs)
beside its `scrap.js`. In the checkout run `node tarteeb.cjs`.
The companion uses the upstream calendar generator. It opens a visible
browser. Sign in on the university page and choose the intended period.
In My Schedule choose **List** in English. Leave cart and waitlist filters
off. Wait until the classes have loaded before pressing Enter in the
terminal. Sections marked “No schedule” have no weekly time and are
counted separately. Names of advisers and instructors are discarded.
The exporter writes `calendar.ics` in the current directory. If that file already exists,
move it first. Transfer the file privately to your Android device.

The companion does not ask for credentials in the terminal. It cannot
verify institutional permission or recover a period missing from the export.
Check against the portal before confirming. The upstream converter uses
the first scheduled day of each row and can adjust the initial date to
the start of that week. The companion splits days into separate rows and
calculates the first class on or after the start date before conversion.
Tarteeb cannot reconstruct occurrences missing from an older export.

## Import behavior

Open **Campus → Weekly timetable → Import schedule**. Enter a term,
choose the exported file, review the proposed dates, times and rooms, and
select **Confirm import**. **View first week** navigates to the first class.
The calendar has no term field, so use the same term spelling on repeat imports.

The decoder supports the SS-to-ical weekly format, floating Cairo class
times, UTC recurrence end dates, folded lines, escaped locations and lecture,
lab and tutorial types. It rejects unsupported calendars as a whole.
The local limits are 512 KiB, 12 courses and 80 weekly slots in one term.
These are application limits, independent of university policy.

Course IDs use normalized term and course code. Slot IDs also include
class kind, weekday and start minute. Calendar UIDs change on each export
and are ignored. The owner-scoped Firestore transaction checks all target
IDs before inserting missing records. Existing records retain their local
edits. Archived targets block the transaction. A moved slot creates a new
entry. Review and remove obsolete slots manually. This is a one-time import.
Ordinary Campus queries, conflict checks and export use the existing course
and meeting schemas, with no new rules or index deployment.

## Manual verification

1. Sign in to a development account. In Weekly timetable, dismiss the picker,
   submit a blank term and try an unrelated calendar. Check for no new records.
2. Select [the fictional fixture](../test/fixtures/ss_to_ical.ics) for Spring
   2027. Expect two courses and three classes. Cancel before saving, then
   repeat in Arabic and confirm. Check the Sunday, Monday and Wednesday
   entries in January 2027 with the display zone set to Africa/Cairo.
3. Change a room in Course details. Import the same file again. Check that
   the room remains edited and no duplicate classes appear. Repeat with
   connectivity disabled and retry after reconnecting.
4. Open Personal, switch back and restart the app. Check that only Campus
   displays the classes. Sign in to a second account and verify isolation.
5. For an authorized live smoke test, confirm the portal period, export it
   and compare each preview row with Self-Service before saving.

## Automated checks

Run from `TheCode` with Flutter and the Firebase CLI dependencies installed.

```powershell
node --test tool/ss_to_ical/tarteeb.test.cjs
flutter analyze --no-pub
flutter test --no-pub test/features/campus/schedule_import_test.dart test/features/campus/timetable_widget_test.dart
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-tarteeb "flutter test --no-pub integration_test/schedule_import_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
