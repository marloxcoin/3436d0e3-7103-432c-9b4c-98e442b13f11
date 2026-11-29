$ErrorActionPreference = 'Stop'
$vbox = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'
$opera = Join-Path $env:LOCALAPPDATA 'Programs\Opera\opera.exe'
$vmName = 'Opera Developer Ubuntu'
$vmRoot = Join-Path $PSScriptRoot 'VirtualMachines'
$vmFolder = Join-Path $vmRoot $vmName
$disk = Join-Path $vmFolder 'OperaDeveloper.vhd'
$profile = Join-Path $PSScriptRoot 'OperaDeveloperProfile'
$desktop = [Environment]::GetFolderPath('Desktop')
$operaShortcut = Join-Path $desktop 'Opera Developer (Separate).lnk'
$vmShortcut = Join-Path $desktop 'Opera Ubuntu VM (Install Required).lnk'

foreach ($executable in @($vbox, $opera)) {
    if (-not (Test-Path -LiteralPath $executable)) {
        throw "Required executable not found: $executable"
    }
}
foreach ($shortcut in @($operaShortcut, $vmShortcut)) {
    if (Test-Path -LiteralPath $shortcut) {
        throw "Shortcut already exists; leaving it unchanged: $shortcut"
    }
}

function Invoke-VBox {
    param([string[]]$Arguments)
    & $vbox @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "VBoxManage failed: $($Arguments -join ' ')"
    }
}

$existingVMs = & $vbox list vms
if ($LASTEXITCODE -ne 0) {
    throw 'Could not list existing VMs.'
}
if ($existingVMs -match ('^"' + [regex]::Escape($vmName) + '" ')) {
    throw "VM already exists; leaving it unchanged: $vmName"
}
if (Test-Path -LiteralPath $vmFolder) {
    throw "VM folder already exists; leaving it unchanged: $vmFolder"
}

Invoke-VBox -Arguments @('createvm', '--name', $vmName, '--ostype', 'Ubuntu_64', '--basefolder', $vmRoot, '--register')
Invoke-VBox -Arguments @('modifyvm', $vmName, '--memory', '4096', '--cpus', '2', '--graphicscontroller', 'vmsvga', '--vram', '128', '--nic1', 'nat', '--clipboard-mode', 'disabled', '--drag-and-drop', 'disabled', '--boot1', 'dvd', '--boot2', 'disk', '--boot3', 'none', '--boot4', 'none')
Invoke-VBox -Arguments @('createmedium', 'disk', '--filename', $disk, '--size', '40960', '--format', 'VHD', '--variant', 'Standard')
Invoke-VBox -Arguments @('storagectl', $vmName, '--name', 'SATA', '--add', 'sata', '--controller', 'IntelAhci')
Invoke-VBox -Arguments @('storageattach', $vmName, '--storagectl', 'SATA', '--port', '0', '--device', '0', '--type', 'hdd', '--medium', $disk)
Invoke-VBox -Arguments @('storageattach', $vmName, '--storagectl', 'SATA', '--port', '1', '--device', '0', '--type', 'dvddrive', '--medium', 'emptydrive')

New-Item -ItemType Directory -Path $profile -Force | Out-Null
$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($operaShortcut)
$shortcut.TargetPath = $opera
$shortcut.Arguments = '--user-data-dir="' + $profile + '" --auto-open-devtools-for-tabs --new-window https://duckduckgo.com/ https://portal.cdp.coinbase.com/'
$shortcut.WorkingDirectory = $PSScriptRoot
$shortcut.Description = 'Separate Opera profile with developer tools. No additional website permissions.'
$shortcut.IconLocation = "$opera,0"
$shortcut.Save()

$shortcut = $shell.CreateShortcut($vmShortcut)
$shortcut.TargetPath = Join-Path (Split-Path $vbox) 'VirtualBox.exe'
$shortcut.WorkingDirectory = $vmRoot
$shortcut.Description = 'Open VirtualBox. Select Opera Developer Ubuntu; install Ubuntu before use.'
$shortcut.Save()

Write-Output 'Prepared only: VM remains powered off and its disk has no operating system yet.'
Write-Output "Separate Opera shortcut: $operaShortcut"
Write-Output "VirtualBox shortcut: $vmShortcut"
Write-Output "Virtual disk: $disk"
