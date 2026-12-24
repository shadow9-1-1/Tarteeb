# Build the phone-testing APK with the production Android app and Firebase project.
# Run from PowerShell with .\build-apk.ps1. No device or Firebase CLI is needed.
param([ref]$RunApk)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

Push-Location -LiteralPath $PSScriptRoot
try {
    . "$PSScriptRoot\tool\production-firebase.ps1"
    $configPath = Get-TarteebProductionConfig
    $keyDir = Join-Path $env:LOCALAPPDATA 'Tarteeb\PhoneTestSigning'
    $keystore = Join-Path $keyDir 'tarteeb-phone.p12'
    $passwordFile = Join-Path $keyDir 'password.dpapi'
    $counter = Join-Path $keyDir 'last-build.txt'
    $downloads = Join-Path $env:USERPROFILE 'Downloads'
    $sdk = $env:ANDROID_HOME
    if (!$sdk) { $sdk = $env:ANDROID_SDK_ROOT }
    if (!$sdk) { $sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
    $tools = Join-Path $sdk 'build-tools\36.0.0'
    $signer = Join-Path $tools 'apksigner.bat'
    $aapt = Join-Path $tools 'aapt.exe'

    foreach ($file in @($keystore, $passwordFile, $signer, $aapt)) {
        if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing required file $file" }
    }
    $password = ConvertTo-SecureString (Get-Content -LiteralPath $passwordFile -Raw).Trim()

    # Keep Android updates monotonic even after flutter clean or moving the APK.
    $version = Select-String -Path 'pubspec.yaml' -Pattern '^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$'
    if (!$version) { throw 'Expected a version such as 0.1.0+1 in pubspec.yaml.' }
    $name = $version.Matches[0].Groups[1].Value
    $number = [int]$version.Matches[0].Groups[2].Value
    $metadata = 'build/app/outputs/apk/production/release/output-metadata.json'
    if (Test-Path -LiteralPath $metadata) {
        $last = (Get-Content -LiteralPath $metadata -Raw | ConvertFrom-Json).elements[0].versionCode
        $number = [Math]::Max($number, 1 + [int]$last)
    }
    if (Test-Path -LiteralPath $counter) {
        $number = [Math]::Max($number, 1 + [int](Get-Content -LiteralPath $counter -Raw))
    }
    $null = [IO.Directory]::CreateDirectory($downloads)
    foreach ($apk in Get-ChildItem -LiteralPath $downloads -File -Filter 'Tarteeb-*-build*.apk') {
        if ($apk.Name -match '^Tarteeb-.*-build(\d+)\.apk$') {
            $number = [Math]::Max($number, 1 + [int]$Matches[1])
        }
    }
    $destination = Join-Path $downloads "Tarteeb-$name-build$number.apk"
    Write-Host "Building Tarteeb $name ($number) with live Firebase project tarteeb-402-prod"
    & flutter.bat build apk --release --flavor production "--build-number=$number" "--dart-define-from-file=$configPath"
    if ($LASTEXITCODE -ne 0) { throw 'Flutter release build failed.' }

    $release = 'build/app/outputs/flutter-apk/app-production-release.apk'
    $staged = "build/Tarteeb-$name-build$number.apk"
    $manifest = & $aapt dump badging $release 2>$null
    if ($LASTEXITCODE -ne 0 -or $manifest -match '^application-debuggable' -or
        !($manifest -match "^package: name='com\.tarteeb\.tarteeb' versionCode='$number' ")) {
        throw 'Unexpected APK package, build number or debug status.'
    }
    # Only apksigner receives the password, through standard input.
    [Net.NetworkCredential]::new('', $password).Password |
        & $signer sign --ks $keystore --ks-key-alias tarteeb-phone-test --ks-pass stdin --v4-signing-enabled false --out $staged $release
    if ($LASTEXITCODE -ne 0) { throw 'APK signing failed.' }
    $signature = & $signer verify --verbose --print-certs $staged
    if ($LASTEXITCODE -ne 0) { throw 'APK signature verification failed.' }
    $signature | Select-String 'certificate SHA-256 digest|Verified using v[23] scheme'

    # The Android launcher can install directly from the build directory.
    if ($null -ne $RunApk) {
        $RunApk.Value = (Resolve-Path -LiteralPath $staged).Path
    } else {
        [IO.File]::Copy((Resolve-Path -LiteralPath $staged).Path, $destination, $false)
        Write-Host "Signed APK ready at $destination" -ForegroundColor Green
    }
    Set-Content -LiteralPath $counter -Value $number -Encoding Ascii
}
finally {
    Pop-Location
}
