param([string]$Device = 'emulator-5554')
$ErrorActionPreference = 'Stop'
if (-not $env:FIREBASE_AUTH_EMULATOR_HOST -or -not $env:FIRESTORE_EMULATOR_HOST) {
    throw 'Run this script through firebase emulators:exec --only auth,firestore --project demo-tarteeb.'
}
$taskAdb = Join-Path $env:LOCALAPPDATA 'Android/Sdk/platform-tools/adb.exe'
if (-not (Test-Path -LiteralPath $taskAdb)) { throw 'Android SDK adb was not found.' }
$relaunchEmail = 'relaunch-' + [Guid]::NewGuid().ToString('N') + '@example.test'
# Retain application data: Flutter integration tests otherwise uninstall on exit.
& flutter test integration_test/settings_relaunch_test.dart --no-uninstall -d $Device --flavor development --dart-define-from-file=config/emulator.json --dart-define=RELAUNCH_PHASE=write "--dart-define=RELAUNCH_EMAIL=$relaunchEmail"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $taskAdb -s $Device shell am force-stop com.tarteeb.tarteeb.dev
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& flutter test integration_test/settings_relaunch_test.dart -d $Device --flavor development --dart-define-from-file=config/emulator.json --dart-define=RELAUNCH_PHASE=read "--dart-define=RELAUNCH_EMAIL=$relaunchEmail"
exit $LASTEXITCODE
