param([ValidatePattern('^emulator-\d+$')][string]$Device = 'emulator-5554')
$ErrorActionPreference = 'Stop'
$adb = Join-Path $env:LOCALAPPDATA 'Android/Sdk/platform-tools/adb.exe'
function Invoke-LayoutShell {
    & $adb -s $Device shell @args
    if ($LASTEXITCODE -ne 0) { throw "Android command failed: $args" }
}
if ((Invoke-LayoutShell getprop sys.boot_completed) -ne '1') {
    throw 'Start a disposable Android emulator and wait for boot.'
}
function Get-DisplayOverride([string]$Property) {
    $lines = Invoke-LayoutShell wm $Property
    foreach ($line in $lines) {
        if ($line -match '^Override \w+: ([\dx]+)') { return $Matches[1] }
    }
    return 'reset'
}

$size = Get-DisplayOverride size
$density = Get-DisplayOverride density
$scale = Invoke-LayoutShell settings get system font_scale
$night = Invoke-LayoutShell cmd uimode night
if ($night -notmatch 'Night mode: (yes|no|auto)$') {
    throw "Could not determine original night mode: $night"
}
$originalNight = $Matches[1]
Push-Location (Join-Path $PSScriptRoot '..')
try {
    Invoke-LayoutShell settings put system font_scale 2.0
    Invoke-LayoutShell cmd uimode night yes
    foreach ($display in @(
        @{ size = '640x1136'; density = 320; width = 320 },
        @{ size = '1200x1800'; density = 240; width = 800 }
    )) {
        Invoke-LayoutShell wm size $display.size
        Invoke-LayoutShell wm density $display.density
        Write-Host "Android $($display.width)dp, 200% font scale, dark theme"
        & flutter test --no-pub integration_test/accessibility_test.dart -d $Device --flavor development --dart-define-from-file=config/development.json "--dart-define=ANDROID_TEST_WIDTH=$($display.width)" --reporter expanded
        if ($LASTEXITCODE -ne 0) { throw "Accessibility checks failed at $($display.width)dp" }
    }
} finally {
    Pop-Location
    Invoke-LayoutShell wm size $size
    Invoke-LayoutShell wm density $density
    Invoke-LayoutShell cmd uimode night $originalNight
    if ($scale -eq 'null') {
        Invoke-LayoutShell settings delete system font_scale
    } else {
        Invoke-LayoutShell settings put system font_scale $scale
    }
}
