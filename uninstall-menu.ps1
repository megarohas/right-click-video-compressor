# Removes everything install-menu.ps1 installs: the compression item of the folder and video file menu
# (the package for the new Windows 11 menu and the registry key), the package certificate, the "Compress videos..."
# items of the "Send to" menu in both languages (older names too) and the language setting.
# A compression that is already running is not stopped. The certificate is removed from the computer's
# Trusted People with administrator rights - Windows asks for them.
$UiRu = ([Environment]::GetEnvironmentVariable('VC_LANG', 'User') -eq 'ru')
function T([string]$En, [string]$Ru) { if ($UiRu) { return $Ru } return $En }

$pkg = Get-AppxPackage -Name 'VideoConvert.FolderMenu'
if ($pkg) {
    Remove-AppxPackage -Package $pkg.PackageFullName
    Write-Host (T 'Removed the item of the folder and video file menu (the package for the new menu)' 'Убран пункт меню папок и видеофайлов (пакет для нового меню)')
}

$hkcu = [Microsoft.Win32.Registry]::CurrentUser
foreach ($where in 'Directory', 'Directory\Background') {
    $path = "Software\Classes\$where\shell\VideoConvert"
    if ($hkcu.OpenSubKey($path)) { $hkcu.DeleteSubKeyTree($path); Write-Host ((T 'Removed from the folder menu ({0})' 'Убрано из меню папки ({0})') -f $where) }
}

# The package signing certificate: the private key in the personal store and the computer's trust.
$subject = 'CN=VideoConvertLocal'
Get-ChildItem Cert:\CurrentUser\My | Where-Object Subject -eq $subject | ForEach-Object {
    Remove-Item -LiteralPath $_.PSPath; Write-Host ((T 'Removed the signing certificate {0}' 'Убран сертификат подписи {0}') -f $_.Thumbprint)
}
$trusted = @(Get-ChildItem Cert:\LocalMachine\TrustedPeople | Where-Object Subject -eq $subject)
if ($trusted.Count) {
    $msg = T 'Windows will ask for administrator rights: to remove the menu item certificate from the computer''s Trusted People.' 'Windows спросит права администратора: убрать сертификат пункта меню из «Доверенных лиц» компьютера.'
    Write-Host $msg -ForegroundColor Yellow
    $paths = ($trusted | ForEach-Object { "'Cert:\LocalMachine\TrustedPeople\$($_.Thumbprint)'" }) -join ','
    try {
        Start-Process -FilePath powershell.exe -ArgumentList '-NoProfile', '-Command', "Remove-Item -LiteralPath $paths" `
            -Verb RunAs -WindowStyle Hidden -Wait
    } catch { }
    if (@(Get-ChildItem Cert:\LocalMachine\TrustedPeople | Where-Object Subject -eq $subject).Count) {
        $msg = T 'The certificate is still there: certlm.msc -> Trusted People -> Certificates -> VideoConvertLocal -> Delete.' 'Сертификат остался: certlm.msc -> Доверенные лица -> Сертификаты -> VideoConvertLocal -> Удалить.'
        Write-Host $msg -ForegroundColor Yellow
    } else { Write-Host (T 'Removed the certificate from the computer''s Trusted People' 'Убран сертификат из «Доверенных лиц» компьютера') }
}

$sendTo = [Environment]::GetFolderPath('SendTo')
foreach ($name in 'Compress videos', 'Compress videos with subfolders', 'Compress videos (forced)', 'Compress videos at original resolution',
                  'Сжать видео', 'Сжать видео с подпапками', 'Сжать видео принудительно', 'Сжать видео в исходном разрешении',
                  'Сжать видео (с подпапками)', 'Сжать видео (только эта папка)') {
    $p = Join-Path $sendTo ($name + '.lnk')
    if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p; Write-Host ((T 'Removed: {0}' 'Убрано: {0}') -f $name) }
}
[Environment]::SetEnvironmentVariable('VC_LANG', $null, 'User')   # the language setting
$hkcu.DeleteSubKeyTree('Software\VideoConvert', $false)            # where a test build kept it
