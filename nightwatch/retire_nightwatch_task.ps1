# Retire the night-shift watchdog, keep the patch self-heal heartbeat.
#
# - ZCodeNightwatch  : DISABLED (crash relaunch / hang restart) - the night
#                       free quota is gone, so nobody needs an app watchdog
#                       at night anymore. Re-enable with:
#                       schtasks /Change /TN ZCodeNightwatch /ENABLE
# - ZCodePatchHeal   : NEW - 30-minute heartbeat that only re-applies
#                       client patches after upgrades and keeps the status
#                       bar overlay staged. Silent (pythonw), never touches
#                       running processes.
param(
    [string]$TaskName = "ZCodeNightwatch",
    [string]$HealTaskName = "ZCodePatchHeal",
    [int]$IntervalMinutes = 30
)

$ErrorActionPreference = "Stop"
$script = Join-Path $PSScriptRoot "zcode_nightwatch.py"

$pyw = (Get-Command pythonw.exe -ErrorAction SilentlyContinue).Source
if (-not $pyw) {
    $pyc = (Get-Command python.exe -ErrorAction Stop).Source
    $cand = Join-Path (Split-Path $pyc) "pythonw.exe"
    if (-not (Test-Path $cand)) { Write-Error "pythonw.exe not found"; exit 1 }
    $pyw = $cand
}

# 1) disable the night watchdog
$exists = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
if ($exists) {
    Disable-ScheduledTask -TaskName $TaskName | Out-Null
    Write-Host "[OK] $TaskName disabled (State=$((Get-ScheduledTask -TaskName $TaskName).State))"
    Write-Host "     re-enable: schtasks /Change /TN $TaskName /ENABLE"
} else {
    Write-Host "[SKIP] $TaskName not present"
}

# 2) register the slim self-heal heartbeat
$tr = "`"$pyw`" `"$script`" --heal-only"
schtasks /Create /TN $HealTaskName /TR $tr /SC MINUTE /MO $IntervalMinutes /F | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Error "schtasks failed ($LASTEXITCODE)"; exit $LASTEXITCODE }
Write-Host "[OK] $HealTaskName registered (every $IntervalMinutes min, silent, heal-only)"
Write-Host "     action : $tr"
Write-Host "     remove : schtasks /Delete /TN $HealTaskName /F"

Get-ScheduledTask | Where-Object { $_.TaskName -like "ZCode*" } |
    Select-Object TaskName, State | Format-Table -AutoSize
