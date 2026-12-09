# Shared helpers of the menu tests: menu_test.ps1 and shellext_test.ps1 dot-source it.
$script:fails = 0

function Check([string]$Name, [bool]$Ok, $Detail = '') {
    if ($Ok) { Write-Host "  ok   $Name" } else { Write-Host "  FAIL $Name  <- $Detail" -ForegroundColor Red; $script:fails++ }
}

# A 6-second test clip, H.264 + AAC; the date is "old", otherwise the script skips it as "modified less than 2 minutes ago".
function New-Sample([string]$Path, [string]$Size = '1280x720') {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $Path))   # New-Item stumbles over [ ] in names
    & ffmpeg -hide_banner -loglevel error -y -f lavfi -i "testsrc2=size=${Size}:rate=30:duration=6" `
        -f lavfi -i 'sine=f=440:duration=6:sample_rate=48000' -c:v libx264 -preset veryfast -crf 16 -pix_fmt yuv420p `
        -c:a aac -b:a 128k $Path
    if ($LASTEXITCODE) { throw "ffmpeg did not make $Path" }
    (Get-Item -LiteralPath $Path).LastWriteTime = [datetime]'2023-01-01'
}

function Get-Video([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $j = (& ffprobe -v error -print_format json -show_entries 'stream=codec_type,codec_name,width,height:format_tags=CONVERTED_BY' $Path) -join "`n" | ConvertFrom-Json
    $v = @($j.streams | Where-Object { $_.codec_type -eq 'video' })[0]
    return [pscustomobject]@{ Codec = $v.codec_name; W = [int]$v.width; H = [int]$v.height; By = [string]$j.format.tags.CONVERTED_BY }
}

# Waits until a batch file started from the menu finishes: a cmd.exe whose command line contains $Dir
# (a folder or any other piece of the line). Its command line is kept in $script:BatLine.
function Wait-Bat([string]$Dir, [int]$Timeout = 300) {
    $t0 = Get-Date; $seen = $false; $script:BatLine = ''
    while (((Get-Date) - $t0).TotalSeconds -lt $Timeout) {
        $p = @(Get-CimInstance Win32_Process -Filter "Name='cmd.exe'" | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($Dir) })
        if ($p.Count) { $seen = $true; $script:BatLine = $p[0].CommandLine }
        elseif ($seen -or ((Get-Date) - $t0).TotalSeconds -gt 15) { return $seen }
        Start-Sleep -Milliseconds 500
    }
    return $seen
}

# The interface language chosen at install - the user's environment variable VC_LANG ('ru', or none for English):
# the tests switch it and put the old value back at the end. '' - not set.
function Get-UiLang { [string][Environment]::GetEnvironmentVariable('VC_LANG', 'User') }
function Set-UiLang([string]$Lang) { [Environment]::SetEnvironmentVariable('VC_LANG', $(if ($Lang) { $Lang } else { $null }), 'User') }
