@echo off
setlocal
rem ==========================================================================
rem  convert_force.bat - re-encodes videos to HEVC at a smaller resolution.
rem  FORCED: all videos in THIS folder without subfolders, including already compressed and compact ones.
rem  Variants: convert.bat - this folder; convert_recursive.bat - with subfolders;
rem  convert_force.bat - this folder, forced, including already compressed and compact videos;
rem  convert_fullres.bat, convert_fullres_recursive.bat - the same, but the resolution is kept.
rem  The result goes next to the source (name.mkv); it is verified, and only then the source is deleted.
rem  Drop folders or files onto this file to process only them.
rem  Docs: README next to this file and https://github.com/megarohas/right-click-video-compressor
rem ==========================================================================
rem  Settings:
rem    WIDTH   - frame width, the height follows the aspect ratio; smaller videos are not upscaled;
rem              0 = keep the resolution
rem    CQ      - quality: a lower number gives a better picture and a bigger file
rem    TENBIT  - 1 = 10-bit HEVC: a smaller file at the same quality; 0 = 8-bit
rem    MINSAVE - if the result is not smaller than the source by at least this many percent,
rem              the result is thrown away and the source is kept
rem    RECURSE - 0 = this folder only, 1 = with subfolders
rem    FORCE   - 1 = forced: do not skip already compressed, compact and listed in convert-skip.txt
rem              videos; the result replaces the source unless it is bigger
rem  Interface language: English; Russian with the VC_LANG=ru variable (install.cmd sets it when you pick Russian).
set "VC_WIDTH=1200"
set "VC_CQ=26"
set "VC_TENBIT=1"
set "VC_MINSAVE=10"
set "VC_RECURSE=0"
set "VC_FORCE=1"
rem ==========================================================================
set "VC_SELF=%~f0"
set "VC_HOME=%~dp0"
set "VC_ARGC=0"
:vc_args
if "%~1"=="" goto vc_run
set /a VC_ARGC+=1
set "VC_ARG%VC_ARGC%=%~1"
shift
goto vc_args
:vc_run
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=[IO.File]::ReadAllText($env:VC_SELF,[Text.Encoding]::UTF8); iex $s.Substring($s.IndexOf('#'+'#PS'+'#'+'#'))"
set "VC_RC=%errorlevel%"
if not defined VC_NOPAUSE pause
exit /b %VC_RC%
##PS##
# From here on - the PowerShell script itself; the batch part above only passes the settings and paths to it.
$ErrorActionPreference = 'Stop'
$Utf8 = New-Object System.Text.UTF8Encoding $false
try { [Console]::OutputEncoding = $Utf8 } catch { }
$Inv      = [Globalization.CultureInfo]::InvariantCulture
$Width    = [int]$env:VC_WIDTH
$KeepRes  = ($Width -le 0)      # 0 - keep the resolution
$Cq       = [int]$env:VC_CQ
$TenBit   = ($env:VC_TENBIT -ne '0')
$MinSave  = [int]$env:VC_MINSAVE
$Recurse  = ($env:VC_RECURSE -eq '1')
$Force    = ($env:VC_FORCE -eq '1')
if ($Force) { $MinSave = 0 }    # forced: any result that is not bigger than the source will do

# Interface language: the VC_LANG variable - ru for Russian, anything else or nothing - English. install.cmd sets it
# for the user when Russian is chosen. T 'English' 'Russian' picks the text.
$UiRu = ([string]$env:VC_LANG).Trim() -ieq 'ru'
function T([string]$En, [string]$Ru) { if ($UiRu) { return $Ru } return $En }

$Exts     = @('.mp4', '.m4v', '.mov', '.qt', '.mkv', '.webm', '.avi', '.divx', '.wmv', '.asf', '.flv', '.f4v',
              '.ts', '.m2ts', '.mts', '.m2t', '.mpg', '.mpeg', '.mpe', '.m2v', '.vob', '.3gp', '.3g2',
              '.ogv', '.ogm', '.rm', '.rmvb', '.mxf', '.dv', '.wtv')
$SkipDirs = @('CacheClip', 'VIDEO_TS', 'BDMV')   # the DaVinci Resolve cache and DVD/Blu-ray structures are left alone
$Compact  = @('hevc', 'av1', 'vp9')               # these codecs are not re-encoded when no wider than WIDTH
$SubCopy  = @('subrip', 'ass', 'ssa', 'webvtt', 'hdmv_pgs_subtitle', 'dvd_subtitle')   # go into MKV as they are
$SubToSrt = @('mov_text', 'eia_608', 'text')                                         # are converted to SRT
$DispFlags = @('default', 'forced', 'hearing_impaired', 'visual_impaired', 'comment', 'original', 'dub',
               'captions', 'descriptions', 'clean_effects', 'lyrics', 'karaoke')
$Tag      = 'video-convert ' + $(if ($KeepRes) { 'fullres' } else { "w$Width" }) + " cq$Cq" + $(if ($TenBit) { ' 10bit' } else { '' })
$SizeText = if ($KeepRes) { T 'original resolution' 'разрешение исходное' } else { (T 'width up to {0}' 'ширина до {0}') -f $Width }
# The mode mark in convert-skip.txt: a file that did not shrink at the original resolution may still shrink downscaled.
# Not the other way round: if it did not shrink even downscaled, it will not at the original resolution either, so
# without downscaling both kinds of entries are skipped, and with downscaling only its own.
$SkipMark = if ($KeepRes) { "`tfullres" } else { '' }
$LogName  = 'convert-log.txt'
$SkipName = 'convert-skip.txt'
$Mode     = if ($Recurse) { T 'with subfolders' 'вместе с подпапками' } else { T 'without subfolders' 'без подпапок' }
if ($Force) { $Mode += (T ', forced' ', принудительно') }

function Say([string]$Text, [string]$Color = 'Gray') { Write-Host $Text -ForegroundColor $Color }

