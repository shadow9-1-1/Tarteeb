param([ValidatePattern('^emulator-\d+$')][string]$Device = 'emulator-5554')
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$taskAdb = Join-Path $env:LOCALAPPDATA 'Android/Sdk/platform-tools/adb.exe'
if (-not (Test-Path -LiteralPath $taskAdb)) { throw 'Android SDK adb was not found.' }
function Invoke-TestAdb {
    & $taskAdb -s $Device @args
    if ($LASTEXITCODE -ne 0) { throw "adb failed: $args" }
}
$taskBoot = Invoke-TestAdb shell getprop sys.boot_completed
if ("$taskBoot".Trim() -ne '1') { throw 'Start the Android emulator and wait for boot.' }
$taskApi = [int](Invoke-TestAdb shell getprop ro.build.version.sdk)
if ($taskApi -lt 24) { throw 'The app requires Android API 24 or later.' }
$taskPackage = 'com.tarteeb.tarteeb.dev'
$taskPermission = 'android.permission.POST_NOTIFICATIONS'
Push-Location (Join-Path $PSScriptRoot '..')
try {
    # Install a Firebase-disabled development app first so permission can be set
    # before Flutter launches the native test; Flutter updates preserve this state.
    & flutter build apk --debug --flavor development --dart-define-from-file=config/development.json
    if ($LASTEXITCODE -ne 0) { throw 'Development APK build failed.' }
    Invoke-TestAdb install -r build/app/outputs/flutter-apk/app-development-debug.apk
    foreach ($taskState in @('denied', 'granted')) {
        Invoke-TestAdb shell am force-stop $taskPackage
        Invoke-TestAdb shell pm clear $taskPackage
        if ($taskApi -ge 33) {
            Invoke-TestAdb shell pm clear-permission-flags $taskPackage $taskPermission user-set user-fixed
            if ($taskState -eq 'denied') {
                Invoke-TestAdb shell pm revoke $taskPackage $taskPermission
                # Persist denial without a system dialog blocking automated tests.
                Invoke-TestAdb shell pm set-permission-flags $taskPackage $taskPermission user-set user-fixed
            } else {
                Invoke-TestAdb shell pm grant $taskPackage $taskPermission
            }
        } else {
            $taskOperation = if ($taskState -eq 'denied') { 'ignore' } else { 'allow' }
            Invoke-TestAdb shell appops set $taskPackage POST_NOTIFICATION $taskOperation
        }
        Write-Host "Android API $taskApi notification permission: $taskState"
        & flutter test integration_test/notification_lifecycle_test.dart --no-uninstall -d $Device --flavor development --dart-define-from-file=config/development.json "--dart-define=REMINDER_PERMISSION=$taskState" --reporter expanded
        if ($LASTEXITCODE -ne 0) { throw "Notification tests failed: $taskState" }
    }
} finally {
    try {
        Invoke-TestAdb shell am force-stop $taskPackage
        # Clear fixture journals and alarms, leaving the development app clean.
        Invoke-TestAdb shell pm clear $taskPackage
        if ($taskApi -lt 33) {
            Invoke-TestAdb shell appops set $taskPackage POST_NOTIFICATION default
        }
    } finally { Pop-Location }
}
