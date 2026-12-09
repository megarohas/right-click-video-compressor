# Tests the video compression item the way a person clicks it: the menu comes from the Windows shell itself
# (IContextMenu - the same full menu as "Show more options"; the item of the package for the new menu is shown
# there too), the item is found by its text and invoked from there, and answer_bat.ps1 presses Enter on the
# questions in the batch file's window.
#   1) a folder with special characters in its name: "Downscale to 1200 px wide" - with subfolders;
#   2) another folder: "Keep original resolution" - with subfolders;
#   3) one video file: "Downscale to 1200 px wide" - only it is compressed;
#   4) two video files (MP4 and MOV): "Keep original resolution" - only they are compressed;
#   5) no item for a non-video, for a video together with a non-video and for the empty space in a folder;
#   6) the same item in Russian: the titles and a run with the Russian interface.
# The package's item starts the batch file from dllhost.exe with VideoConvertMenu.dll - this is checked too, and
# that there is one item in the menu, not two. The items must be installed first (install-menu.ps1). Run:
#   powershell -STA -ExecutionPolicy Bypass -File tests\menu_test.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$work = Join-Path $root 'tests\_work\menu'
. (Join-Path $PSScriptRoot 'common.ps1')

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

namespace VcMenuTest {
  [ComImport, Guid("000214E6-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface IShellFolder {
    [PreserveSig] int ParseDisplayName(IntPtr hwnd, IntPtr pbc, [MarshalAs(UnmanagedType.LPWStr)] string name, IntPtr eaten, out IntPtr pidl, IntPtr attrs);
    [PreserveSig] int EnumObjects(IntPtr hwnd, int flags, out IntPtr ppenum);
    [PreserveSig] int BindToObject(IntPtr pidl, IntPtr pbc, ref Guid riid, out IntPtr ppv);
    [PreserveSig] int BindToStorage(IntPtr pidl, IntPtr pbc, ref Guid riid, out IntPtr ppv);
    [PreserveSig] int CompareIDs(IntPtr lParam, IntPtr pidl1, IntPtr pidl2);
    [PreserveSig] int CreateViewObject(IntPtr hwnd, ref Guid riid, out IntPtr ppv);
    [PreserveSig] int GetAttributesOf(uint cidl, IntPtr apidl, ref uint rgf);
    [PreserveSig] int GetUIObjectOf(IntPtr hwnd, uint cidl, [MarshalAs(UnmanagedType.LPArray)] IntPtr[] apidl, ref Guid riid, IntPtr reserved, out IntPtr ppv);
    [PreserveSig] int GetDisplayNameOf(IntPtr pidl, uint flags, IntPtr name);
    [PreserveSig] int SetNameOf(IntPtr hwnd, IntPtr pidl, [MarshalAs(UnmanagedType.LPWStr)] string name, uint flags, out IntPtr pidlOut);
  }

  [ComImport, Guid("000214E4-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface IContextMenu {
    [PreserveSig] int QueryContextMenu(IntPtr hmenu, uint index, uint first, uint last, uint flags);
    [PreserveSig] int InvokeCommand(ref CMINVOKECOMMANDINFOEX ici);
    [PreserveSig] int GetCommandString(UIntPtr id, uint type, IntPtr reserved, IntPtr name, uint cch);
  }

  [ComImport, Guid("BCFCE0A0-EC17-11d0-8D10-00A0C90F2719"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface IContextMenu3 {
    [PreserveSig] int QueryContextMenu(IntPtr hmenu, uint index, uint first, uint last, uint flags);
    [PreserveSig] int InvokeCommand(ref CMINVOKECOMMANDINFOEX ici);
    [PreserveSig] int GetCommandString(UIntPtr id, uint type, IntPtr reserved, IntPtr name, uint cch);
    [PreserveSig] int HandleMenuMsg(uint msg, IntPtr wParam, IntPtr lParam);
    [PreserveSig] int HandleMenuMsg2(uint msg, IntPtr wParam, IntPtr lParam, out IntPtr result);
  }

  [StructLayout(LayoutKind.Sequential)]
  public struct POINT { public int x; public int y; }

  [StructLayout(LayoutKind.Sequential)]
  public struct CMINVOKECOMMANDINFOEX {
    public int cbSize; public uint fMask; public IntPtr hwnd;
    public IntPtr lpVerb; public IntPtr lpParameters; public IntPtr lpDirectory;
    public int nShow; public uint dwHotKey; public IntPtr hIcon; public IntPtr lpTitle;
    public IntPtr lpVerbW; public IntPtr lpParametersW; public IntPtr lpDirectoryW; public IntPtr lpTitleW;
    public POINT ptInvoke;
  }

  [StructLayout(LayoutKind.Sequential)]
  public struct MENUITEMINFO {
    public int cbSize; public uint fMask; public uint fType; public uint fState; public uint wID;
    public IntPtr hSubMenu; public IntPtr hbmpChecked; public IntPtr hbmpUnchecked; public IntPtr dwItemData;
    public IntPtr dwTypeData; public uint cch; public IntPtr hbmpItem;
  }

  public static class Shell {
    [DllImport("shell32.dll")] static extern int SHGetDesktopFolder(out IShellFolder sf);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHParseDisplayName(string name, IntPtr pbc, out IntPtr pidl, uint sfgaoIn, out uint sfgaoOut);
    [DllImport("shell32.dll")] static extern int SHBindToParent(IntPtr pidl, ref Guid riid, out IntPtr ppv, out IntPtr pidlLast);
    [DllImport("user32.dll")] static extern IntPtr CreatePopupMenu();
    [DllImport("user32.dll")] static extern bool DestroyMenu(IntPtr h);
    [DllImport("user32.dll")] static extern int GetMenuItemCount(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMenuItemInfoW(IntPtr h, uint item, bool byPos, ref MENUITEMINFO mii);

    static Guid IID_IShellFolder = new Guid("000214E6-0000-0000-C000-000000000046");
    static Guid IID_IContextMenu = new Guid("000214E4-0000-0000-C000-000000000046");
    const uint FIRST = 1;

    static void Ok(int hr, string what) { if (hr != 0) throw new COMException(what, hr); }

    // background = false: the menu of the selection (folders, files - all from one folder, as in an Explorer window;
    // the first one is the one that was clicked), true: the menu of the empty space inside the folder paths[0]
    static IContextMenu Get(string[] paths, bool background) {
      IntPtr pidl; uint o; IntPtr p;
      Ok(SHParseDisplayName(paths[0], IntPtr.Zero, out pidl, 0, out o), "SHParseDisplayName");
      if (!background) {
        IShellFolder parent = null;
        IntPtr[] lasts = new IntPtr[paths.Length];
        for (int i = 0; i < paths.Length; i++) {
          if (i > 0) Ok(SHParseDisplayName(paths[i], IntPtr.Zero, out pidl, 0, out o), "SHParseDisplayName");
          Ok(SHBindToParent(pidl, ref IID_IShellFolder, out p, out lasts[i]), "SHBindToParent");
          if (parent == null) parent = (IShellFolder)Marshal.GetObjectForIUnknown(p);
        }
        Ok(parent.GetUIObjectOf(IntPtr.Zero, (uint)paths.Length, lasts, ref IID_IContextMenu, IntPtr.Zero, out p), "GetUIObjectOf");
      } else {
        IShellFolder desk;
        Ok(SHGetDesktopFolder(out desk), "SHGetDesktopFolder");
        Ok(desk.BindToObject(pidl, IntPtr.Zero, ref IID_IShellFolder, out p), "BindToObject");
        IShellFolder folder = (IShellFolder)Marshal.GetObjectForIUnknown(p);
        Ok(folder.CreateViewObject(IntPtr.Zero, ref IID_IContextMenu, out p), "CreateViewObject");
      }
      return (IContextMenu)Marshal.GetObjectForIUnknown(p);
    }

    static void Walk(IContextMenu cm, IntPtr h, string prefix, List<KeyValuePair<string, uint>> acc) {
      int n = GetMenuItemCount(h);
      for (uint i = 0; i < n; i++) {
        MENUITEMINFO mii = new MENUITEMINFO();
        mii.cbSize = Marshal.SizeOf(typeof(MENUITEMINFO));
        mii.fMask = 0x2 | 0x4 | 0x40 | 0x100;   // ID, SUBMENU, STRING, FTYPE
        if (!GetMenuItemInfoW(h, i, true, ref mii)) continue;
        string text = "";
        if (mii.cch > 0) {
          mii.cch++;
          IntPtr buf = Marshal.AllocHGlobal((int)mii.cch * 2);
          mii.dwTypeData = buf;
          GetMenuItemInfoW(h, i, true, ref mii);
          text = Marshal.PtrToStringUni(buf);
          Marshal.FreeHGlobal(buf);
        }
        string full = prefix + text.Replace("&", "");
        if (mii.hSubMenu != IntPtr.Zero) {
          IContextMenu3 cm3 = cm as IContextMenu3;
          IntPtr r;
          if (cm3 != null) cm3.HandleMenuMsg2(0x117, mii.hSubMenu, (IntPtr)i, out r);   // WM_INITMENUPOPUP
          acc.Add(new KeyValuePair<string, uint>(full, mii.wID));                        // the submenu itself is in the list too
          Walk(cm, mii.hSubMenu, full + " > ", acc);
        } else if (text.Length > 0) {
          acc.Add(new KeyValuePair<string, uint>(full, mii.wID));
        }
      }
    }

    // All menu items (as in the full Explorer menu), submenus joined with " > ".
    public static string[] List(string[] paths, bool background) {
      IContextMenu cm = Get(paths, background);
      IntPtr h = CreatePopupMenu();
      try {
        Ok(cm.QueryContextMenu(h, 0, FIRST, 0x7FFF, 0) < 0 ? -1 : 0, "QueryContextMenu");
        List<KeyValuePair<string, uint>> acc = new List<KeyValuePair<string, uint>>();
        Walk(cm, h, "", acc);
        List<string> res = new List<string>();
        foreach (KeyValuePair<string, uint> kv in acc) res.Add(kv.Key);
        return res.ToArray();
      } finally { DestroyMenu(h); }
    }

    // Clicks the item with this text. nShow 7 - the window minimized and without focus.
    public static string Invoke(string[] paths, bool background, string item) {
      IContextMenu cm = Get(paths, background);
      IntPtr h = CreatePopupMenu();
      try {
        Ok(cm.QueryContextMenu(h, 0, FIRST, 0x7FFF, 0) < 0 ? -1 : 0, "QueryContextMenu");
        List<KeyValuePair<string, uint>> acc = new List<KeyValuePair<string, uint>>();
        Walk(cm, h, "", acc);
        foreach (KeyValuePair<string, uint> kv in acc) {
          if (kv.Key != item) continue;
          CMINVOKECOMMANDINFOEX ici = new CMINVOKECOMMANDINFOEX();
          ici.cbSize = Marshal.SizeOf(typeof(CMINVOKECOMMANDINFOEX));
          ici.fMask = 0x4000 | 0x400 | 0x100;   // UNICODE, FLAG_NO_UI, NOASYNC
          ici.lpVerb = (IntPtr)(kv.Value - FIRST);
          ici.lpVerbW = (IntPtr)(kv.Value - FIRST);
          ici.nShow = 7;
          int hr = cm.InvokeCommand(ref ici);
          return hr == 0 ? "ok" : "InvokeCommand 0x" + hr.ToString("X8");
        }
        return "no such item";
      } finally { DestroyMenu(h); }
    }
  }
}
'@

$Packaged = [bool](Get-AppxPackage -Name 'VideoConvert.FolderMenu')
$Static = Test-Path 'HKCU:\Software\Classes\Directory\shell\VideoConvert'
if (-not $Packaged -and -not $Static) { throw 'The item is not installed: run install-menu.ps1 first' }
Write-Host ('Item: ' + $(if ($Packaged) { 'from the package (the new Windows 11 menu and the full one)' } else { 'from the registry (folders only, the full menu only)' }))

if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
$a = Join-Path $work 'folder & [test] 100% ёлки'
$b = Join-Path $work 'original'
$c = Join-Path $work 'files'
foreach ($d in $a, $b) { New-Sample (Join-Path $d 'top.mp4'); New-Sample (Join-Path $d 'subfolder\deep.mp4') }
foreach ($n in 'one.mp4', 'two.mp4', 'three.mov', 'neighbor.mp4', 'last.mp4') { New-Sample (Join-Path $c $n) }
[IO.File]::WriteAllText((Join-Path $c 'note.txt'), 'text')

# No VC_YES and VC_NOPAUSE: the batch file asks "Press Enter to start" and waits for a key at the end, answer_bat.ps1
# answers. (They could not be passed to the package's item anyway: dllhost.exe starts the batch file with its own environment.)
Remove-Item Env:VC_YES, Env:VC_NOPAUSE, Env:VC_LANG -ErrorAction SilentlyContinue

$Text = @{
    en = @{ Folder = 'Compress all videos in folder and subfolders'; File = 'Compress video'; Two = 'Compress 2 videos'
            Sub1200 = 'Downscale to 1200 px wide'; SubFull = 'Keep original resolution'; SendTo = 'Compress videos at original resolution' }
    ru = @{ Folder = 'Сжать все видео в папке и подпапках'; File = 'Сжать видео'; Two = 'Сжать 2 видео'
            Sub1200 = 'Уменьшить до 1200 по ширине'; SubFull = 'В исходном разрешении'; SendTo = 'Сжать видео в исходном разрешении' }
}
# our items in both languages (Windows has its own "Compress to" / «Сжать до ZIP-файла»)
$Ours = '^(Compress (all videos|videos?\b|\d+ videos)|Сжать (все видео|видео|\d+ видео))'
$origLang = Get-UiLang
# The registry fallback has fixed titles in the language of the install; the package's item reads the setting live.
$L = if ($Packaged) { $Text.en } elseif ($origLang -eq 'ru') { $Text.ru } else { $Text.en }

# The menu of the selection. The shell loads items from packages not always on the first try - up to 5 tries.
function Get-Menu([string[]]$Paths, [string]$Root) {
    $all = @()
    foreach ($try in 1..5) {
        $all = @([VcMenuTest.Shell]::List($Paths, $false))
        if ($all -contains $Root) { break }
        Start-Sleep -Seconds 1
    }
    return $all
}

# Exactly one item, with both sub-items in it.
function Test-Menu([string[]]$Paths, [string]$Root, [string]$What) {
    $all = Get-Menu $Paths $Root
    $roots = @($all | Where-Object { $_ -match $Ours -and $_ -notlike '* > *' })
    $subs = @($all | Where-Object { $_.StartsWith("$Root > ") })
    $subs | ForEach-Object { Write-Host "   $_" }
    Check "${What}: the item `"$Root`", exactly one" ($roots.Count -eq 1 -and $roots[0] -eq $Root) ($roots -join '; ')
    Check "${What}: the sub-items `"$($L.Sub1200)`", `"$($L.SubFull)`"" (($subs -join '|') -eq "$Root > $($L.Sub1200)|$Root > $($L.SubFull)") ($subs -join '; ')
}

# No item (three tries: the package's item might not load on the first one).
function Test-NoItem([string[]]$Paths, [string]$What) {
    $hit = @()
    foreach ($try in 1..3) { $hit += @([VcMenuTest.Shell]::List($Paths, $false) | Where-Object { $_ -match $Ours }) }
    Check "${What}: no item" (-not $hit.Count) ($hit -join '; ')
}

# Clicks a sub-item in the menu of the selection and answers in the batch file's window that opens, like a person.
function Invoke-Sub([string[]]$Paths, [string]$Root, [string]$Sub, [string]$Bat) {
    $r = [VcMenuTest.Shell]::Invoke($Paths, $false, "$Root > $Sub")
    Check "`"$Sub`": the item is clicked" ($r -eq 'ok') $r
    $t0 = Get-Date
    do {
        Start-Sleep -Milliseconds 300
        $p = @(Get-CimInstance Win32_Process -Filter "Name='cmd.exe'" | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($Paths[0]) })
    } while (-not $p.Count -and ((Get-Date) - $t0).TotalSeconds -lt 20)
    $want = "\$Bat`" " + (($Paths | ForEach-Object { "`"$_`"" }) -join ' ')
    Check "`"$Sub`": a window of $Bat opened with the selection" ($p.Count -eq 1 -and $p[0].CommandLine.Contains($want)) ($p.CommandLine -join '; ')
    if ($p.Count -ne 1) { return }
    if ($Packaged) {
        $owner = Get-Process -Id $p[0].ParentProcessId -ErrorAction SilentlyContinue
        Check "`"$Sub`": the batch file was started by dllhost.exe with VideoConvertMenu.dll" ($owner -and $owner.ProcessName -eq 'dllhost' -and
            @($owner.Modules | Where-Object ModuleName -eq 'VideoConvertMenu.dll').Count -eq 1) $(if ($owner) { $owner.ProcessName })
    }
    $ans = Start-Process powershell.exe -WindowStyle Hidden -PassThru -Wait -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass',
        '-File', "`"$PSScriptRoot\answer_bat.ps1`"", '-ProcessId', $p[0].ProcessId
    Check "`"$Sub`": Enter pressed on both questions in the window, the window closed" ($ans.ExitCode -eq 0) "code $($ans.ExitCode)"
}

# Compressed: HEVC 1200x676 (downscaled) or 1280x720 with the fullres mark (original resolution), the source deleted.
function Test-Done([string]$Src, [string]$Mode) {
    $v = Get-Video ([IO.Path]::ChangeExtension($Src, '.mkv'))
    $ok = $v -and $v.Codec -eq 'hevc' -and -not (Test-Path -LiteralPath $Src)
    if ($Mode -eq '1200') { $ok -and $v.W -eq 1200 -and $v.H -eq 676 } else { $ok -and $v.W -eq 1280 -and $v.H -eq 720 -and $v.By -like '*fullres*' }
}

try {
    if ($Packaged) { Set-UiLang 'en' }

    Write-Host "== folder: `"$($L.Sub1200)`""
    Test-Menu @($a) $L.Folder 'folder'
    Invoke-Sub @($a) $L.Folder $L.Sub1200 'convert_recursive.bat'
    foreach ($f in 'top', 'subfolder\deep') { Check "1200: $f.mkv - HEVC 1200x676, the source deleted" (Test-Done "$a\$f.mp4" '1200') '' }

    Write-Host "== folder: `"$($L.SubFull)`""
    Invoke-Sub @($b) $L.Folder $L.SubFull 'convert_fullres_recursive.bat'
    foreach ($f in 'top', 'subfolder\deep') { Check "original: $f.mkv - HEVC 1280x720, the fullres mark, the source deleted" (Test-Done "$b\$f.mp4" 'full') '' }

    if ($Packaged) {
        Write-Host "== one video file: `"$($L.Sub1200)`""
        Test-Menu @("$c\one.mp4") $L.File 'video file'
        Invoke-Sub @("$c\one.mp4") $L.File $L.Sub1200 'convert.bat'
        Check '1200: one.mkv - HEVC 1200x676, the source deleted' (Test-Done "$c\one.mp4" '1200') ''
        Check 'the neighbors are untouched' ((Test-Path -LiteralPath "$c\two.mp4") -and (Test-Path -LiteralPath "$c\neighbor.mp4") -and
            -not (Test-Path -LiteralPath "$c\two.mkv") -and -not (Test-Path -LiteralPath "$c\neighbor.mkv")) ''

        Write-Host "== two video files (MP4 and MOV): `"$($L.SubFull)`""
        Test-Menu @("$c\two.mp4", "$c\three.mov") $L.Two 'two video files'
        Invoke-Sub @("$c\two.mp4", "$c\three.mov") $L.Two $L.SubFull 'convert_fullres.bat'
        foreach ($f in 'two.mp4', 'three.mov') { Check "original: $f -> HEVC 1280x720, the fullres mark, the source deleted" (Test-Done "$c\$f" 'full') '' }
        Check 'neighbor.mp4 is untouched' ((Test-Path -LiteralPath "$c\neighbor.mp4") -and -not (Test-Path -LiteralPath "$c\neighbor.mkv")) ''

        Write-Host '== not a video'
        Test-NoItem @("$c\note.txt") 'a text file'
        Test-NoItem @("$c\neighbor.mp4", "$c\note.txt") 'a video together with a text file'

        Write-Host '== Russian interface: the titles and a run'
        Set-UiLang 'ru'
        $L = $Text.ru
        Test-Menu @($b) $L.Folder 'folder (ru)'
        Test-Menu @("$c\neighbor.mp4", "$c\last.mp4") $L.Two 'two video files (ru)'
        Test-Menu @("$c\last.mp4") $L.File 'video file (ru)'
        Invoke-Sub @("$c\last.mp4") $L.File $L.Sub1200 'convert.bat'
        Check '1200: last.mkv - HEVC 1200x676, the source deleted' (Test-Done "$c\last.mp4" '1200') ''
        $log = [IO.File]::ReadAllText("$c\convert-log.txt", [Text.Encoding]::UTF8)
        Check 'the log of this run is in Russian' ($log -match '==== запуск: без подпапок') $log
        $L = $Text.en
        Set-UiLang 'en'
    } else {
        Write-Host '== video files: skipped - the registry item exists for folders only (files go through "Send to")'
    }

    Write-Host '== the menu of the empty space inside a folder: no item'
    Check 'no item in the empty-space menu' (-not @([VcMenuTest.Shell]::List(@($b), $true) | Where-Object { $_ -match $Ours }).Count) ''
} finally {
    Set-UiLang $origLang
}

Write-Host '== "Send to"'
$sendTo = [Environment]::GetFolderPath('SendTo')
$sh = New-Object -ComObject WScript.Shell
$name = if ($origLang -eq 'ru') { $Text.ru.SendTo } else { $Text.en.SendTo }    # the shortcuts are named in the language of the install
$lnk = Join-Path $sendTo "$name.lnk"
Check "`"$name`" points to convert_fullres.bat" ((Test-Path -LiteralPath $lnk) -and
    $sh.CreateShortcut($lnk).TargetPath -ieq (Join-Path $root 'convert_fullres.bat')) $lnk

Write-Host ''
if ($fails) { Write-Host "RESULT: $fails failed" -ForegroundColor Red; exit 1 }
Write-Host 'RESULT: all passed' -ForegroundColor Green
