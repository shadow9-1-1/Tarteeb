# Run Tarteeb on a connected Android device or start a local emulator.
param([string]$Device)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Get-TarteebAndroidTargets {
    $lines = & $adb devices
    if ($LASTEXITCODE -ne 0) { throw 'Could not list Android devices.' }
    foreach ($line in $lines) {
        if ($line -match '^(\S+)\s+device\s*$') { $Matches[1] }
    }
}

Push-Location -LiteralPath $PSScriptRoot
try {
    . "$PSScriptRoot\tool\production-firebase.ps1"
    $configPath = Get-TarteebProductionConfig
    $sdk = $env:ANDROID_HOME
    if (!$sdk) { $sdk = $env:ANDROID_SDK_ROOT }
    if (!$sdk) { $sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
    $adb = Join-Path $sdk 'platform-tools\adb.exe'
    $emulator = Join-Path $sdk 'emulator\emulator.exe'
    $package = 'com.tarteeb.tarteeb'
    $targets = @(Get-TarteebAndroidTargets)
    if ($Device) {
        if ($Device -cnotin $targets) {
            throw "Device $Device is unavailable. Check adb devices and authorize USB debugging on your phone."
        }
    } elseif ($targets.Count -eq 0) {
        if (!(Test-Path -LiteralPath $emulator)) {
            throw 'Connect an Android phone with USB debugging authorized or install the Android Emulator.'
        }
        $avds = @(& $emulator -list-avds | Where-Object { $_ -match '^[\w.-]+$' })
        if (!$avds.Count) { throw 'Connect an authorized phone or create an emulator in Android Studio Device Manager.' }
        $avd = $avds[0]
        if ('Medium_Phone_API_37.0' -in $avds) { $avd = 'Medium_Phone_API_37.0' }
        Write-Host "Starting Android emulator $avd"
        Start-Process -FilePath $emulator -ArgumentList @('-avd', $avd) -WindowStyle Normal
        $deadline = (Get-Date).AddMinutes(5)
        do {
            Start-Sleep -Seconds 2
            $Device = Get-TarteebAndroidTargets | Where-Object { $_ -match '^emulator-\d+$' } | Select-Object -First 1
        } until ($Device -or (Get-Date) -ge $deadline)
        if (!$Device) { throw "Emulator $avd did not connect to ADB within five minutes." }
    } else {
        $phones = @($targets | Where-Object { $_ -notmatch '^emulator-\d+$' })
        if ($phones.Count -gt 0) { $targets = $phones }
        if ($targets.Count -gt 1) {
            throw "Choose a device with .\run-android.ps1 -Device <id>. Available IDs: $($targets -join ', ')"
        }
        $Device = $targets[0]
    }

    Write-Host "Preparing Tarteeb on $Device with live Firebase project tarteeb-402-prod"
    $deadline = (Get-Date).AddMinutes(5)
    while ((& $adb -s $Device shell getprop sys.boot_completed) -ne '1') {
        if ((Get-Date) -ge $deadline) { throw "Android did not finish booting on $Device." }
        Start-Sleep -Seconds 2
    }

    # Match the existing install type. New phones use the same key as build-apk.ps1.
    $details = & $adb -s $Device shell dumpsys package $package
    if ($LASTEXITCODE -ne 0) { throw "Could not inspect installed apps on $Device." }
    $installed = $details -match '^\s*Package \[com\.tarteeb\.tarteeb\]'
    $debug = $details -match '\bDEBUGGABLE\b'
    if ($debug -or (!$installed -and $Device -match '^emulator-\d+$')) {
        & flutter.bat build apk --debug --flavor production "--dart-define-from-file=$configPath"
        if ($LASTEXITCODE -ne 0) { throw 'Flutter Android build failed.' }
        $apk = 'build/app/outputs/flutter-apk/app-production-debug.apk'
    } else {
        $apk = $null
        & "$PSScriptRoot\build-apk.ps1" -RunApk ([ref]$apk)
    }

    # A failed update must never cause an automatic uninstall or data wipe.
    & $adb -s $Device install -r -t $apk
    if ($LASTEXITCODE -ne 0) { throw "Android rejected the update on $Device. No app was uninstalled." }
    & $adb -s $Device shell am start -n "$package/.MainActivity"
    if ($LASTEXITCODE -ne 0) { throw "Could not launch Tarteeb on $Device." }
    Write-Host "Launched Tarteeb on $Device" -ForegroundColor Green
}
finally {
    Pop-Location
}
