# FR-C13 · GPA estimator

Open **Campus → GPA estimator** (`/campus/gpa`) while signed in. Each course
keeps its grade and credits under its existing document ID. The scale belongs
to the signed-in user's profile. The estimate uses all active Campus courses
across terms, including separate records that share a course code.

![GPA estimate with two sample courses](screenshots/gpa-estimate.png)

## Calculation

Multiply each grade's points by the course credits. Divide their sum by the
sum of included credits and display the result to two decimal places. An F
worth zero points still contributes its credits. Missing grades, labels outside
the current scale and missing or zero credits are excluded. If no eligible
credits remain, the screen prompts for input and skips division.

The default scale gives A+ and A 4 points, A− 3.7, B+ 3.3, B 3, B− 2.7,
C+ 2.3, C 2, C− 1.7, D+ 1.3, D 1, D− 0.7 and F 0. Configure 2–16 distinct
grades with 0–100 points each. The largest point value must be positive and
sets the displayed maximum. Labels are trimmed and uppercased. A scale change
recalculates the estimate without rewriting the course records.

## Manual verification

1. On a test account, create two Campus courses with the same code in
   different terms. Open the estimator and confirm the empty estimate.
2. Set A for the first course with 3 credits and B for the second with
   1 credit. Check **GPA estimate** shows **3.75 / 4** with 4 included
   credits. Confirm the edited credits also appear in Courses.
3. Open **Configure grading scale**. Try a duplicate label and a negative
   point value. Check that saving fails without losing your edits. Set A to
   5 and save. Expect **4.50 / 5**. Switch to Personal, confirm the estimator
   is absent, return to Campus and restart. Check the result is unchanged.
4. Rename A to HD and save. The A course should show its original label
   and an exclusion reason. Restore the 4.0 scale and save to include it again.
5. Try 31 credits and confirm validation. Set both courses to 0 credits.
   Expect a prompt without a numeric result. Give one course an F and
   3 credits to verify **0.00 / 4**. Clear it with **Ungraded**.
6. Sign in to a different account and verify no grades or custom scale carry
   over. Disconnect the development backend, refresh, reconnect and retry.

## Automated verification

The Android integration test passed with local Auth and Firestore emulators.
It used two CS402 records in different terms, verified 3.75 / 4 after saving
the first grade and 4.50 / 5 after editing the scale, and checked that the
estimate survived a mode switch and a fresh app mount. The screenshot above
uses separate sample courses rendered by a Flutter widget test.

Run from `TheCode` with local Firebase emulators and adjust the Android ID.

```sh
flutter analyze
flutter test test/features/campus/gpa_test.dart test/features/campus/gpa_widget_test.dart
npm --prefix test/firestore_rules test
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/gpa_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
