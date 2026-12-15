# Read-only diagnostic. Requires an already-running, owner-installed provider.
# Never starts or installs a monitor, driver, service, or network listener.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$result = [ordered]@{
    provider = 'LibreHardwareMonitor WMI'
    diagnostic_only = $true
    verified_for_protection = $false
    status = 'UNAVAILABLE'
    cpu_models = @()
    sensors = @()
}
try {
    $result.cpu_models = @(Get-CimInstance -ClassName Win32_Processor -OperationTimeoutSec 3 |
        ForEach-Object { [string]$_.Name })
    $hardware = @(Get-CimInstance -Namespace 'root/LibreHardwareMonitor' -ClassName Hardware -OperationTimeoutSec 3)
    $cpus = @($hardware | Where-Object { $_.HardwareType -eq 'Cpu' })
    $readings = @(Get-CimInstance -Namespace 'root/LibreHardwareMonitor' -ClassName Sensor -OperationTimeoutSec 3 |
        Where-Object { $_.SensorType -eq 'Temperature' })
    $result.sensors = @(foreach ($sensor in $readings) {
        $parent = @($cpus | Where-Object { $_.Identifier -ceq $sensor.Parent })
        if ($parent.Count -ne 1) { continue }
        $value = $null
        if ($null -ne $sensor.Value) {
            $n = [double]$sensor.Value
            if (-not [double]::IsNaN($n) -and -not [double]::IsInfinity($n) -and $n -ge 0 -and $n -le 150) {
                $value = $n
            }
        }
        [ordered]@{
            cpu_name = [string]$parent[0].Name
            cpu_id = [string]$parent[0].Identifier
            sensor_name = [string]$sensor.Name
            sensor_id = [string]$sensor.Identifier
            observed_celsius = $value
            acquisition_freshness = 'UNKNOWN'
        }
    })
    if ($result.sensors.Count -gt 0) { $result.status = 'CANDIDATES_FOUND' }
    else { $result.status = 'NO_CPU_SENSOR_CANDIDATES' }
} catch {
    $result.status = 'UNAVAILABLE'
    $result.error = $_.Exception.Message
}
$result | ConvertTo-Json -Depth 5
