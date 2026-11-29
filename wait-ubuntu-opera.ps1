param([int]$TimeoutMinutes = 35)

$ErrorActionPreference = 'Continue'
$vbox = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'
$vmName = 'Opera Developer Ubuntu'
$folder = Join-Path $PSScriptRoot 'VirtualMachines\Opera Developer Ubuntu'
$credential = Import-Clixml -LiteralPath (Join-Path $folder 'login.credential.xml')
$passwordFile = Join-Path $folder 'verification-password.tmp'
$deadline = (Get-Date).AddMinutes($TimeoutMinutes)
$password = $credential.GetNetworkCredential().Password
[IO.File]::WriteAllText($passwordFile, $password + "`n", [Text.Encoding]::ASCII)

function Invoke-Guest {
    param([string]$Command)
    & $vbox guestcontrol $vmName run --exe=/bin/bash --username=devuser "--passwordfile=$passwordFile" --timeout=20000 --wait-stdout --wait-stderr -- -c $Command 2>&1
}

try {
    while ((Get-Date) -lt $deadline) {
        $info = & $vbox showvminfo $vmName --machinereadable 2>&1
        if ($LASTEXITCODE -ne 0 -or -not ($info -contains 'VMState="running"')) {
            throw 'VM is no longer running; installation needs inspection.'
        }
        $properties = & $vbox guestproperty enumerate $vmName 2>&1
        if ($properties -match '/VirtualBox/GuestInfo/OS/Product') {
            $result = Invoke-Guest 'test -f /var/lib/opera-developer-setup-complete'
            if ($LASTEXITCODE -eq 0) {
                $result = Invoke-Guest 'set -e; cat /etc/os-release; opera --version; xdg-mime query default x-scheme-handler/https; test "$(xdg-mime query default x-scheme-handler/https)" = opera.desktop; systemctl is-active lightdm; free -m; test -x /usr/bin/opera'
                if ($LASTEXITCODE -ne 0) {
                    $result | ForEach-Object { "$_".Replace($password, '[redacted]') }
                    throw 'Guest verification failed.'
                }
                $result | ForEach-Object { "$_".Replace($password, '[redacted]') }
                Write-Output 'Ubuntu, XFCE desktop, Opera installation and default HTTPS handler verified.'
                New-Item -ItemType File -Path (Join-Path $folder 'installation-verified') -Force | Out-Null
                return
            }
        }
        Write-Output ('{0:HH:mm:ss}: Waiting for Ubuntu/Opera installation to finish.' -f (Get-Date))
        Start-Sleep -Seconds 60
    }
    & $vbox controlvm $vmName screenshotpng (Join-Path $PSScriptRoot 'ubuntu-install-progress.png') | Out-Null
    throw 'Installation verification timed out. Inspect the VM screen; installation is not marked complete.'
} finally {
    Remove-Item -LiteralPath $passwordFile -ErrorAction SilentlyContinue
    $password = $null
}
