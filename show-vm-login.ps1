$ErrorActionPreference = 'Stop'
$path = Join-Path $PSScriptRoot 'VirtualMachines\Opera Developer Ubuntu\login.credential.xml'
$credential = Import-Clixml -LiteralPath $path
Add-Type -AssemblyName System.Windows.Forms
$message = "Ubuntu VM username: $($credential.UserName)`r`nPassword: $($credential.GetNetworkCredential().Password)`r`n`r`nThis password is for the local VM only. Keep it private."
[Windows.Forms.MessageBox]::Show($message, 'Opera Ubuntu VM login') | Out-Null
