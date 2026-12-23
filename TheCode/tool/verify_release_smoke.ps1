# Non-destructive release preflight. Run against a clean Android test device.
param(
    [Parameter(Mandatory)][string]$Apk,
    [Parameter(Mandatory)][string]$Device,
    [string]$Sdk = "$env:LOCALAPPDATA\Android\Sdk",
    [string]$BuildTools = '36.0.0'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$apkPath = (Resolve-Path -LiteralPath $Apk).Path
$tools = Join-Path $Sdk "build-tools\$BuildTools"
$adb = Join-Path $Sdk 'platform-tools\adb.exe'
$package = 'com.tarteeb.tarteeb'

function Invoke-SmokeDevice {
    $result = & $adb -s $Device @args
    if ($LASTEXITCODE -ne 0) { throw "Device command failed ($($args[0]))." }
    return $result
}

$signature = & (Join-Path $tools 'apksigner.bat') verify --verbose --print-certs $apkPath
if ($LASTEXITCODE -ne 0) { throw 'APK signature verification failed.' }
$signature | Select-String 'certificate DN|certificate SHA-256|Verified using v[123] scheme'
$badging = & (Join-Path $tools 'aapt.exe') dump badging $apkPath
if ($LASTEXITCODE -ne 0) { throw 'Could not inspect the APK.' }
if (!($badging -match "^package: name='com\.tarteeb\.tarteeb'") -or
    ($badging -match '^application-debuggable')) {
    throw 'Expected the non-debuggable production package.'
}
$badging | Select-String '^package:|^sdkVersion:|^targetSdkVersion:|^native-code:'
$hash = (Get-FileHash -LiteralPath $apkPath -Algorithm SHA256).Hash
Write-Output "APK SHA-256 $hash"
if ((Invoke-SmokeDevice shell getprop sys.boot_completed) -ne '1') {
    throw 'Android is still starting.'
}
foreach ($prop in @('ro.product.model', 'ro.build.version.release', 'ro.build.version.sdk', 'ro.product.cpu.abi')) {
    Write-Output "$prop $(Invoke-SmokeDevice shell getprop $prop)"
}
Invoke-SmokeDevice shell wm size
Invoke-SmokeDevice shell wm density
$packages = Invoke-SmokeDevice shell pm list packages -u $package
if ($packages -contains "package:$package") {
    throw 'Package or retained data found. Select a clean test device. No data was removed.'
}
# No -r, permission pre-grants, uninstall or data clearing.
$install = Invoke-SmokeDevice install $apkPath
if (!($install -match '^Success')) { throw "Install failed. $install" }
$launch = Invoke-SmokeDevice shell am start -W -n "$package/.MainActivity"
if (!($launch -match '^Status: ok')) { throw "Launch failed. $launch" }
$launch
Write-Output 'Continue with docs/release-smoke.md. Confirm the sign-in screen and check for crashes.'
