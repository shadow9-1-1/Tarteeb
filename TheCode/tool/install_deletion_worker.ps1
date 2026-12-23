# Install only after reviewing the queue and the production project's storage.
# Without -Enable this script only checks the queue and bucket inventory.
[CmdletBinding()]
param([switch]$Enable)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$node = (Get-Command node.exe).Source
$taskName = 'Tarteeb - Production account deletion'

function Test-DeletionWorker([string]$Runner) {
    $output = & $node $Runner --check
    $output | Write-Host
    if ($LASTEXITCODE -ne 0) { throw 'Worker preflight failed. No task installed.' }
    if ($output -notcontains 'Queued requests: 0') {
        throw 'Review outstanding requests with the project owner before installing.'
    }
}

Test-DeletionWorker (Join-Path $root 'functions\desktop-worker.js')
if (!$Enable) { return }
if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
    throw 'A Tarteeb deletion task already exists. Review it before replacing it.'
}

# A later checkout, branch change or edited source file must not change what
# runs with the signed-in user's Firebase privileges.
$base = Join-Path $env:LOCALAPPDATA 'Tarteeb\DeletionWorker'
$install = Join-Path $base (Get-Date -Format 'yyyyMMdd-HHmmss')
foreach ($dir in @('functions', 'test\firestore_rules')) {
    $destination = Join-Path $install $dir
    New-Item -ItemType Directory -Path $destination | Out-Null
    foreach ($name in @('package.json', 'package-lock.json')) {
        Copy-Item -LiteralPath (Join-Path $root "$dir\$name") -Destination $destination
    }
    & npm.cmd ci --prefix $destination --ignore-scripts --prefer-offline --no-audit --no-fund
    if ($LASTEXITCODE -ne 0) { throw 'Could not install pinned worker dependencies.' }
}
foreach ($name in @('desktop-worker.js', 'process-deletions.js')) {
    Copy-Item -LiteralPath (Join-Path $root "functions\$name") -Destination (Join-Path $install 'functions')
}
$runner = Join-Path $install 'functions\desktop-worker.js'
Test-DeletionWorker $runner

$action = New-ScheduledTaskAction -Execute $node -WorkingDirectory $install -Argument ('"{0}" --process' -f $runner)
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5)
$principal = New-ScheduledTaskPrincipal -UserId ([System.Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Description 'Processes confirmed Tarteeb production deletion requests while signed in. Requires Firebase CLI access and an empty bucket inventory.'
