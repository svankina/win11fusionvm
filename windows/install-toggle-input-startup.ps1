param(
    [string]$ScriptPath = (Join-Path $PSScriptRoot 'toggle-input.ahk'),
    [string]$InstallName = 'winfusionwm-toggle-input',
    [string]$TaskName = 'WinFusionWM Toggle Input Hotkey',
    [string[]]$LegacyTaskNames = @('ToggleInput-AHK', 'WinVM Toggle Input Hotkey')
)

$ErrorActionPreference = 'Stop'

$source = Resolve-Path -Path $ScriptPath
$scriptName = Split-Path -Leaf $source
$installDir = Join-Path $env:LOCALAPPDATA $InstallName
$installScript = Join-Path $installDir $scriptName
$startupDir = [Environment]::GetFolderPath('Startup')
$shortcutPath = Join-Path $startupDir ($InstallName + '.lnk')
$oldStartupScript = Join-Path $startupDir $scriptName
$autohotkey = 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe'

if (-not (Test-Path $autohotkey)) {
    throw "AutoHotkey v2 executable not found: $autohotkey"
}

New-Item -ItemType Directory -Force -Path $installDir | Out-Null
Copy-Item -Force $source $installScript

# Do not leave a .ahk directly in Startup. Launching scripts from paths with
# spaces can break quoting and produce a bogus "Script file not found" dialog.
Remove-Item -Force -ErrorAction SilentlyContinue $oldStartupScript
Remove-Item -Force -ErrorAction SilentlyContinue $shortcutPath

foreach ($legacyTaskName in $LegacyTaskNames) {
    Unregister-ScheduledTask -TaskName $legacyTaskName -Confirm:$false -ErrorAction SilentlyContinue
}
Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue

$action = New-ScheduledTaskAction -Execute $autohotkey -Argument ('"' + $installScript + '"')
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Limited
Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Force | Out-Null

Get-Process AutoHotkey64 -ErrorAction SilentlyContinue | Stop-Process -Force
Start-ScheduledTask -TaskName $TaskName

Write-Host "Installed $installScript"
Write-Host "Startup task: $TaskName"