function Format-Size([double]$Bytes) {
    $gb = T 'GB' 'ГБ'; $mb = T 'MB' 'МБ'
    if ([Math]::Abs($Bytes) -ge 1GB) { return ('{0:N1} {1}' -f ($Bytes / 1GB), $gb) }
    if ([Math]::Abs($Bytes) -lt 10MB) { return ('{0:N1} {1}' -f ($Bytes / 1MB), $mb) }
    return ('{0:N0} {1}' -f ($Bytes / 1MB), $mb)
}

function Format-Dur([double]$Sec) {
    $t = [TimeSpan]::FromSeconds([Math]::Max(0, $Sec))
    if ($t.TotalHours -ge 1) { return ((T '{0} h {1} min' '{0} ч {1} мин') -f [int][Math]::Floor($t.TotalHours), $t.Minutes) }
    if ($t.TotalMinutes -ge 1) { return ((T '{0} min {1} s' '{0} мин {1} с') -f $t.Minutes, $t.Seconds) }
    return ((T '{0} s' '{0} с') -f [int][Math]::Ceiling($t.TotalSeconds))
}

# Quoting for the Windows command line (CRT rules: backslashes before a quote are doubled).
function Quote-Arg([string]$A) {
    if ($A -eq '') { return '""' }
    if ($A -notmatch '[\s"]') { return $A }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    $bs = 0
    foreach ($ch in $A.ToCharArray()) {
        if ($ch -eq '\') { $bs++; continue }
        if ($ch -eq '"') { [void]$sb.Append('\' * ($bs * 2 + 1)); [void]$sb.Append('"'); $bs = 0; continue }
        if ($bs) { [void]$sb.Append('\' * $bs); $bs = 0 }
        [void]$sb.Append($ch)
    }
    if ($bs) { [void]$sb.Append('\' * ($bs * 2)) }
    [void]$sb.Append('"')
    return $sb.ToString()
}

function New-Psi([string]$Exe, [string[]]$Argv) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $psi.Arguments = (($Argv | ForEach-Object { Quote-Arg $_ }) -join ' ')
    $psi.UseShellExecute = $false
    $psi.RedirectStandardError = $true
    $psi.StandardErrorEncoding = $Utf8
    return $psi
}

# Runs a program and captures its output (ffprobe, ffmpeg check runs).
function Invoke-Capture([string]$Exe, [string[]]$Argv) {
    $psi = New-Psi $Exe $Argv
    $psi.RedirectStandardOutput = $true
    $psi.StandardOutputEncoding = $Utf8
    $psi.CreateNoWindow = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $errTask = $p.StandardError.ReadToEndAsync()
    $out = $p.StandardOutput.ReadToEnd()
    $p.WaitForExit()
    return [pscustomobject]@{ Code = $p.ExitCode; Out = $out; Err = $errTask.Result }
}

# Encoding: the ffmpeg progress goes to the window as is, the errors are kept for the log.
function Invoke-Live([string[]]$Argv) {
    $p = [System.Diagnostics.Process]::Start((New-Psi $FFMPEG $Argv))
    $buf = New-Object char[] 4096
    $all = New-Object System.Text.StringBuilder
    $last = "`n"
    while (($n = $p.StandardError.Read($buf, 0, $buf.Length)) -gt 0) {
        $chunk = [string]::new($buf, 0, $n)
        [Console]::Write($chunk)
        $last = $chunk[-1]
        if ($all.Length -lt 200000) { [void]$all.Append($chunk) }
    }
    $p.WaitForExit()
    if ($last -ne "`n") { [Console]::WriteLine() }
    $errs = @(($all.ToString() -split "[`r`n]+") | Where-Object { $_.Trim() -and $_ -notmatch '^\s*(frame|size)=' })
    if ($errs.Count -gt 4) { $errs = $errs[-4..-1] }
    return [pscustomobject]@{ Code = $p.ExitCode; Errors = ($errs -join ' | ') }
}

function Get-Info([string]$Path) {
    $r = Invoke-Capture $FFPROBE @('-v', 'error', '-print_format', 'json', '-show_entries',
        ('format=duration:format_tags=CONVERTED_BY,CONVERTED_FROM:' +
         'stream=index,codec_type,codec_name,width,height,pix_fmt,field_order,channels,channel_layout,bit_rate,duration,' +
         'color_primaries,color_transfer,color_space,color_range:stream_tags=DURATION,BPS,BPS-eng,mimetype:' +
         'stream_disposition=attached_pic,' + ($DispFlags -join ',') + ':stream_side_data=side_data_type,dv_profile'),
        $Path)
    if ($r.Code -ne 0 -or -not $r.Out.Trim()) { return $null }
    try { $j = $r.Out | ConvertFrom-Json } catch { return $null }
    $info = [pscustomobject]@{ Video = @(); Audio = @(); Subs = @(); Attach = @(); Duration = 0.0; ConvertedBy = ''; ConvertedFrom = '' }
    foreach ($s in @($j.streams)) {
        if (-not $s) { continue }
        switch ($s.codec_type) {
            'video'      { if (-not ($s.disposition -and $s.disposition.attached_pic -eq 1)) { $info.Video += $s } }  # cover images do not count
            'audio'      { $info.Audio += $s }
            'subtitle'   { $info.Subs += $s }
            'attachment' { if ($s.tags -and $s.tags.mimetype) { $info.Attach += $s } }   # fonts for ASS and the like
        }
    }
    if ($j.format -and $j.format.duration) { try { $info.Duration = [double]::Parse([string]$j.format.duration, $Inv) } catch { } }
    if ($j.format -and $j.format.tags) {
        foreach ($t in $j.format.tags.PSObject.Properties) {
            if ($t.Name -ieq 'CONVERTED_BY')   { $info.ConvertedBy = [string]$t.Value }
            if ($t.Name -ieq 'CONVERTED_FROM') { $info.ConvertedFrom = [string]$t.Value }
        }
    }
    return $info
}

function Get-StreamDur($S) {
    if (-not $S) { return 0.0 }
    if ($S.duration) { try { return [double]::Parse([string]$S.duration, $Inv) } catch { } }
    if ($S.tags) {
        foreach ($t in $S.tags.PSObject.Properties) {
            if ($t.Name -like 'DURATION*' -and [string]$t.Value -match '^(\d+):(\d+):(\d+(\.\d+)?)$') {
                return [int]$Matches[1] * 3600 + [int]$Matches[2] * 60 + [double]::Parse($Matches[3], $Inv)
            }
        }
    }
    return 0.0
}

function Get-StreamRate($S) {
    if ($S.bit_rate) { try { return [int64]$S.bit_rate } catch { } }
    if ($S.tags) { foreach ($t in $S.tags.PSObject.Properties) { if ($t.Name -like 'BPS*') { try { return [int64]$t.Value } catch { } } } }
    return 0L
}

# A drive root, a network share root and system folders are never processed as a whole.
function Test-Forbidden([string]$Path) {
    $full = [IO.Path]::GetFullPath($Path).TrimEnd('\')
    if ($full -match '^[A-Za-z]:$' -or $full -match '^\\\\[^\\]+\\[^\\]+$') { return $true }
    foreach ($bad in @($env:windir, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData)) {
        if ($bad -and ($full + '\').StartsWith($bad.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

# A macOS helper file "._name" (AppleDouble): a Mac puts one next to every file it copies to a Windows drive.
# 4 KB of metadata with the same extension as the video, but no video inside. Recognized by its signature.
function Test-AppleDouble([IO.FileInfo]$F) {
    if (-not $F.Name.StartsWith('._')) { return $false }
    try {
        $fs = [IO.File]::OpenRead($F.FullName)
        try { $b = New-Object byte[] 4; $n = $fs.Read($b, 0, 4) } finally { $fs.Dispose() }
        return ($n -eq 4 -and $b[0] -eq 0 -and $b[1] -eq 5 -and $b[2] -eq 0x16 -and ($b[3] -eq 7 -or $b[3] -eq 0))
    } catch { return $false }
}

# The video files of a folder (and its subfolders). Links/junctions, hidden and system files and folders,
# macOS helper files, folders starting with a dot, the Resolve cache and disc structures are left alone.
function Get-Videos([string]$Dir, [bool]$Deep) {
    $stack = New-Object System.Collections.Generic.Stack[string]
    $stack.Push($Dir)
    $skipAttr = [IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System
    while ($stack.Count -gt 0) {
        $d = $stack.Pop()
        try {
            $di = New-Object System.IO.DirectoryInfo $d
            foreach ($f in @($di.GetFiles() | Sort-Object Name)) {
                if ($Exts -contains $f.Extension.ToLowerInvariant() -and -not ($f.Attributes -band $skipAttr) -and
                    -not (Test-AppleDouble $f)) { $f }
            }
            if ($Deep) {
                foreach ($s in @($di.GetDirectories() | Sort-Object Name -Descending)) {
                    if ($s.Attributes -band $skipAttr) { continue }
                    if ($s.Name.StartsWith('.') -or $SkipDirs -contains $s.Name) { continue }
                    $stack.Push($s.FullName)
                }
            }
        } catch { Say ((T 'Cannot open the folder: {0} ({1})' 'Не открыть папку: {0} ({1})') -f $d, $_.Exception.Message) Yellow }
    }
}

# Audio: AAC stereo/5.1 up to ~192k is copied as is, the rest goes to AAC 192k with a standard
# channel layout (mono/stereo/5.1); otherwise the AAC encoder fails on tracks without a layout
# ("6 channels") or writes a non-standard PCE.
function Get-AudioArgs($Au, [int]$K, [bool]$AllowCopy) {
    $ch = 0
    if ($Au.channels) { $ch = [int]$Au.channels }
    $lay = [string]$Au.channel_layout
    $known = $lay -and $lay -ne 'unknown' -and $lay -notmatch 'channels'
    if ($AllowCopy -and $Au.codec_name -eq 'aac' -and (Get-StreamRate $Au) -le 200000 -and
        (($ch -ge 1 -and $ch -le 2) -or $lay -eq '5.1')) {
        return @("-c:a:$K", 'copy')
    }
    $a = @("-c:a:$K", 'aac', "-b:a:$K", '192k')
    if ($ch -le 0) { return $a }
    $target = if ($ch -eq 1) { 'mono' } elseif ($ch -le 4) { 'stereo' } else { '5.1' }
    $default = @{ 1 = 'mono'; 2 = 'stereo'; 3 = '3.0'; 4 = 'quad'; 5 = '5.0'; 6 = '5.1'; 7 = '6.1'; 8 = '7.1' }[$ch]
    if ($known) { $flt = "aformat=channel_layouts=$target" }
    elseif ($default) { $flt = "channelmap=channel_layout=$default,aformat=channel_layouts=$target" }
    else { $flt = 'pan=stereo|c0=c0|c1=c1' }
    return $a + @("-filter:a:$K", $flt)
}

# Track flags (default, forced, hearing impaired...) exactly as in the source. Set explicitly, because
# otherwise ffmpeg marks the first subtitles as default on its own and the player turns them on.
function Get-Disp($S) {
    $on = @($DispFlags | Where-Object { $S.disposition -and $S.disposition.$_ -eq 1 })
    if ($on.Count) { return ($on -join '+') }
    return '0'
}

# Levels: 0 - decoding on the GPU, AAC audio is copied;
# 1 - decoding on the CPU, tolerant to errors and broken timestamps, all audio is re-encoded;
# 2 - the same, but encoding on the CPU (x265): for what NVENC does not take.
# Subtitles (all tracks, with languages and flags) and attached fonts are kept at every level.
function Build-Args($Job, [string]$Out, [int]$Level) {
    $i = $Job.Info; $v = $i.Video[0]
    $a = New-Object System.Collections.Generic.List[string]
    $a.AddRange([string[]]@('-hide_banner', '-nostdin', '-loglevel', 'error', '-stats', '-y'))
    if ($Level -eq 0) { $a.AddRange([string[]]@('-hwaccel', 'cuda')) }
    else { $a.AddRange([string[]]@('-fflags', '+genpts+discardcorrupt', '-err_detect', 'ignore_err', '-reinit_filter', '0')) }
    $a.AddRange([string[]]@('-i', $Job.Path, '-map', '0:V'))
    if ($i.Audio.Count) { $a.AddRange([string[]]@('-map', '0:a')) }
    foreach ($s in $Job.SubsKeep) { $a.AddRange([string[]]@('-map', "0:$($s.index)")) }
    foreach ($t in $i.Attach) { $a.AddRange([string[]]@('-map', "0:$($t.index)")) }

    $vf = @()
    # The source's color tags (HDR too: bt2020 + PQ/HLG) are set on the frames explicitly: in VP9/webm they live
    # only in the container, and without this the encoder writes bt709 - an HDR video would look washed out.
    $sp = @()
    foreach ($c in @(@('color_primaries', 'color_primaries'), @('color_transfer', 'color_trc'),
                     @('color_space', 'colorspace'), @('color_range', 'range'))) {
        $val = [string]$v.($c[0])
        if ($val -and $val -notin @('unknown', 'reserved', 'unspecified', 'gbr')) { $sp += "$($c[1])=$val" }
    }
    if ($sp.Count) { $vf += 'setparams=' + ($sp -join ':') }
    if ($Job.Interlaced) { $vf += 'bwdif=mode=send_frame:parity=auto:deint=interlaced' }
    # Without downscaling the size stays as is, only an odd side is rounded down to an even one:
    # otherwise 4:2:0 cannot be encoded (happens with screen recordings, e.g. 1919x1079).
    if ($KeepRes) { $vf += "scale=w='trunc(iw/2)*2':h='trunc(ih/2)*2'" }
    else { $vf += "scale=w='trunc(min(iw,$Width)/2)*2':h=-2" }
    $a.AddRange([string[]]@('-vf', ($vf -join ',')))
    $deep = $Job.Deep -or $TenBit
    if ($Level -lt 2) {
        $a.AddRange([string[]]@('-c:v', 'hevc_nvenc', '-preset', 'p6', '-rc', 'vbr', '-cq', "$Cq", '-b:v', '0'))
        if ($deep) { $a.AddRange([string[]]@('-pix_fmt', 'p010le', '-profile:v', 'main10')) }
        elseif (@('yuv420p', 'nv12') -notcontains $v.pix_fmt) { $a.AddRange([string[]]@('-pix_fmt', 'yuv420p')) }
    } else {
        $a.AddRange([string[]]@('-c:v', 'libx265', '-preset', 'medium', '-crf', "$Cq", '-x265-params', 'log-level=error'))
        $a.AddRange([string[]]@('-pix_fmt', $(if ($deep) { 'yuv420p10le' } else { 'yuv420p' })))
    }
    for ($k = 0; $k -lt $i.Audio.Count; $k++) {
        $a.AddRange([string[]](Get-AudioArgs $i.Audio[$k] $k ($Level -eq 0)))
        $a.AddRange([string[]]@("-disposition:a:$k", (Get-Disp $i.Audio[$k])))
    }
    for ($k = 0; $k -lt $Job.SubsKeep.Count; $k++) {
        $sc = if ($SubToSrt -contains $Job.SubsKeep[$k].codec_name) { 'srt' } else { 'copy' }
        $a.AddRange([string[]]@("-c:s:$k", $sc, "-disposition:s:$k", (Get-Disp $Job.SubsKeep[$k])))
    }
    if ($i.Attach.Count) { $a.AddRange([string[]]@('-c:t', 'copy')) }
    $a.AddRange([string[]]@('-max_muxing_queue_size', '9999'))
    $a.AddRange([string[]]@('-metadata', "CONVERTED_BY=$Tag", '-metadata', "CONVERTED_FROM=$($Job.Name)"))
    $a.AddRange([string[]]@('-f', 'matroska', $Out))
    return $a.ToArray()
}

# Checks the result: it can be read, all tracks are there, the video and audio durations
# match the source, the start and the end decode without errors.
# Returns $null if everything is fine, otherwise the reason.
function Test-Result($Job, [string]$Path) {
    $o = Get-Info $Path
    if (-not $o) { return (T 'the result cannot be read' 'результат не читается') }
    if ($o.Video.Count -ne $Job.Info.Video.Count) { return ((T '{0} of {1} video tracks' 'видеодорожек {0} из {1}') -f $o.Video.Count, $Job.Info.Video.Count) }
    if ($o.Audio.Count -ne $Job.Info.Audio.Count) { return ((T '{0} of {1} audio tracks' 'аудиодорожек {0} из {1}') -f $o.Audio.Count, $Job.Info.Audio.Count) }
    if ($o.Subs.Count -ne $Job.SubsKeep.Count) { return ((T '{0} of {1} subtitle tracks' 'субтитров {0} из {1}') -f $o.Subs.Count, $Job.SubsKeep.Count) }
    $sv = Get-StreamDur $Job.Info.Video[0]; $ov = Get-StreamDur $o.Video[0]
    if ($sv -gt 0 -and $ov -gt 0) { $d0 = $sv; $d1 = $ov } else { $d0 = $Job.Info.Duration; $d1 = $o.Duration }
    if ([Math]::Abs($d1 - $d0) -gt 2 + $d0 * 0.001) { return ((T 'duration {0:N1} s instead of {1:N1} s' 'длительность {0:N1} с вместо {1:N1} с') -f $d1, $d0) }
    for ($k = 0; $k -lt $o.Audio.Count; $k++) {
        $sa = Get-StreamDur $Job.Info.Audio[$k]; $oa = Get-StreamDur $o.Audio[$k]
        if ($sa -gt 0 -and $oa -gt 0 -and [Math]::Abs($oa - $sa) -gt 3 + $sa * 0.005) {
            return ((T 'audio {0}: {1:N1} s instead of {2:N1} s' 'звук {0}: {1:N1} с вместо {2:N1} с') -f ($k + 1), $oa, $sa)
        }
    }
    foreach ($probe in @(@('-i', $Path, '-t', '5'), @('-sseof', '-5', '-i', $Path))) {
        # repeat+error: repeats are printed in full, not as "Last message repeated N times" without the source
        $r = Invoke-Capture $FFMPEG (@('-v', 'repeat+error', '-nostdin') + $probe + @('-map', '0:V', '-map', '0:a?', '-f', 'null', '-'))
        # "[null @ ...]" lines are the null output grumbling about timestamps (after a seek, with audio from WMA),
        # not a damaged file. Its repeats used to make whole WMV files fail the check.
        $errs = @($r.Err -split "[`r`n]+" | Where-Object { $_.Trim() -and $_ -notmatch '^\[null @' -and $_ -notmatch 'Last message repeated' })
        if ($r.Code -ne 0 -or $errs.Count) { return ((T 'decoding errors: {0}' 'ошибки декодирования: {0}') -f (($errs | Select-Object -First 3) -join ' | ')) }
    }
    return $null
}

function Write-Log([string]$Root, [string]$Line) {
    try {
        [IO.File]::AppendAllText([IO.Path]::Combine($Root, $LogName),
            ((Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + '  ' + $Line + "`r`n"), $Utf8)
    } catch { Say ((T 'Cannot write the log: {0}' 'Не записать лог: {0}') -f $_.Exception.Message) Yellow }
}

function New-Result([string]$Status, [string]$Msg, [string]$Out = '', [int64]$OutSize = 0) {
    return [pscustomobject]@{ Status = $Status; Msg = $Msg; Out = $Out; OutSize = $OutSize }
}

function Convert-One($Job) {
    $dir = [IO.Path]::GetDirectoryName($Job.Path)
    $base = [IO.Path]::GetFileNameWithoutExtension($Job.Path)

    # The result's name: name.mkv; if another file has it - name_converted.mkv.
    # If our result from an interrupted run is already there, it is verified and the job is finished.
    $final = $null; $existing = $null
    foreach ($suffix in @('', '_converted', '_converted2', '_converted3', '_converted4', '_converted5')) {
        $c = [IO.Path]::Combine($dir, $base + $suffix + '.mkv')
        if ($c -ieq $Job.Path) { $final = $c; break }
        if (-not [IO.File]::Exists($c) -and -not [IO.Directory]::Exists($c)) { $final = $c; break }
        $ci = Get-Info $c
        if ($ci -and $ci.ConvertedFrom -eq $Job.Name) { $existing = $c; break }
    }
    if ($existing) {
        $why = Test-Result $Job $existing
        if ($why) {
            $msg = T '{0} from an earlier run is next to it, but it failed the check: {1}' 'рядом лежит {0} от прошлого запуска, но он не прошёл проверку: {1}'
            return (New-Result 'fail' ($msg -f [IO.Path]::GetFileName($existing), $why))
        }
        try { [IO.File]::Delete($Job.Path) }
        catch { return (New-Result 'fail' ((T 'the result is ready, but the source cannot be deleted: {0}' 'результат готов, но исходник не удалить: {0}') -f $_.Exception.Message)) }
        return (New-Result 'ok' (T 'finished an earlier run' 'доделан прошлый запуск') $existing (New-Object IO.FileInfo $existing).Length)
    }
    if (-not $final) { return (New-Result 'fail' (T 'no free name for the result' 'не подобрать свободное имя для результата')) }

    try {
        $drv = New-Object System.IO.DriveInfo ([IO.Path]::GetPathRoot($Job.Path))
        if ($drv.AvailableFreeSpace -lt $Job.Size + 1GB) {
            return (New-Result 'stop' ((T 'low disk space on {0}: {1} free' 'мало места на диске {0}: свободно {1}') -f $drv.Name, (Format-Size $drv.AvailableFreeSpace)))
        }
    } catch { }

    $part = $final + '.part'
    $script:CurrentPart = $part
    $why = $null; $crashed = $true
    foreach ($level in 0, 1, 2) {
        if ($level -eq 2 -and -not $crashed) { break }    # the file encodes, but the result does not match - x265 will not help
        if ($level -gt 0) { Say ((T '   failed: {0}' '   не вышло: {0}') -f $why) Yellow }
        if ($level -eq 1) { Say (T '   attempt 2: decoding on the CPU, tolerant to errors, all audio to AAC' '   попытка 2: декодирование на процессоре, терпимость к ошибкам, весь звук в AAC') Yellow }
        if ($level -eq 2) { Say (T '   attempt 3: encoding on the CPU (x265), this is slow' '   попытка 3: кодирование на процессоре (x265), это медленно') Yellow }
        $r = Invoke-Live (Build-Args $Job $part $level)
        if ($r.Code -ne 0) {
            $crashed = $true
            $why = (T 'ffmpeg exited with code {0}' 'ffmpeg завершился с кодом {0}') -f $r.Code
            if ($r.Errors) { $why += ": $($r.Errors)" }
            continue
        }
        $crashed = $false
        $why = Test-Result $Job $part
        if (-not $why) { break }
    }
    if ($why) {
        try { if ([IO.File]::Exists($part)) { [IO.File]::Delete($part) } } catch { }
        $script:CurrentPart = $null
        return (New-Result 'fail' $why)
    }

    $outSize = (New-Object IO.FileInfo $part).Length
    if ($outSize -gt $Job.Size * (100 - $MinSave) / 100) {
        try { [IO.File]::Delete($part) } catch { }
        $script:CurrentPart = $null
        $key = "$($Job.Size)`t$($Job.Rel)$SkipMark"
        try { [IO.File]::AppendAllText([IO.Path]::Combine($Job.Root, $SkipName), $key + "`r`n", $Utf8) } catch { }
        [void]$script:SkipSets[$Job.Root].Add($key)
        $why = if ($Force) { T 'bigger than the source' 'больше исходника' } else { (T 'saves less than {0} percent' 'экономия меньше {0} процентов') -f $MinSave }
        return (New-Result 'nogain' ((T 'got {0} from {1} - {2}, the source is kept' 'вышло {0} из {1} - {2}, исходник оставлен') -f
            (Format-Size $outSize), (Format-Size $Job.Size), $why) '' $outSize)
    }

    try {
        if ($final -ieq $Job.Path) {
            [IO.File]::Replace($part, $final, [NullString]::Value)    # a source .mkv is replaced in place
        } else {
            [IO.File]::Move($part, $final)
            $script:CurrentPart = $null
            [IO.File]::Delete($Job.Path)
        }
    } catch {
        $msg = $_.Exception.Message
        try { if ([IO.File]::Exists($part)) { [IO.File]::Delete($part) } } catch { }
        $script:CurrentPart = $null
        return (New-Result 'fail' ((T 'the result is ready, but the source could not be replaced: {0}' 'результат готов, но заменить исходник не вышло: {0}') -f $msg))
    }
    $script:CurrentPart = $null
    return (New-Result 'ok' '' $final $outSize)
}

# ---------------------------------------------------------------- start
$FFMPEG  = (Get-Command ffmpeg.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source
$FFPROBE = (Get-Command ffprobe.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (-not $FFMPEG -or -not $FFPROBE) {
    Say (T 'ffmpeg not found: ffmpeg.exe and ffprobe.exe must be in PATH (for example: winget install Gyan.FFmpeg).' 'Не найден ffmpeg: нужны ffmpeg.exe и ffprobe.exe в PATH (например: winget install Gyan.FFmpeg).') Red
    exit 2
}
try { $Host.UI.RawUI.WindowTitle = 'video-convert' } catch { }

$inputs = @()
for ($k = 1; $k -le [int]$env:VC_ARGC; $k++) {
    $a = [Environment]::GetEnvironmentVariable("VC_ARG$k")
    # "@full path" - a list of paths, one per line (UTF-8): this is how the menu item passes hundreds of selected
    # files that do not fit into a command line. Its temporary list is deleted after reading.
    if ($a.StartsWith('@') -and $a.Length -gt 3 -and [IO.Path]::IsPathRooted($a.Substring(1)) -and [IO.File]::Exists($a.Substring(1))) {
        $list = $a.Substring(1)
        $inputs += @([IO.File]::ReadAllLines($list, $Utf8) | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        if ([IO.Path]::GetFileName($list) -like 'video-convert-list-*.txt') { try { [IO.File]::Delete($list) } catch { } }
    } else { $inputs += $a }
}
if (-not $inputs) { $inputs = @($env:VC_HOME) }

$roots = New-Object System.Collections.Generic.List[string]
$found = New-Object System.Collections.Generic.List[object]
$shown = New-Object System.Collections.Generic.List[object]   # plan lines: folders (as strings) and groups of selected files
$picked = @{}                                                 # folder -> the group of files selected in it
$seen  = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($p in $inputs) {
    try { $full = [IO.Path]::GetFullPath($p) } catch { Say ((T 'Invalid path, skipped: {0}' 'Странный путь, пропуск: {0}') -f $p) Yellow; continue }
    if ([IO.Directory]::Exists($full)) {
        if (Test-Forbidden $full) { Say ((T 'Refused: {0} is a drive root or a system folder.' 'Отказ: {0} - корень диска или системная папка.') -f $full) Red; continue }
        $root = $full.TrimEnd('\')
        $files = @(Get-Videos $root $Recurse)
        $shown.Add(((T 'Folder: {0} ({1})' 'Папка: {0} ({1})') -f $root, $Mode))
    } elseif ([IO.File]::Exists($full)) {
        # a selected file is processed alone, without its neighbors in the folder
        $fi = New-Object System.IO.FileInfo $full
        if ($Exts -notcontains $fi.Extension.ToLowerInvariant()) { Say ((T 'Not a video (by its extension), skipped: {0}' 'Не видео (по расширению), пропуск: {0}') -f $full) Yellow; continue }
        if (Test-AppleDouble $fi) { Say ((T 'macOS helper file ("._"), not a video, skipped: {0}' 'Служебный файл macOS («._»), не видео, пропуск: {0}') -f $full) DarkGray; continue }
        $root = $fi.DirectoryName.TrimEnd('\')
        $files = @($fi)
        if (-not $picked.ContainsKey($root)) {
            $picked[$root] = [pscustomobject]@{ Dir = $root; Files = New-Object System.Collections.Generic.List[string] }
            $shown.Add($picked[$root])
        }
        if (-not $seen.Contains($fi.FullName)) { $picked[$root].Files.Add($fi.FullName) }
    } else { Say ((T 'No such path: {0}' 'Нет такого пути: {0}') -f $p) Yellow; continue }
    if (-not $roots.Contains($root)) { $roots.Add($root) }
    foreach ($f in $files) {
        if ($seen.Add($f.FullName)) { $found.Add([pscustomobject]@{ File = $f; Root = $root }) }
    }
}
if ($roots.Count -eq 0) { Say (T 'Nothing to process.' 'Нечего обрабатывать.') Yellow; exit 1 }

$script:SkipSets = @{}
foreach ($r in $roots) {
    $set = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $sf = [IO.Path]::Combine($r, $SkipName)
    if ([IO.File]::Exists($sf)) { foreach ($l in [IO.File]::ReadAllLines($sf, $Utf8)) { if ($l.Trim()) { [void]$set.Add($l.Trim()) } } }
    $script:SkipSets[$r] = $set
}

# ---------------------------------------------------------------- plan
$jobs = New-Object System.Collections.Generic.List[object]
$skipped = New-Object System.Collections.Generic.List[object]
$n = 0
$recent = (Get-Date).AddMinutes(-2)
$checking = T 'Checking files: {0} of {1}' 'Смотрю файлы: {0} из {1}'
foreach ($e in $found) {
    $n++
    Write-Host ("`r" + ($checking -f $n, $found.Count)) -NoNewline
    $fi = $e.File; $root = $e.Root
    $rel = $fi.FullName.Substring($root.Length).TrimStart('\')
    $why = $null; $loud = $false; $info = $null
    if ($fi.LastWriteTime -gt $recent) { $why = T 'modified less than 2 minutes ago (still being written?)' 'менялся меньше 2 минут назад (ещё пишется?)'; $loud = $true }
    elseif (-not $Force -and ($script:SkipSets[$root].Contains("$($fi.Length)`t$rel") -or
            $script:SkipSets[$root].Contains("$($fi.Length)`t$rel$SkipMark"))) { $why = T 'does not shrink (checked before)' 'не даёт экономии (уже проверяли)' }
    else {
        $info = Get-Info $fi.FullName
        if (-not $info) { $why = T 'cannot be read (damaged file?)' 'не читается (битый файл?)'; $loud = $true }
        elseif ($info.Video.Count -eq 0) { $why = T 'no video track' 'нет видеодорожки'; $loud = $true }
        elseif ($info.ConvertedFrom -and $info.ConvertedFrom -ne $fi.Name -and
                [IO.File]::Exists([IO.Path]::Combine($fi.DirectoryName, $info.ConvertedFrom))) {
            $why = T 'result of an interrupted run, its source is still there - it will be finished together with it' 'результат прерванного запуска, его исходник ещё рядом - доделается вместе с ним'
        }
        elseif (-not $Force -and $info.ConvertedBy) { $why = T 'already compressed by this script' 'уже сжат этим скриптом' }
        # without downscaling HEVC/AV1/VP9 are tried too (OBS recordings are HEVC at a high bitrate):
        # whatever does not shrink by at least MINSAVE stays as it was and goes into convert-skip.txt
        elseif (-not $Force -and -not $KeepRes -and $Compact -contains $info.Video[0].codec_name -and [int]$info.Video[0].width -le $Width) {
            $why = T 'already compact (HEVC/AV1/VP9 no wider than the target)' 'уже компактный (HEVC/AV1/VP9 не шире заданного)'
        }
        elseif ($info.Duration -le 0 -and (Get-StreamDur $info.Video[0]) -le 0) {
            $why = T 'unknown duration - the result cannot be verified' 'неизвестна длительность - результат не проверить'; $loud = $true
        }
        elseif (@($info.Video[0].side_data_list | Where-Object { $_ -and $_.dv_profile -eq 5 }).Count) {
            $why = T 'Dolby Vision profile 5 - the colors would be ruined without it' 'Dolby Vision профиль 5 - без него цвета испортятся'; $loud = $true
        }
        else {
            $badSubs = @($info.Subs | Where-Object { $SubCopy -notcontains $_.codec_name -and $SubToSrt -notcontains $_.codec_name } |
                ForEach-Object { $_.codec_name } | Select-Object -Unique)
            if ($badSubs.Count) {
                $why = (T 'subtitles {0} cannot be kept in MKV - the file is left alone' 'субтитры {0} в MKV не сохранить - файл не трогаю') -f ($badSubs -join ', ')
                $loud = $true
            }
        }
    }
    if ($why) {
        $skipped.Add([pscustomobject]@{ Rel = $rel; Root = $root; Why = $why; Loud = $loud })
        continue
    }
    if ($info.Duration -le 0) { $info.Duration = Get-StreamDur $info.Video[0] }
    $v0 = $info.Video[0]
    $jobs.Add([pscustomobject]@{
        Path = $fi.FullName; Name = $fi.Name; Rel = $rel; Root = $root; Size = $fi.Length; Info = $info
        SubsKeep   = @($info.Subs)
        Deep       = [bool]([string]$v0.pix_fmt -match '(p01[026]|p21[06]|p41[06]|1[0246](le|be))')
        Interlaced = (@('tt', 'bb', 'tb', 'bt') -contains [string]$v0.field_order)
    })
}
Write-Host ''

$totalSize = [double]0; $totalDur = [double]0
foreach ($j in $jobs) { $totalSize += $j.Size; $totalDur += $j.Info.Duration }
Say ''
$forced = if ($Force) { T ' (forced)' ' (принудительно)' } else { '' }
foreach ($l in $shown) {
    if ($l -is [string]) { Say $l Cyan }
    elseif ($l.Files.Count -eq 1) { Say ((T 'File: {0}{1}' 'Файл: {0}{1}') -f $l.Files[0], $forced) Cyan }
    elseif ($l.Files.Count -gt 1) { Say ((T 'Files: {0} selected in {1}{2}' 'Файлы: {0} выбранных в папке {1}{2}') -f $l.Files.Count, $l.Dir, $forced) Cyan }   # 0 - all are in the selected folders already
}
Say ((T 'To compress: {0} file(s), {1}, {2} of video' 'Сжать: {0} файл(ов), {1}, {2} видео') -f $jobs.Count, (Format-Size $totalSize), (Format-Dur $totalDur)) White
foreach ($g in @($skipped | Group-Object Why)) { Say ((T 'Skipped ({0}): {1}' 'Пропуск ({0}): {1}') -f $g.Count, $g.Name) DarkGray }
foreach ($s in @($skipped | Where-Object { $_.Loud })) { Say "   ! $($s.Rel): $($s.Why)" Yellow }
$rule = if ($Force) { T 'forced: already compressed videos are re-encoded too, the result replaces the source unless it is bigger' 'принудительно: уже сжатые тоже пережимаются, результат заменяет исходник, если он не больше' }
        else { (T 'the result must be at least {0} percent smaller than the source' 'результат должен быть легче исходника хотя бы на {0} процентов') -f $MinSave }
Say ((T 'Settings: {0}, CQ {1}, {2}; {3}.' 'Настройки: {0}, CQ {1}, {2}; {3}.') -f $SizeText, $Cq, $(if ($TenBit) { T '10-bit' '10 бит' } else { T '8-bit' '8 бит' }), $rule)
if ($jobs.Count -eq 0) { Say (T 'Nothing to compress.' 'Сжимать нечего.') Green; exit 0 }
Say (T 'Once the result is verified, the source is deleted permanently, not to the Recycle Bin.' 'После проверки результата исходник удаляется насовсем, мимо Корзины.') Yellow
if ($env:VC_DRYRUN -eq '1') { exit 0 }
if ($env:VC_YES -ne '1') { [void](Read-Host (T 'Press Enter to start, close the window to cancel' 'Enter - начать, закрыть окно - отмена')) }

foreach ($r in $roots) {
    $mine = @($jobs | Where-Object { $_.Root -eq $r })
    Write-Log $r ((T '==== start: {0}, {1}, CQ {2}{3}; {4} file(s) to compress' '==== запуск: {0}, {1}, CQ {2}{3}; к сжатию {4} файл(ов)') -f
        $Mode, $SizeText, $Cq, $(if ($TenBit) { T ', 10-bit' ', 10 бит' } else { '' }), $mine.Count)
}
foreach ($s in @($skipped | Where-Object { $_.Loud })) { Write-Log $s.Root ((T 'SKIPPED  {0}: {1}' 'ПРОПУСК  {0}: {1}') -f $s.Rel, $s.Why) }

# ---------------------------------------------------------------- compression
# The priority is NOT lowered: on Windows 11 with BelowNormal the encoding ran twice as slow
# (the GPU encoder sat idle waiting for frames from the CPU).
try {
    Add-Type -Namespace VideoConvert -Name Power -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);'
    [void][VideoConvert.Power]::SetThreadExecutionState([uint32]2147483649)   # no sleep while working
} catch { }

$okCount = 0; $nogain = 0; $failCount = 0; $before = [double]0; $after = [double]0
$fails = New-Object System.Collections.Generic.List[string]
$t0 = Get-Date; $doneDur = [double]0; $k = 0; $stop = $false
$script:CurrentPart = $null
try {
    foreach ($job in $jobs) {
        $k++
        try { $Host.UI.RawUI.WindowTitle = "video-convert $k/$($jobs.Count)" } catch { }
        Say ''
        Say ('[{0}/{1}] {2}  ({3}, {4})' -f $k, $jobs.Count, $job.Rel, (Format-Size $job.Size), (Format-Dur $job.Info.Duration)) White
        $res = Convert-One $job
        switch ($res.Status) {
            'ok' {
                $okCount++; $before += $job.Size; $after += $res.OutSize
                $pct = [int][Math]::Round(100 - $res.OutSize * 100.0 / $job.Size)
                $note = if ($res.Msg) { " ($($res.Msg))" } else { '' }
                Say ((T '   OK: {0} -> {1} (-{2} percent), source deleted{3}' '   OK: {0} -> {1} (-{2} процентов), исходник удалён{3}') -f
                    (Format-Size $job.Size), (Format-Size $res.OutSize), $pct, $note) Green
                Write-Log $job.Root ('OK      {0} -> {1}   {2} -> {3} (-{4}%){5}' -f $job.Rel, [IO.Path]::GetFileName($res.Out),
                    (Format-Size $job.Size), (Format-Size $res.OutSize), $pct, $note)
            }
            'nogain' {
                $nogain++
                Say ((T '   kept: {0}' '   оставлен: {0}') -f $res.Msg) Yellow
                Write-Log $job.Root ((T 'NO GAIN  {0}: {1}' 'БЕЗ ЭКОНОМИИ  {0}: {1}') -f $job.Rel, $res.Msg)
            }
            'fail' {
                $failCount++; $fails.Add("$($job.Rel): $($res.Msg)")
                Say ((T '   ERROR, the source is untouched: {0}' '   ОШИБКА, исходник не тронут: {0}') -f $res.Msg) Red
                Write-Log $job.Root ((T 'ERROR  {0}: {1}' 'ОШИБКА  {0}: {1}') -f $job.Rel, $res.Msg)
            }
            'stop' {
                Say ((T '   STOP: {0}' '   СТОП: {0}') -f $res.Msg) Red
                Write-Log $job.Root ((T 'STOP  {0}' 'СТОП  {0}') -f $res.Msg)
                $stop = $true
            }
        }
        if ($stop) { break }
        $doneDur += $job.Info.Duration
        $el = ((Get-Date) - $t0).TotalSeconds
        if ($k -lt $jobs.Count -and $doneDur -gt 0) {
            Say ((T '   about {0} left' '   осталось примерно {0}') -f (Format-Dur (($totalDur - $doneDur) * $el / $doneDur))) DarkGray
        }
    }
} finally {
    # Interrupted (Ctrl+C / an error) in the middle of a file - the unfinished .part is removed.
    if ($script:CurrentPart) { try { if ([IO.File]::Exists($script:CurrentPart)) { [IO.File]::Delete($script:CurrentPart) } } catch { } }
    try { [void][VideoConvert.Power]::SetThreadExecutionState([uint32]2147483648) } catch { }
}

Say ''
$summary = (T 'Done in {0}. Compressed {1} of {2}: {3} before, {4} after, {5} freed.' 'Готово за {0}. Сжато {1} из {2}: было {3}, стало {4}, освобождено {5}.') -f (Format-Dur ((Get-Date) - $t0).TotalSeconds),
    $okCount, $jobs.Count, (Format-Size $before), (Format-Size $after), (Format-Size ($before - $after))
Say $summary Green
if ($nogain) { Say ((T 'Kept as they were (saving less than {0} percent): {1}' 'Оставлены как есть (экономия меньше {0} процентов): {1}') -f $MinSave, $nogain) Yellow }
if ($failCount) {
    Say ((T 'Errors ({0}), the sources are untouched - details in {1}:' 'Ошибки ({0}), исходники не тронуты - подробности в {1}:') -f $failCount, $LogName) Red
    foreach ($f in $fails) { Say "   $f" Red }
}
foreach ($r in $roots) {
    Write-Log $r ((T '==== result: {0} No gain: {1}. Errors: {2}.' '==== итог: {0} Без экономии: {1}. Ошибок: {2}.') -f $summary, $nogain, $failCount)
}
try { $Host.UI.RawUI.WindowTitle = (T 'video-convert: done' 'video-convert: готово') } catch { }
if ($failCount) { exit 1 } else { exit 0 }
