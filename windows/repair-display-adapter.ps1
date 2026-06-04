param(
    [string]$HardwareIdPrefix = '',
    [string]$NamePattern = 'Radeon|AMD|NVIDIA|GeForce|RTX|GTX|Quadro|Intel|Arc'
)

$ErrorActionPreference = 'Stop'

# Re-enable a present passthrough display adapter if Windows left it disabled.
# If HardwareIdPrefix is supplied, it should look like PCI\VEN_1002&DEV_67DF.
$displayDevices = @(Get-PnpDevice -PresentOnly -Class Display)
$adapters = @(
    $displayDevices | Where-Object {
        (($HardwareIdPrefix -ne '') -and ($_.InstanceId -like "$HardwareIdPrefix*")) -or
        (($HardwareIdPrefix -eq '') -and ($_.FriendlyName -match $NamePattern))
    }
)

if ($adapters.Count -eq 0) {
    Write-Host 'Present display adapters:'
    $displayDevices |
        Select-Object FriendlyName, InstanceId, Problem, ConfigManagerErrorCode |
        Format-List
    throw "No matching present display adapter was found. HardwareIdPrefix='$HardwareIdPrefix' NamePattern='$NamePattern'"
}

foreach ($adapter in $adapters) {
    Write-Host "Display adapter: $($adapter.FriendlyName)"
    Write-Host "  InstanceId: $($adapter.InstanceId)"
    Write-Host "  Problem: $($adapter.Problem) ($($adapter.ConfigManagerErrorCode))"

    $isDisabled = (
        $adapter.Problem -eq 'CM_PROB_DISABLED' -or
        $adapter.ConfigManagerErrorCode -eq 'CM_PROB_DISABLED' -or
        $adapter.ConfigManagerErrorCode -eq 22
    )

    if ($isDisabled) {
        Write-Host '  Enabling adapter...'
        Enable-PnpDevice -InstanceId $adapter.InstanceId -Confirm:$false
    }
}

Start-Sleep -Seconds 3

Write-Host ''
Write-Host 'Display adapter status after repair:'
Get-PnpDevice -PresentOnly -Class Display |
    Select-Object FriendlyName, InstanceId, Problem, ConfigManagerErrorCode |
    Format-List

Write-Host ''
Write-Host 'Current video modes:'
Get-CimInstance Win32_VideoController |
    Select-Object Name, DriverVersion, Status, VideoModeDescription, CurrentHorizontalResolution, CurrentVerticalResolution |
    Format-List
