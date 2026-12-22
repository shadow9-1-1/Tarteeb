param([ValidatePattern('^emulator-\d+$')][string]$Device = 'emulator-5554')
$ErrorActionPreference = 'Stop'
$adb = Join-Path $env:LOCALAPPDATA 'Android/Sdk/platform-tools/adb.exe'
function Invoke-FocusAdb {
    & $adb -s $Device @args
    if ($LASTEXITCODE -ne 0) { throw "adb failed: $args" }
}
if ((Invoke-FocusAdb shell getprop sys.boot_completed) -ne '1') {
    throw 'Start an Android emulator and wait for boot.'
}
Push-Location (Join-Path $PSScriptRoot '..')
try {
    $cycles = 0
    & flutter test integration_test/focus_resume_test.dart -d $Device --flavor development --dart-define-from-file=config/development.json --dart-define=FOCUS_ADB_TEST=true --reporter expanded | ForEach-Object {
        Write-Host $_
        if ($_ -match 'FOCUS_HOME_(SHORT|EXPIRY)') {
            $seconds = if ($Matches[1] -eq 'SHORT') { 3 } else { 60 }
            Invoke-FocusAdb shell input keyevent KEYCODE_HOME
            Start-Sleep -Seconds $seconds
            Invoke-FocusAdb shell am start -W -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n com.tarteeb.tarteeb.dev/com.tarteeb.tarteeb.MainActivity
            $cycles++
        }
    }
    if ($LASTEXITCODE -ne 0 -or $cycles -ne 2) { throw 'Android focus resume verification failed.' }
} finally {
    Pop-Location
}
