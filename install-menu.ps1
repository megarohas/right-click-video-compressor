# Installs the right-click menu items for compressing videos.
#
# 1) Right-click a folder -> "Compress all videos in folder and subfolders", a video file -> "Compress video",
#    several of them -> "Compress 3 videos" (folders together with files work too):
#      "Downscale to 1200 px wide"  -> convert.bat,         with folders - convert_recursive.bat
#      "Keep original resolution"   -> convert_fullres.bat, with folders - convert_fullres_recursive.bat
#    Installed as a package from shellext (our own DLL with a package identity): that way the item is both in the
#    short Windows 11 menu and in the full one. The first time, Windows asks for administrator rights to trust the
#    certificate the package is signed with (the computer's Trusted People). If there is no package yet,
#    shellext\build.ps1 builds it (needs Visual Studio Build Tools with C++ and the Windows SDK).
#    If that fails (no compiler, the rights are refused), the item is installed the old way, in the registry: for
#    folders only and only in the full menu ("Show more options" or Shift + right-click); files go through "Send to".
# 2) Right-click files or a folder -> "Send to" (in Windows 11 - in the full menu):
#      "Compress videos"                         -> convert.bat            the folder without subfolders or the selected files
#      "Compress videos with subfolders"         -> convert_recursive.bat  the folder with its subfolders
#      "Compress videos (forced)"                -> convert_force.bat      like "Compress videos", also already compressed/compact ones
#      "Compress videos at original resolution"  -> convert_fullres.bat    like "Compress videos", the frame is not downscaled
#    Selected files are processed alone, without their neighbors in the folder.
# The interface language is English or Russian: -Language en|ru, or -Ask to ask for it (install.cmd does that);
# without either - the language chosen before, or English. Russian is the user's environment variable VC_LANG=ru
# (English - no variable): the menu item and the batch files read it, wherever the batch files are run from.
# The items point to the batch files in this folder: if you move the folder, run the install again.
# To remove everything: uninstall-menu.ps1. By double-click: install.cmd and uninstall.cmd.
param([ValidateSet('', 'en', 'ru')][string]$Language = '', [switch]$Ask)
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$icon = '%SystemRoot%\System32\imageres.dll,-189'   # the icon of the "Videos" folder
$hkcu = [Microsoft.Win32.Registry]::CurrentUser

# ---------------------------------------------------------------- language
$prev = if ([Environment]::GetEnvironmentVariable('VC_LANG', 'User') -eq 'ru') { 'ru' } else { '' }
if (-not $Language -and $Ask) {
    $def = if ($prev) { $prev } else { 'en' }
    Write-Host 'Interface language / Язык интерфейса:'
    Write-Host '  1 - English'
    Write-Host '  2 - Русский'
    $answer = Read-Host ('1 or 2, Enter - {0}' -f $(if ($def -eq 'ru') { 'Русский' } else { 'English' }))
    $Language = switch -regex ("$answer".Trim()) { '^(1|en)' { 'en' } '^(2|ru)' { 'ru' } default { $def } }
}
if (-not $Language) { $Language = if ($prev) { $prev } else { 'en' } }
$UiRu = ($Language -eq 'ru')
function T([string]$En, [string]$Ru) { if ($UiRu) { return $Ru } return $En }
# A user variable: Explorer and new windows get it at once (the change is broadcast to them).
[Environment]::SetEnvironmentVariable('VC_LANG', $(if ($UiRu) { 'ru' } else { $null }), 'User')
$hkcu.DeleteSubKeyTree('Software\VideoConvert', $false)   # where a test build kept the language
Write-Host (T 'Language: English' 'Язык: русский')

# Windows marks the files of a downloaded archive as "from the internet": a batch file from "Send to" then asks
# "Run?" every time. The mark is removed from the batch files, the scripts and the menu item.
@(Get-ChildItem -LiteralPath $here -File) + @(Get-ChildItem -LiteralPath (Join-Path $here 'shellext') -Recurse -File -ErrorAction SilentlyContinue) |
    Unblock-File -ErrorAction SilentlyContinue

function Get-Bat([string]$Name) {
    $p = Join-Path $here $Name
    if (-not (Test-Path -LiteralPath $p)) { throw ((T 'File not found: {0}' 'Нет файла: {0}') -f $p) }
    return $p
}

