param([switch]$PrepareOnly)

$ErrorActionPreference = 'Stop'
$vbox = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'
$openssl = 'C:\Program Files\Git\usr\bin\openssl.exe'
$vmName = 'Opera Developer Ubuntu'
$folder = Join-Path $PSScriptRoot 'VirtualMachines\Opera Developer Ubuntu'
$image = Join-Path $PSScriptRoot 'noble-server-cloudimg-amd64.vmdk'
$disk = Join-Path $folder 'OperaUbuntuRecovery.vhd'
$seed = Join-Path $folder 'cloud-init.viso'
$userData = Join-Path $folder 'cloud-user-data'
$metaData = Join-Path $folder 'cloud-meta-data'
$marker = Join-Path $folder 'cloud-recovery-prepared'

function Invoke-VBox {
    param([string[]]$Arguments)
    & $vbox @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "VBoxManage failed: $($Arguments[0])"
    }
}

$info = & $vbox showvminfo $vmName --machinereadable
if ($LASTEXITCODE -ne 0 -or -not ($info -contains 'VMState="poweroff"')) {
    throw 'VM must be powered off before changing its boot disk.'
}
if (-not (Test-Path -LiteralPath $marker)) {
    $checksumPath = Join-Path $PSScriptRoot 'ubuntu-cloud-SHA256SUMS'
    if (-not (Test-Path -LiteralPath $checksumPath)) {
        & curl.exe --silent --show-error --fail --location --output $checksumPath 'https://cloud-images.ubuntu.com/noble/current/SHA256SUMS'
        if ($LASTEXITCODE -ne 0) { throw 'Could not download official Ubuntu cloud checksums.' }
    }
    if (-not (Test-Path -LiteralPath $image)) {
        & curl.exe --silent --show-error --fail --location --retry 2 --output $image 'https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.vmdk'
        if ($LASTEXITCODE -ne 0) { throw 'Could not download Ubuntu cloud disk.' }
    }
    $checksumLine = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'ubuntu-cloud-SHA256SUMS') |
        Where-Object { $_ -match '^([0-9a-f]{64})\s+\*?noble-server-cloudimg-amd64\.vmdk$' }
    if (@($checksumLine).Count -ne 1) {
        throw 'Cloud image checksum entry is missing.'
    }
    $expected = ($checksumLine -split '\s+')[0]
    if ((Get-FileHash -LiteralPath $image -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected) {
        throw 'Ubuntu cloud image checksum mismatch.'
    }
    if (Test-Path -LiteralPath $disk) {
        throw 'Cloud disk already exists; refusing to overwrite it.'
    }
    $credentialPath = Join-Path $folder 'login.credential.xml'
    if (-not (Test-Path -LiteralPath $credentialPath)) {
        $bytes = New-Object byte[] 24
        $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
        try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
        $secret = ConvertTo-SecureString ([Convert]::ToBase64String($bytes)) -AsPlainText -Force
        $credential = New-Object Management.Automation.PSCredential ('devuser', $secret)
        $credential | Export-Clixml -LiteralPath $credentialPath
    }
    $credential = Import-Clixml -LiteralPath $credentialPath
    $passwordHash = $credential.GetNetworkCredential().Password | & $openssl passwd -6 -stdin
    if ($LASTEXITCODE -ne 0 -or $passwordHash -notmatch '^\$6\$') {
        throw 'Could not create the VM password hash.'
    }
    $script = (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'configure-ubuntu-opera.sh') -Raw).Replace("`r`n", "`n")
    $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($script))
    $config = @"
#cloud-config
users:
  - name: devuser
    gecos: Developer
    groups: [adm, sudo]
    shell: /bin/bash
    lock_passwd: false
    passwd: '$passwordHash'
    sudo: ['ALL=(ALL) ALL']
ssh_pwauth: false
disable_root: true
growpart:
  mode: auto
  devices: ['/']
resize_rootfs: true
swap:
  filename: /swapfile
  size: 2147483648
  maxsize: 2147483648
write_files:
  - path: /usr/local/sbin/configure-opera
    permissions: '0700'
    encoding: b64
    content: $encoded
runcmd:
  - [bash, /usr/local/sbin/configure-opera]
"@
    [IO.File]::WriteAllText($userData, $config.Replace("`r`n", "`n") + "`n", [Text.Encoding]::ASCII)
    [IO.File]::WriteAllText($metaData, "instance-id: opera-dev-cloud-v2`nlocal-hostname: opera-dev`n", [Text.Encoding]::ASCII)
    $viso = "--iprt-iso-maker-file-marker-bourne-sh $([guid]::NewGuid()) --volume-id=CIDATA --file-mode=0444 --dir-mode=0555 '/user-data=$userData' '/meta-data=$metaData'"
    [IO.File]::WriteAllText($seed, $viso + "`n", [Text.Encoding]::ASCII)
    Invoke-VBox -Arguments @('clonemedium', 'disk', $image, $disk, '--format', 'VHD')
    Invoke-VBox -Arguments @('modifymedium', 'disk', $disk, '--resize', '40960')
    Invoke-VBox -Arguments @('storageattach', $vmName, '--storagectl', 'SATA', '--port', '0', '--device', '0', '--type', 'hdd', '--medium', $disk)
    Invoke-VBox -Arguments @('storageattach', $vmName, '--storagectl', 'SATA', '--port', '1', '--device', '0', '--type', 'dvddrive', '--medium', $seed)
    Invoke-VBox -Arguments @('modifyvm', $vmName, '--cpus', '1', '--ioapic', 'off', '--paravirtprovider', 'none', '--boot1', 'disk', '--boot2', 'dvd')
    Invoke-VBox -Arguments @('storagectl', $vmName, '--name', 'SATA', '--portcount', '2')
    New-Item -ItemType File -Path $marker | Out-Null
}

if ($PrepareOnly) {
    Write-Output 'Preinstalled Ubuntu disk and first-boot setup prepared. VM remains powered off.'
    return
}
$availableGB = (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB
$ramMB = [math]::Min(1536, [math]::Floor(($availableGB - 1.1) * 1024 / 128) * 128)
if ($ramMB -lt 1024) {
    throw ('Cloud disk ready, but VM not started: {0:N2} GB RAM available; insufficient memory while reserving 1.1 GB for the host.' -f $availableGB)
}
Invoke-VBox -Arguments @('modifyvm', $vmName, '--memory', ([string]$ramMB), '--vram', '32')
Invoke-VBox -Arguments @('startvm', $vmName, '--type', 'gui')
Write-Output "Ubuntu VM started with $ramMB MB RAM; boot, swap, XFCE and Opera setup still need verification."
