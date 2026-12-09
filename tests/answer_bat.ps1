# Answers in the batch file's window the way a person would: waits for "Press Enter to start" on the screen and presses Enter,
# then waits for "press any key" at the end and presses Enter once more.
# Needed for the menu items: from the package the batch file is started by dllhost.exe, so the test's environment (VC_YES, VC_NOPAUSE)
# does not reach it. The helper briefly attaches to the batch file's console, reads the screen and writes the input.
#   answer_bat.ps1 -ProcessId <cmd.exe of the batch file> [-Timeout 600] [-Log file]
# Exit code: 0 - answered both questions and the window closed; 10/11 - the window closed earlier; 99 - gave up waiting.
# -Log - what was on the screen at every look (to sort things out if something goes wrong).
param([Parameter(Mandatory)][int]$ProcessId, [int]$Timeout = 600, [string]$Log = '')

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;

namespace VcAnswer {
  public static class Con {
    [DllImport("kernel32.dll")] public static extern bool FreeConsole();
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool AttachConsole(uint pid);
    public static int LastError;
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr CreateFileW(string name, uint access, uint share, IntPtr sa, uint disposition, uint flags, IntPtr template);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);

    [StructLayout(LayoutKind.Sequential)] struct COORD { public short X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct SMALL_RECT { public short Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] struct SCREEN_INFO { public COORD Size, Cursor; public ushort Attributes; public SMALL_RECT Window; public COORD MaxSize; }
    [DllImport("kernel32.dll")] static extern bool GetConsoleScreenBufferInfo(IntPtr h, out SCREEN_INFO info);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    static extern bool ReadConsoleOutputCharacterW(IntPtr h, StringBuilder text, uint length, COORD from, out uint read);

    [StructLayout(LayoutKind.Explicit, CharSet = CharSet.Unicode)]
    struct INPUT_RECORD {
      [FieldOffset(0)] public ushort EventType;     // 1 - KEY_EVENT
      [FieldOffset(4)] public int KeyDown;
      [FieldOffset(8)] public ushort RepeatCount;
      [FieldOffset(10)] public ushort VirtualKeyCode;
      [FieldOffset(12)] public ushort VirtualScanCode;
      [FieldOffset(14)] public char UnicodeChar;
      [FieldOffset(16)] public uint ControlKeyState;
    }
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    static extern bool WriteConsoleInputW(IntPtr h, INPUT_RECORD[] records, uint count, out uint written);

    const uint GENERIC_RW = 0xC0000000, SHARE_RW = 3, OPEN_EXISTING = 3;
    static readonly IntPtr Bad = new IntPtr(-1);

    // The last 60 lines of the screen up to the cursor; null - the process's console is gone.
    public static string Screen(uint pid) {
      if (!AttachConsole(pid)) { LastError = Marshal.GetLastWin32Error(); return null; }
      try {
        IntPtr h = CreateFileW("CONOUT$", GENERIC_RW, SHARE_RW, IntPtr.Zero, OPEN_EXISTING, 0, IntPtr.Zero);
        if (h == Bad) return "";
        try {
          SCREEN_INFO si;
          if (!GetConsoleScreenBufferInfo(h, out si)) return "";
          int top = Math.Max(0, si.Cursor.Y - 60);
          uint len = (uint)(si.Size.X * (si.Cursor.Y - top + 1));
          StringBuilder sb = new StringBuilder((int)len);
          uint read;
          COORD from = new COORD(); from.X = 0; from.Y = (short)top;
          return ReadConsoleOutputCharacterW(h, sb, len, from, out read) ? sb.ToString(0, (int)Math.Min(read, (uint)sb.Length)) : "";
        } finally { CloseHandle(h); }
      } finally { FreeConsole(); }
    }

    public static bool Enter(uint pid) {
      if (!AttachConsole(pid)) return false;
      try {
        IntPtr h = CreateFileW("CONIN$", GENERIC_RW, SHARE_RW, IntPtr.Zero, OPEN_EXISTING, 0, IntPtr.Zero);
        if (h == Bad) return false;
        try {
          INPUT_RECORD[] keys = new INPUT_RECORD[2];
          for (int i = 0; i < 2; i++) {
            keys[i].EventType = 1; keys[i].KeyDown = i == 0 ? 1 : 0; keys[i].RepeatCount = 1;
            keys[i].VirtualKeyCode = 0x0D; keys[i].VirtualScanCode = 0x1C; keys[i].UnicodeChar = '\r';
          }
          uint written;
          return WriteConsoleInputW(h, keys, 2, out written) && written == 2;
        } finally { CloseHandle(h); }
      } finally { FreeConsole(); }
    }
  }
}
'@

function Write-Log([string]$Text) {
    if ($Log) { Add-Content -LiteralPath $Log -Encoding UTF8 -Value ('{0:HH:mm:ss.fff} {1}' -f (Get-Date), $Text) }
}

[void][VcAnswer.Con]::FreeConsole()     # one can attach to another console only after detaching from one's own
# the question must be the last thing printed (the cursor right after it): old text on the screen does not count
$prompts = '(Enter to start|Enter - начать).{0,60}$', '(any key|любую клавишу).{0,40}$'   # English or Russian interface and Windows
$stage = 0
$deadline = (Get-Date).AddSeconds($Timeout)
while ((Get-Date) -lt $deadline) {
    $screen = [VcAnswer.Con]::Screen($ProcessId)
    if ($null -eq $screen) {
        if (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue) {    # the process is alive - could not attach, try again
            Write-Log "stage $stage, cannot attach to the console: error $([VcAnswer.Con]::LastError)"
            Start-Sleep -Milliseconds 500
            continue
        }
        Write-Log "stage $stage, the window closed"
        exit $(if ($stage -ge $prompts.Count) { 0 } else { 10 + $stage })
    }
    $tail = ($screen.Substring([Math]::Max(0, $screen.Length - 300)) -replace '\s+', ' ').Trim()
    Write-Log "stage ${stage}: ...$tail"
    if ($stage -lt $prompts.Count -and $tail -match $prompts[$stage]) {
        if ([VcAnswer.Con]::Enter($ProcessId)) { $stage++; Write-Log "pressed Enter, stage $stage" }
    }
    Start-Sleep -Milliseconds 500
}
Write-Log 'gave up waiting'
exit 99