# ---------------------------------------------------------------- the folder and file menu: the package
function Install-FolderMenuPackage {
    $ext  = Join-Path $here 'shellext'
    $loc  = Join-Path $ext 'package'                # the package's external location: the DLL is taken from here
    $msix = Join-Path $ext 'out\VideoConvertMenu.msix'
    $cer  = Join-Path $ext 'out\VideoConvertMenu.cer'
    if (-not ((Test-Path -LiteralPath (Join-Path $loc 'VideoConvertMenu.dll')) -and (Test-Path -LiteralPath $msix) -and
              (Test-Path -LiteralPath $cer))) {
        Write-Host (T 'Building the item for the new menu (shellext\build.ps1)...' 'Собираю пункт для нового меню (shellext\build.ps1)...')
        & (Join-Path $ext 'build.ps1')
    }

    # The signing certificate goes into the computer's Trusted People. Windows does not accept the user's own
    # store ("for me only") for packages: 0x800B0109.
    $cert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2 $cer
    $trusted = "Cert:\LocalMachine\TrustedPeople\$($cert.Thumbprint)"
    if (-not (Test-Path -LiteralPath $trusted)) {
        $msg = T 'Windows will ask for administrator rights: to trust the certificate the menu item is signed with.' 'Windows спросит права администратора: доверить сертификат, которым подписан пункт меню.'
        Write-Host $msg -ForegroundColor Yellow
        $p = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\certutil.exe') -ArgumentList '-addstore', 'TrustedPeople', "`"$cer`"" `
            -Verb RunAs -WindowStyle Hidden -Wait -PassThru
        if (-not (Test-Path -LiteralPath $trusted)) { throw ((T 'the certificate was not added (certutil: code {0})' 'сертификат не добавлен (certutil: код {0})') -f $p.ExitCode) }
    }

    # The same version from the same place is already installed - nothing to do: a new DLL is picked up anyway.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($msix)
    try {
        $r = New-Object IO.StreamReader ($zip.GetEntry('AppxManifest.xml').Open())
        [xml]$manifest = $r.ReadToEnd()
        $r.Close()
    } finally { $zip.Dispose() }
    $id = $manifest.Package.Identity
    $old = Get-AppxPackage -Name $id.Name
    if ($old) {
        $null = [Windows.Management.Deployment.PackageManager, Windows.Management.Deployment, ContentType = WindowsRuntime]
        $where = @((New-Object Windows.Management.Deployment.PackageManager).FindPackagesForUser('', $old.PackageFamilyName))[0].EffectiveExternalPath
        if ($old.Version -eq $id.Version -and "$where".TrimEnd('\') -eq $loc) { return }
        Remove-AppxPackage -Package $old.PackageFullName      # this does not stop a compression that is already running
    }
    Add-AppxPackage -Path $msix -ExternalLocation $loc
}

try { Install-FolderMenuPackage }
catch {
    Write-Host ((T 'The item for the new Windows 11 menu was not installed: {0}' 'Пункт для нового меню Windows 11 не поставился: {0}') -f $_.Exception.Message) -ForegroundColor Yellow
}
$packaged = [bool](Get-AppxPackage -Name 'VideoConvert.FolderMenu')

# ---------------------------------------------------------------- the folder menu: the registry (the fallback)
# The registry key is used only without the package: the package's item is in the full menu too, otherwise there
# would be two. There is no item in the menu of the empty space inside a folder: there the shell builds submenus
# only while the menu is really shown, and that cannot be tested without clicking on the screen (the same goes for
# the built-in "Give access to"). From inside a folder - right-click it in the left pane. The empty-space key of
# older versions is removed.
$hkcu.DeleteSubKeyTree('Software\Classes\Directory\Background\shell\VideoConvert', $false)
$hkcu.DeleteSubKeyTree('Software\Classes\Directory\shell\VideoConvert', $false)   # from scratch, so that sub-items do not pile up
$folderText = T 'Compress all videos in folder and subfolders' 'Сжать все видео в папке и подпапках'
$sub1200 = T 'Downscale to 1200 px wide' 'Уменьшить до 1200 по ширине'
$subFull = T 'Keep original resolution' 'В исходном разрешении'
$folderItems = @(
    @{ Key = '1_width1200'; Text = $sub1200; Bat = 'convert_recursive.bat' },
    @{ Key = '2_fullres';   Text = $subFull; Bat = 'convert_fullres_recursive.bat' }
)
if ($packaged) {
    $msg = T 'Menu of folders and video files (short and full): "{0}" / "{1}" -> "{2}" / "{3}"' 'Меню папок и видеофайлов (короткое и полное): «{0}» / «{1}» -> «{2}» / «{3}»'
    Write-Host ($msg -f $folderText, (T 'Compress video' 'Сжать видео'), $sub1200, $subFull)
} else {
    $k = $hkcu.CreateSubKey('Software\Classes\Directory\shell\VideoConvert')
    $k.SetValue('MUIVerb', $folderText)
    $k.SetValue('Icon', $icon, [Microsoft.Win32.RegistryValueKind]::ExpandString)
    $k.SetValue('SubCommands', '')                 # an empty value: the submenu comes from the shell subkey
    foreach ($it in $folderItems) {
        $s = $k.CreateSubKey("shell\$($it.Key)")
        $s.SetValue('MUIVerb', $it.Text)
        $c = $s.CreateSubKey('command')
        # %V - the folder that was clicked. cmd /c ""batch" "folder"" - cmd strips the outer quotes itself.
        $c.SetValue('', ('"{0}" /c ""{1}" "%V""' -f $env:ComSpec, (Get-Bat $it.Bat)))
        $c.Close(); $s.Close()
    }
    $k.Close()
    $msg = T 'Folder menu (the full menu only, Shift + right-click): "{0}" -> "{1}" / "{2}"' 'Меню папки (только полное, Shift + правый клик): «{0}» -> «{1}» / «{2}»'
    Write-Host ($msg -f $folderText, $sub1200, $subFull)
}

# ---------------------------------------------------------------- "Send to"
$sendTo = [Environment]::GetFolderPath('SendTo')
$shell  = New-Object -ComObject WScript.Shell
$items = @(
    @{ En = 'Compress videos'; Ru = 'Сжать видео'; Bat = 'convert.bat'
       DescEn = 'Re-encode to HEVC the videos of the selected folder (without subfolders) or the selected files, verify, delete the sources'
       DescRu = 'Пережать в HEVC видео выбранной папки (без подпапок) или выбранные файлы, проверить и удалить исходники' },
    @{ En = 'Compress videos with subfolders'; Ru = 'Сжать видео с подпапками'; Bat = 'convert_recursive.bat'
       DescEn = 'Re-encode to HEVC the videos of the selected folder and all its subfolders, verify, delete the sources'
       DescRu = 'Пережать в HEVC видео выбранной папки и всех подпапок, проверить и удалить исходники' },
    @{ En = 'Compress videos (forced)'; Ru = 'Сжать видео принудительно'; Bat = 'convert_force.bat'
       DescEn = 'Re-encode to HEVC all videos of the folder or the selected files, already compressed ones too; replace a source unless the result is bigger'
       DescRu = 'Пережать в HEVC все видео папки или выбранные файлы, включая уже сжатые; заменяет, если не больше исходника' },
    @{ En = 'Compress videos at original resolution'; Ru = 'Сжать видео в исходном разрешении'; Bat = 'convert_fullres.bat'
       DescEn = 'Re-encode to HEVC without downscaling the videos of the selected folder (without subfolders) or the selected files'
       DescRu = 'Пережать в HEVC без уменьшения кадра видео выбранной папки (без подпапок) или выбранные файлы' }
)
# The items in both languages and the names of older versions are removed first, so that nothing is doubled.
foreach ($name in @($items | ForEach-Object { $_.En; $_.Ru }) + 'Сжать видео (с подпапками)', 'Сжать видео (только эта папка)') {
    $p = Join-Path $sendTo ($name + '.lnk')
    if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p }
}
foreach ($it in $items) {
    $name = T $it.En $it.Ru
    $target = Get-Bat $it.Bat
    $lnk = $shell.CreateShortcut((Join-Path $sendTo ($name + '.lnk')))
    $lnk.TargetPath       = $target
    $lnk.WorkingDirectory = $here
    $lnk.Description      = T $it.DescEn $it.DescRu
    $lnk.IconLocation     = $icon
    $lnk.Save()
    Write-Host ((T '"Send to": {0} -> {1}' '«Отправить»: {0} -> {1}') -f $name, $target)
}
