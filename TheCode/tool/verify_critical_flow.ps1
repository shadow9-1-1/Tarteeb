param([ValidatePattern('^emulator-\d+$')][string]$Device = 'emulator-5554')
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# Only the local disposable project is eligible for destructive fixture reset.
if ($env:GCLOUD_PROJECT -ne 'demo-tarteeb' -or
    $env:FIREBASE_AUTH_EMULATOR_HOST -ne '127.0.0.1:9099' -or
    $env:FIRESTORE_EMULATOR_HOST -ne '127.0.0.1:8085') {
    throw 'Run through firebase emulators:exec --only auth,firestore --project demo-tarteeb.'
}
$taskAdb = Join-Path $env:LOCALAPPDATA 'Android/Sdk/platform-tools/adb.exe'
if (-not (Test-Path -LiteralPath $taskAdb)) { throw 'Android SDK adb was not found.' }
& $taskAdb -s $Device get-state
if ($LASTEXITCODE -ne 0) { throw 'Start the Android emulator first.' }
$taskBoot = & $taskAdb -s $Device shell getprop sys.boot_completed
if ($LASTEXITCODE -ne 0 -or "$taskBoot".Trim() -ne '1') {
    throw 'Wait for Android to finish booting.'
}
function Reset-TestBackend {
    Invoke-RestMethod -Method Delete -TimeoutSec 30 -Uri 'http://127.0.0.1:9099/emulator/v1/projects/demo-tarteeb/accounts' | Out-Null
    Invoke-RestMethod -Method Delete -TimeoutSec 30 -Uri 'http://127.0.0.1:8085/emulator/v1/projects/demo-tarteeb/databases/(default)/documents' | Out-Null
}

Push-Location (Join-Path $PSScriptRoot '..')
try {
    # pm clear resets native Auth and local preferences without depending on
    # Flutter's install behavior. Only touch the development test package.
    $taskPackage = & $taskAdb -s $Device shell pm list packages com.tarteeb.tarteeb.dev
    if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect development package.' }
    if ($taskPackage -contains 'package:com.tarteeb.tarteeb.dev') {
        & $taskAdb -s $Device shell pm clear com.tarteeb.tarteeb.dev
        if ($LASTEXITCODE -ne 0) { throw 'Cannot clear development app data.' }
    }
    Reset-TestBackend
    foreach ($phase in @('write', 'read', 'signed-out')) {
        Write-Host "Critical flow phase: $phase"
        & flutter test integration_test/critical_flow_test.dart --no-uninstall -d $Device --flavor development --dart-define-from-file=config/emulator.json "--dart-define=CRITICAL_FLOW_PHASE=$phase" --reporter expanded
        if ($LASTEXITCODE -ne 0) { throw "Critical flow phase failed: $phase" }
        & $taskAdb -s $Device shell am force-stop com.tarteeb.tarteeb.dev
        if ($LASTEXITCODE -ne 0) { throw 'Cannot stop the development app.' }
    }
} finally {
    try {
        & $taskAdb -s $Device shell am force-stop com.tarteeb.tarteeb.dev
        Reset-TestBackend
    } finally {
        Pop-Location
    }
}
