# Tests VideoConvertMenu.dll (the item for the new Windows 11 menu) right in this process, without installing it:
# the DLL is loaded from shellext\package, the object is created through its DllGetClassObject - the way Explorer does it.
# Checked: the titles for different selections in both languages, the icon, the submenu, hiding for anything
# but folders and videos, and running the batch files: on folders - with subfolders, on files - only them,
# hundreds of files - through a list.
# Run after shellext\build.ps1:
#   powershell -STA -ExecutionPolicy Bypass -File tests\shellext_test.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'common.ps1')
$dll  = Join-Path $root 'shellext\package\VideoConvertMenu.dll'
$work = Join-Path $root 'tests\_work\shellext'
if (-not (Test-Path -LiteralPath $dll)) { throw "No $dll - run shellext\build.ps1 first" }

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

namespace VcExtTest {
  [ComImport, Guid("00000001-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface IClassFactory {
    [PreserveSig] int CreateInstance(IntPtr outer, ref Guid riid, out IntPtr ppv);
    [PreserveSig] int LockServer(bool lockIt);
  }
  [ComImport, Guid("a08ce4d0-fa25-44ab-b57c-c7b1c323e0b9"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface IExplorerCommand {
    [PreserveSig] int GetTitle(IntPtr items, out IntPtr name);
    [PreserveSig] int GetIcon(IntPtr items, out IntPtr icon);
    [PreserveSig] int GetToolTip(IntPtr items, out IntPtr tip);
    [PreserveSig] int GetCanonicalName(out Guid id);
    [PreserveSig] int GetState(IntPtr items, int okToBeSlow, out uint state);
    [PreserveSig] int Invoke(IntPtr items, IntPtr bindCtx);
    [PreserveSig] int GetFlags(out uint flags);
    [PreserveSig] int EnumSubCommands(out IntPtr ppEnum);
  }
  [ComImport, Guid("a88826f8-186f-4987-aade-ea0cef8fbfe8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface IEnumExplorerCommand {
    [PreserveSig] int Next(uint celt, [Out, MarshalAs(UnmanagedType.LPArray, SizeParamIndex = 0)] IntPtr[] cmds, out uint fetched);
    [PreserveSig] int Skip(uint celt);
    [PreserveSig] int Reset();
    [PreserveSig] int Clone(out IntPtr ppEnum);
  }

  // A wrapper: PowerShell sees a COM object as __ComObject and does not call the interface methods by itself.
  public class Cmd {
    readonly IExplorerCommand c;
    public Cmd(IExplorerCommand c) { this.c = c; }
    public string Title(IntPtr items) { IntPtr p; c.GetTitle(items, out p); return Ext.Str(p); }
    public string Icon() { IntPtr p; c.GetIcon(IntPtr.Zero, out p); return Ext.Str(p); }
    public uint Flags() { uint f; c.GetFlags(out f); return f; }
    public uint State(IntPtr items) { uint s = 99; c.GetState(items, 1, out s); return s; }
    public int Invoke(IntPtr items) { return c.Invoke(items, IntPtr.Zero); }
    public Cmd[] Subs() {
      IntPtr pe;
      int hr = c.EnumSubCommands(out pe);
      if (hr != 0) throw new COMException("EnumSubCommands", hr);
      IEnumExplorerCommand e = (IEnumExplorerCommand)Marshal.GetObjectForIUnknown(pe);
      Marshal.Release(pe);
      IntPtr[] buf = new IntPtr[8];
      uint got;
      e.Next(8, buf, out got);
      Cmd[] res = new Cmd[got];
      for (int i = 0; i < got; i++) { res[i] = new Cmd((IExplorerCommand)Marshal.GetObjectForIUnknown(buf[i])); Marshal.Release(buf[i]); }
      return res;
    }
  }

  public static class Ext {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr LoadLibraryW(string path);
    [DllImport("kernel32.dll", CharSet = CharSet.Ansi)] static extern IntPtr GetProcAddress(IntPtr h, string name);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHParseDisplayName(string name, IntPtr pbc, out IntPtr pidl, uint sfgaoIn, out uint sfgaoOut);
    [DllImport("shell32.dll")] static extern int SHCreateShellItemArrayFromIDLists(uint cidl, IntPtr[] pidls, out IntPtr array);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)] delegate int GetClassObjectFn(ref Guid clsid, ref Guid riid, out IntPtr ppv);

    static IntPtr lib = IntPtr.Zero;

    public static Cmd Root(string dll, string clsid) {
      if (lib == IntPtr.Zero) lib = LoadLibraryW(dll);
      if (lib == IntPtr.Zero) throw new Exception("LoadLibrary " + Marshal.GetLastWin32Error());
      GetClassObjectFn get = (GetClassObjectFn)Marshal.GetDelegateForFunctionPointer(GetProcAddress(lib, "DllGetClassObject"), typeof(GetClassObjectFn));
      Guid cls = new Guid(clsid), iidFactory = typeof(IClassFactory).GUID, iidCmd = typeof(IExplorerCommand).GUID;
      IntPtr p;
      int hr = get(ref cls, ref iidFactory, out p);
      if (hr != 0) throw new COMException("DllGetClassObject", hr);
      IClassFactory f = (IClassFactory)Marshal.GetObjectForIUnknown(p);
      Marshal.Release(p);
      hr = f.CreateInstance(IntPtr.Zero, ref iidCmd, out p);
      if (hr != 0) throw new COMException("CreateInstance", hr);
      IExplorerCommand c = (IExplorerCommand)Marshal.GetObjectForIUnknown(p);
      Marshal.Release(p);
      return new Cmd(c);
    }

    // The factory must refuse a foreign CLSID (CLASS_E_CLASSNOTAVAILABLE).
    public static int Foreign(string clsid) {
      GetClassObjectFn get = (GetClassObjectFn)Marshal.GetDelegateForFunctionPointer(GetProcAddress(lib, "DllGetClassObject"), typeof(GetClassObjectFn));
      Guid cls = new Guid(clsid), iid = typeof(IClassFactory).GUID;
      IntPtr p;
      return get(ref cls, ref iid, out p);
    }

    public static IntPtr Items(string[] paths) {
      IntPtr[] pidls = new IntPtr[paths.Length];
      for (int i = 0; i < paths.Length; i++) {
        uint o;
        int hr = SHParseDisplayName(paths[i], IntPtr.Zero, out pidls[i], 0, out o);
        if (hr != 0) throw new COMException("SHParseDisplayName " + paths[i], hr);
      }
      IntPtr arr;
      int r = SHCreateShellItemArrayFromIDLists((uint)paths.Length, pidls, out arr);
      if (r != 0) throw new COMException("SHCreateShellItemArrayFromIDLists", r);
      return arr;
    }

    public static string Str(IntPtr p) {
      if (p == IntPtr.Zero) return null;
      string s = Marshal.PtrToStringUni(p);
      Marshal.FreeCoTaskMem(p);
      return s;
    }
  }
}
'@

function Items([string[]]$Paths) { [VcExtTest.Ext]::Items($Paths) }
# A video: 1200x676 (downscaled) or 1280x720 with the fullres mark (original resolution), the source deleted
function Test-Done([string]$Mp4, [string]$Mode) {
    $v = Get-Video ([IO.Path]::ChangeExtension($Mp4, '.mkv'))
    if (-not $v -or (Test-Path -LiteralPath $Mp4)) { return $false }
    if ($Mode -eq '1200') { return $v.W -eq 1200 -and $v.H -eq 676 }
    return $v.W -eq 1280 -and $v.H -eq 720 -and $v.By -like '*fullres*'
}
function Test-Untouched([string]$Mp4) {
    (Test-Path -LiteralPath $Mp4) -and -not (Test-Path -LiteralPath ([IO.Path]::ChangeExtension($Mp4, '.mkv')))
}

$clsid = '11b42782-37ea-413d-b76c-a919d47ef522'
if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
# Non-ASCII and special characters in the names on purpose
$a  = Join-Path $work 'one & [folder] 100% ёлки'
$b1 = Join-Path $work 'two\first'
$b2 = Join-Path $work 'two\second'
$c  = Join-Path $work 'files'
$e  = Join-Path $work 'together'
$g  = Join-Path $work 'many'
New-Sample (Join-Path $a 'top.mp4'); New-Sample (Join-Path $a 'subfolder\deep.mp4')
New-Sample (Join-Path $b1 'clip.mp4'); New-Sample (Join-Path $b2 'clip.mp4')
foreach ($n in 'one', 'two', 'three', 'neighbor', 'subfolder\deep') { New-Sample (Join-Path $c "$n.mp4") }
New-Sample (Join-Path $e 'folder\clip.mp4'); New-Sample (Join-Path $e 'folder\subfolder\deep.mp4')
New-Sample (Join-Path $e 'single.mp4'); New-Sample (Join-Path $e 'neighbor.mp4')
New-Sample (Join-Path $work 'other\stream.ts')
[IO.File]::WriteAllText((Join-Path $work 'other\code.ts'), "export const answer = 42;`r`n")
[IO.File]::WriteAllText((Join-Path $work 'other\note.txt'), 'text')
Compress-Archive -LiteralPath (Join-Path $work 'other\note.txt') -DestinationPath (Join-Path $work 'other\archive.zip')
# Forty files with long names (paths of 225 characters, Cyrillic too): they do not fit into a command line
# (up to 8000 characters) and go as a list
New-Sample (Join-Path $g 'sample.tmp.mp4')
$fill = 'длинное название long video name ' * 10
$long = @(1..40 | ForEach-Object { Join-Path $g (('{0:D2} ' -f $_) + $fill.Substring(0, 225 - $g.Length - 1 - 3 - 4).Trim() + '.mp4') })
foreach ($p in $long) { Copy-Item -LiteralPath (Join-Path $g 'sample.tmp.mp4') -Destination $p }
Remove-Item -LiteralPath (Join-Path $g 'sample.tmp.mp4')
$env:VC_YES = '1'; $env:VC_NOPAUSE = '1'    # the batch file inherits the environment: no question and no pause
Remove-Item Env:VC_LANG -ErrorAction SilentlyContinue   # the language comes from the setting, like from the real menu

$origLang = Get-UiLang
try {
    $cmd = [VcExtTest.Ext]::Root($dll, $clsid)
    $titles = @{
        en = @('Compress all videos in folder and subfolders', 'Compress all videos in folders and subfolders', 'Compress video',
               'Compress 3 videos', 'Compress videos and folders with subfolders', 'Downscale to 1200 px wide|Keep original resolution')
        ru = @('Сжать все видео в папке и подпапках', 'Сжать все видео в папках и подпапках', 'Сжать видео',
               'Сжать 3 видео', 'Сжать видео и папки с подпапками', 'Уменьшить до 1200 по ширине|В исходном разрешении')
    }
    foreach ($lang in 'en', 'ru', '') {
        Set-UiLang $lang
        $want = $titles[$(if ($lang) { $lang } else { 'en' })]
        $label = if ($lang) { $lang } else { 'not set - English' }
        Write-Host "== the item and the submenu, language: $label"
        $k = 0
        foreach ($sel in @(@($a), @($b1, $b2), @("$c\one.mp4"), @("$c\one.mp4", "$c\two.mp4", "$c\three.mp4"), @("$e\folder", "$e\single.mp4"))) {
            $title = $cmd.Title((Items $sel))
            Check "title: $($sel.Count) selected - `"$($want[$k])`"" ($title -eq $want[$k]) $title
            $k++
        }
        $subTitles = @($cmd.Subs() | ForEach-Object { $_.Title([IntPtr]::Zero) }) -join '|'
        Check "sub-items: $($want[5])" ($subTitles -eq $want[5]) $subTitles
    }
    Set-UiLang 'en'

    $icon = $cmd.Icon()
    Check 'icon: imageres.dll,-189' ($icon -like '*\System32\imageres.dll,-189') $icon
    $f = $cmd.Flags()
    Check 'the "has a submenu" flag' ($f -eq 1) $f
    $subs = $cmd.Subs()
    Check 'a foreign CLSID is refused' ([VcExtTest.Ext]::Foreign('00000000-0000-0000-0000-000000000001') -eq -2147221231) ''   # 0x80040111

    Write-Host '== visibility'
    foreach ($t in @(
            @(@($a), 0, 'a folder on a disk'),
            @(@("$c\one.mp4"), 0, 'a video file'),
            @(@("$c\one.mp4", "$c\two.mp4", $a), 0, 'video files and a folder'),
            @(@("$work\other\stream.ts"), 0, '.ts with video (MPEG-TS)'),
            @(@("$work\other\code.ts"), 2, '.ts with text (TypeScript)'),
            @(@("$work\other\note.txt"), 2, 'not a video'),
            @(@("$c\one.mp4", "$work\other\note.txt"), 2, 'a video together with a non-video'),
            @(@("$work\other\archive.zip"), 2, 'a zip (a folder for the shell, too)'),
            @(@('::{20D04FE0-3AEA-1069-A2D8-08002B30309D}'), 2, '"This PC"'))) {
        $st = $cmd.State((Items $t[0]))
        Check ("{0} - the item is {1}" -f $t[2], $(if ($t[1] -eq 0) { 'shown' } else { 'hidden' })) ($st -eq $t[1]) $st
    }

    Write-Host '== "Downscale to 1200 px wide" on one folder'
    $hr = $subs[0].Invoke((Items @($a)))
    Check 'started' ($hr -eq 0) ('0x{0:X8}' -f $hr)
    Check 'the batch file finished' (Wait-Bat $a) ''
    Check 'batch file: convert_recursive.bat' ($BatLine.Contains("\convert_recursive.bat`" `"$a`"")) $BatLine
    foreach ($n in 'top', 'subfolder\deep') { Check "1200: $n.mkv - 1200x676, the source deleted" (Test-Done "$a\$n.mp4" '1200') '' }

    Write-Host '== "Keep original resolution" on two folders at once'
    $hr = $subs[1].Invoke((Items @($b1, $b2)))
    Check 'started' ($hr -eq 0) ('0x{0:X8}' -f $hr)
    Check 'the batch file finished (one for both folders)' (Wait-Bat $b2) ''
    Check 'batch file: convert_fullres_recursive.bat' ($BatLine.Contains("\convert_fullres_recursive.bat`" `"$b1`" `"$b2`"")) $BatLine
    foreach ($d in $b1, $b2) { Check "original: $(Split-Path -Leaf $d)\clip.mkv - 1280x720, the fullres mark" (Test-Done "$d\clip.mp4" 'full') '' }

    Write-Host '== "Downscale to 1200 px wide" on two files: only they are compressed'
    $hr = $subs[0].Invoke((Items @("$c\one.mp4", "$c\two.mp4")))
    Check 'started' ($hr -eq 0) ('0x{0:X8}' -f $hr)
    Check 'the batch file finished' (Wait-Bat $c) ''
    Check 'batch file: convert.bat with two files' ($BatLine.Contains("\convert.bat`" `"$c\one.mp4`" `"$c\two.mp4`"")) $BatLine
    foreach ($n in 'one', 'two') { Check "1200: $n.mkv - 1200x676, the source deleted" (Test-Done "$c\$n.mp4" '1200') '' }
    foreach ($n in 'three', 'neighbor', 'subfolder\deep') { Check "not selected $n.mp4 is untouched" (Test-Untouched "$c\$n.mp4") '' }

    Write-Host '== "Keep original resolution" on one file (Russian interface)'
    Set-UiLang 'ru'
    $hr = $subs[1].Invoke((Items @("$c\three.mp4")))
    Check 'started' ($hr -eq 0) ('0x{0:X8}' -f $hr)
    Check 'the batch file finished' (Wait-Bat "$c\three.mp4") ''
    Check 'batch file: convert_fullres.bat' ($BatLine.Contains("\convert_fullres.bat`" `"$c\three.mp4`"")) $BatLine
    Check 'original: three.mkv - 1280x720, the fullres mark' (Test-Done "$c\three.mp4" 'full') ''
    Check 'neighbor.mp4 is untouched' (Test-Untouched "$c\neighbor.mp4") ''
    $log = [IO.File]::ReadAllText("$c\convert-log.txt", [Text.Encoding]::UTF8)
    Check 'the log of the Russian run is in Russian' ($log -match '==== запуск: ' -and $log -match '==== итог: Готово за') $log
    Set-UiLang 'en'

    Write-Host '== a folder and a file together'
    $hr = $subs[0].Invoke((Items @("$e\folder", "$e\single.mp4")))
    Check 'started' ($hr -eq 0) ('0x{0:X8}' -f $hr)
    Check 'the batch file finished' (Wait-Bat $e) ''
    Check 'batch file: convert_recursive.bat (there is a folder)' ($BatLine.Contains("\convert_recursive.bat`" `"$e\folder`" `"$e\single.mp4`"")) $BatLine
    foreach ($n in 'folder\clip', 'folder\subfolder\deep', 'single') { Check "1200: $n.mkv" (Test-Done "$e\$n.mp4" '1200') '' }
    Check 'neighbor.mp4 is untouched' (Test-Untouched "$e\neighbor.mp4") ''

    Write-Host '== 40 files with long names: a list instead of the command line'
    $hr = $subs[0].Invoke((Items $long))
    Check 'started' ($hr -eq 0) ('0x{0:X8}' -f $hr)
    Check 'the batch file finished' (Wait-Bat 'video-convert-list-' 600) ''
    $list = [regex]::Match($BatLine, '"@([^"]+)"').Groups[1].Value
    Check 'batch file: convert.bat with an "@file" list' ($BatLine.Contains('\convert.bat" "@') -and $list -like '*\video-convert-list-*.txt') $BatLine
    Check 'the temporary list is deleted' ($list -and -not (Test-Path -LiteralPath $list)) $list
    $done = @($long | Where-Object { Test-Done $_ '1200' }).Count
    Check 'all 40 are compressed' ($done -eq 40) "compressed: $done"
} finally {
    Set-UiLang $origLang
}

Write-Host ''
if ($fails) { Write-Host "RESULT: $fails failed" -ForegroundColor Red; exit 1 }
Write-Host 'RESULT: all passed' -ForegroundColor Green
