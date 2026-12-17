# Run in elevated PowerShell once, only if Windows Firewall blocks the LAN.
# Does not change network classification or router settings.
param([ValidateRange(1,65535)][int]$CommanderPort=8765,
      [ValidateRange(1,65535)][int]$GamePort=10308)
$ErrorActionPreference='Stop'
$id=[Security.Principal.WindowsIdentity]::GetCurrent()
$principal=New-Object Security.Principal.WindowsPrincipal($id)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Open PowerShell as administrator and run this script again.'
}
if ($CommanderPort -eq $GamePort) { throw 'Choose different Commander and game ports.' }
foreach ($rule in @(
    @{Name='Stasi-Commander-LAN'; Title='Stasi Commander (private LAN)'; Protocol='TCP'; Port=$CommanderPort},
    @{Name='Stasi-Game-TCP-LAN'; Title='Stasi DCS server TCP (private LAN)'; Protocol='TCP'; Port=$GamePort},
    @{Name='Stasi-Game-UDP-LAN'; Title='Stasi DCS server UDP (private LAN)'; Protocol='UDP'; Port=$GamePort}
)) {
    $existing=Get-NetFirewallRule -Name $rule.Name -ErrorAction SilentlyContinue
    if ($existing) { $existing | Remove-NetFirewallRule }
    New-NetFirewallRule -Name $rule.Name -DisplayName $rule.Title -Direction Inbound -Action Allow `
        -Profile Private -RemoteAddress LocalSubnet -Protocol $rule.Protocol -LocalPort $rule.Port | Out-Null
}
Write-Host 'Stasi firewall rules installed: Private network, local subnet only. No public Internet rule.'
