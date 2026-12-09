<div align="center">

<img src="shellext/logo.png" width="96" alt="Right-Click Video Compressor icon">

# Right-Click Video Compressor

**Compress videos straight from the Windows 11 right-click menu: a whole folder with all its subfolders in one click. HEVC on your NVIDIA GPU, every audio track and subtitle kept, and the original is deleted only after the result has been checked.**

[![Download](https://img.shields.io/github/v/release/megarohas/right-click-video-compressor?label=Download&color=7c3aed&style=for-the-badge)](https://github.com/megarohas/right-click-video-compressor/releases/latest/download/right-click-video-compressor.zip)
&nbsp;
[![Windows 11](https://img.shields.io/badge/Windows-11-0078D4?style=for-the-badge&logo=windows11&logoColor=white)](#what-you-need)
&nbsp;
[![NVIDIA NVENC](https://img.shields.io/badge/NVIDIA-NVENC-76B900?style=for-the-badge&logo=nvidia&logoColor=white)](#what-you-need)
&nbsp;
[![License: MIT](https://img.shields.io/badge/license-MIT-333?style=for-the-badge)](LICENSE)

**English** · [Русский](README.ru.md)

[Install in 2 minutes](#install) · [How to use](#how-to-use) · [Results](#results) · [FAQ](#faq) · [How it works](#how-it-works)

<img src="docs/menu.png" width="780" alt="The Compress item in the Windows 11 File Explorer menu: for a folder and for three selected videos">

</div>

---

## What is this?

Phone videos, game recordings, screen captures and old downloads eat hundreds of gigabytes. Re-encoding them to HEVC (H.265) makes them several times smaller, but doing it by hand means opening an app, adding files, choosing settings, checking that all audio tracks survived, and then deleting the originals one by one.

**Right-Click Video Compressor** turns that into one click in File Explorer:

- right-click a **folder** → *Compress all videos in folder and subfolders*;
- right-click a **video**, or select **several** → *Compress video* / *Compress 3 videos*;
- pick **Downscale to 1200 px wide** or **Keep original resolution**, press Enter.

A console window shows the plan (how many files, gigabytes and hours of video, what is skipped and why), then compresses everything with **FFmpeg on the NVIDIA GPU (NVENC)**. Each result is checked: tracks, durations, a decode test, the size. Only then is the original deleted. Anything that fails a check is left untouched.

It is a free, open-source PowerShell script with a small File Explorer extension. No installer wizard, no background service, no network access, no telemetry.

> **Originals are deleted for good, not moved to the Recycle Bin.** The script is careful about it (see [Checks before deleting](#checks-before-deleting)), but try it on a copy of a folder first.

## See it run

<img src="docs/console.png" alt="The console window: the plan, the prompt, the first compressed file">

<sub>An illustration drawn by `tools/make_readme_images.ps1` with the program's own messages; the numbers are an example.</sub>

## Features

- 🖱️ **Right in the Windows 11 menu**, in both the short and the full one: folders, single videos, many selected videos, folders and videos together. Hundreds of selected files are fine: they go to the script as a list, so there's no command-line length limit.
- 📁 **Whole folder trees**: a folder is processed with all its subfolders. Already compressed files are recognised and skipped, so running it again on the same folder only picks up new videos.
- ⚡ **Fast on NVIDIA GPUs**: HEVC 10-bit with NVENC, about 5× real time for 1080p60 on an RTX 3060. Videos NVENC can't handle fall back to the x265 software encoder.
- 🎧 **Nothing gets lost**: all audio tracks with their languages and titles, all subtitles with their flags, fonts for styled subtitles, HDR. Vertical phone videos stay vertical.
- 🛡️ **Paranoid about your files**: [five checks](#checks-before-deleting) before an original is deleted. Results that aren't at least 10% smaller are thrown away and the original stays.
- 🧠 **Handles the odd ones**: interlaced TV recordings, 5.1 audio without a channel layout, truncated files, tiny 3GP clips from old phones, MOV files from iPhones with rotation, macOS `._` junk files.
- ⏯️ **Safe to interrupt**: close the window at any time. A half-written file is cleaned up, and the next run finishes the job.
- 🌐 **English or Russian** interface, picked at install.
- 🪶 **No dependencies besides FFmpeg**: PowerShell 5.1 ships with Windows, and the menu extension comes prebuilt.

## Results

One minute of each source, downscaled to 1200 px wide. VMAF compares the result with the same source perfectly scaled to that size (100 = identical; above ~90 is hard to tell apart).

| Setting | Game recording (PS5, 1080p60, H.264 18 Mbit/s, ≈135 MB) | Movie (1080p, H.264 4.2 Mbit/s, ≈31 MB) |
|---|---|---|
| 8-bit, CQ 24 | 15.8 MB · VMAF 91.8 | 14.9 MB · VMAF 96.4 |
| 10-bit, CQ 24 | 14.3 MB · VMAF 92.2 | 14.5 MB · VMAF 96.7 |
| **10-bit, CQ 26 (default)** | **11.0 MB · VMAF 91.6 — 12× smaller** | **11.4 MB · VMAF 96.0 — 2.8× smaller** |
| 10-bit, CQ 28 | 8.7 MB · VMAF 90.8 | 8.9 MB · VMAF 94.9 |

High-bitrate recordings (game clips, phone and camera videos, OBS captures) shrink the most. Files already compressed for streaming shrink less, and files that wouldn't shrink by 10% are left alone.

## Install

### What you need

- **Windows 11** (x64). On Windows 10 the installer falls back to a classic menu item for folders (Shift + right-click) and *Send to* for files.
- **FFmpeg** with `ffmpeg.exe` and `ffprobe.exe` in `PATH`. The easiest way is to open Terminal and run:
  ```powershell
  winget install Gyan.FFmpeg
  ```
- **An NVIDIA graphics card** with HEVC 10-bit encoding (GeForce GTX 10-series or newer) for fast compression. Without one, the script still works, but every file goes through the x265 software encoder, which is several times slower.

### Steps

1. Download [**right-click-video-compressor.zip**](https://github.com/megarohas/right-click-video-compressor/releases/latest/download/right-click-video-compressor.zip) and extract it to a folder where it will stay, for example `C:\Tools\right-click-video-compressor`. The menu runs the scripts from there.
2. Double-click **`install.cmd`**.
3. Choose the interface language: **1** for English or **2** for Russian. Enter means English.
4. Windows asks for **administrator rights once**, to trust the certificate the menu extension is signed with. If you say no, you get the classic menu item instead (folders only, under *Show more options*).

That's it. Right-click a folder or a video. If you move the folder later, run `install.cmd` again.

## How to use

### The right-click menu

| You select | The menu item | What gets compressed |
|---|---|---|
| a folder (or several) | **Compress all videos in folder and subfolders** | every video in the folder and all its subfolders |
| a video file | **Compress video** | just that file |
| several video files | **Compress 3 videos** | only the selected ones; other files in the folder are left alone |
| folders and videos together | **Compress videos and folders with subfolders** | the folders entirely, plus the selected videos |

Each item has two options:

- **Downscale to 1200 px wide**: the frame becomes at most 1200 pixels wide (the height follows the aspect ratio; smaller videos are never upscaled). This is the best size for watching on a phone or a laptop, and it gives the biggest savings.
- **Keep original resolution**: the same compression at full size, for archives you want to watch on a big screen.

A console window shows the plan. **Enter** starts; closing the window cancels. While it runs, the computer doesn't go to sleep.

The item doesn't appear if the selection includes something that isn't a video or a folder. It also isn't in the menu of the empty space inside an open folder: right-click the folder in the left pane instead.

### "Send to" (the full menu)

*Show more options → Send to* has four more items, for files and for folders without their subfolders:

| Send to | Batch file | What it does |
|---|---|---|
| **Compress videos** | `convert.bat` | the selected files, or a folder without subfolders, downscaled to 1200 px |
| **Compress videos with subfolders** | `convert_recursive.bat` | the folder and all its subfolders |
| **Compress videos (forced)** | `convert_force.bat` | like *Compress videos*, but also re-encodes files that are already compressed or compact |
| **Compress videos at original resolution** | `convert_fullres.bat` | like *Compress videos*, without downscaling |

### Without the menu

The batch files work on their own as well: drop folders or videos onto one, or copy `convert.bat` into a folder with videos and double-click it. `convert_fullres_recursive.bat` is the original-resolution version with subfolders. You can also pass a list: `convert.bat @list.txt`, with one path per line in UTF-8.

**For a big collection:** run it on one folder first, check the results, then run it on everything.

## What you get

- **Video:** HEVC 10-bit (NVENC preset p6, constant quality CQ 26). The frame rate stays the same. Interlaced video is deinterlaced (bwdif). HDR (BT.2020 with PQ or HLG) stays HDR.
- **Audio:** every track, with its language and title. AAC stereo or 5.1 up to about 192 kbit/s is copied as it is. Everything else becomes AAC 192 kbit/s in a standard layout (mono, stereo or 5.1); 7.1 is mixed down to 5.1, and tracks without a channel layout are fixed.
- **Subtitles:** every track, with its language and its default and forced flags. MP4 subtitles (mov_text) become SRT. If a subtitle format can't be stored in MKV, the file is skipped rather than lose the track.
- **Attachments:** fonts for ASS subtitles are kept, cover images are not.
- **File:** `name.mkv` next to the original. An `.mkv` original is replaced in place. If the name is taken by another file, the result is called `name_converted.mkv`.

The folder you compress (or the folder of the selected files) gets a `convert-log.txt` with what was done, and a `convert-skip.txt` listing files that didn't shrink, so they aren't tried again.

## Checks before deleting

The original is deleted only if all of these pass:

1. FFmpeg finished without an error.
2. The result has as many video, audio and subtitle tracks as the original.
3. The duration of the video and of every audio track matches (within 2 s + 0.1%).
4. The beginning and the end of the result decode without errors.
5. The result is at least 10% smaller. If it isn't, it is thrown away, the original stays, and the file goes into `convert-skip.txt`.

If something fails, the original isn't touched and the reason goes into the window and `convert-log.txt`.

Every file gets up to three attempts: decoding on the GPU; then decoding on the CPU with tolerance for broken frames and timestamps; then encoding with x265 on the CPU, for what NVENC can't take (for example, frames smaller than its minimum size).

### What is skipped

- videos already compressed by this script (in any mode);
- HEVC, AV1 and VP9 videos no wider than 1200 px (with *Keep original resolution* they are tried too: OBS recordings are HEVC with a huge bitrate);
- files modified less than 2 minutes ago, which may still be being written;
- files without a video track and Dolby Vision profile 5;
- disc structures (`VIDEO_TS`, `BDMV`), DaVinci Resolve caches (`CacheClip`), hidden and system files and folders, symbolic links and junctions;
- macOS `._name.MOV` files (AppleDouble metadata that a Mac leaves next to every file it copies to a Windows disk).

The script refuses to process a whole drive or a system folder.

**Formats:** mp4 m4v mov qt mkv webm avi divx wmv asf flv f4v ts m2ts mts m2t mpg mpeg mpe m2v vob 3gp 3g2 ogv ogm rm rmvb mxf dv wtv. A `.ts` file only gets the menu item if it really is MPEG-TS video and not TypeScript code.

## Settings

The settings are at the top of each batch file:

| Variable | Default | Meaning |
|---|---|---|
| `VC_WIDTH` | 1200 (0 in `convert_fullres*.bat`) | maximum width; 0 keeps the resolution |
| `VC_CQ` | 26 | quality: lower means a better picture and a bigger file |
| `VC_TENBIT` | 1 | 10-bit HEVC (0 for 8-bit) |
| `VC_MINSAVE` | 10 | the minimum saving in percent; below it, the original is kept |
| `VC_RECURSE` | 0 or 1 | without or with subfolders |
| `VC_FORCE` | 0 (1 in `convert_force.bat`) | forced mode |

**Forced mode** doesn't skip files compressed by this script, compact HEVC/AV1/VP9 videos, or files listed in `convert-skip.txt`. Use it to re-encode with new settings. All the checks stay, but the result replaces the original as long as it isn't bigger.

**For testing:** `VC_DRYRUN=1` shows only the plan, `VC_YES=1` skips the question, `VC_NOPAUSE=1` skips the pause at the end.

## Language

The interface is in English by default. To switch to Russian, run `install.cmd` again and choose **2**, or run `install-menu.ps1 -Language ru`. The choice is stored in the user environment variable `VC_LANG=ru` (English means no variable). The menu item and the batch files read it, so a batch file you start by hand speaks the same language.

## FAQ

<details><summary><b>Is it safe? It deletes my files!</b></summary>

Only after the result passes [five checks](#checks-before-deleting): track counts, durations, a decode test of the beginning and the end, and the size. If anything looks wrong, the original stays. The test suite covers broken, truncated, multitrack, HDR, interlaced, rotated and oddly sized files. Still, try it on a copy first, and keep backups of anything irreplaceable.
</details>

<details><summary><b>Why not HandBrake?</b></summary>

HandBrake is a great app, but it is an app: open it, add files, pick a preset, set up the audio and subtitle tracks, start the queue, then delete the originals yourself. Here it's one right-click for a whole folder tree. Every track is kept automatically, and originals are deleted only when the result checks out. Running it again on the same folder only touches new files.
</details>

<details><summary><b>Why MKV and not MP4?</b></summary>

MKV can hold everything the original had: any number of audio tracks, every kind of subtitle, and fonts. VLC, mpv, PotPlayer, Plex, Jellyfin, Infuse and smart TVs play HEVC in MKV. The Windows *Media Player* app needs the *HEVC Video Extensions* from the Microsoft Store.
</details>

<details><summary><b>I have an AMD or Intel GPU / no GPU</b></summary>

It works, but it encodes with x265 on the processor, which is several times slower. Hardware encoding is NVIDIA-only for now. AMF and Quick Sync support would be a welcome pull request.
</details>

<details><summary><b>Why does the installer ask for administrator rights?</b></summary>

Windows 11 shows third-party items in its new short menu only for packaged apps. The menu extension is a tiny signed package, and Windows installs it only if the computer trusts the signing certificate, which means adding it to *Trusted People* once. If you refuse, the installer adds a classic registry menu item instead (folders only, under *Show more options*). Everything else works the same.
</details>

<details><summary><b>Does it upload anything or phone home?</b></summary>

No. It runs FFmpeg on your computer and never touches the network.
</details>

<details><summary><b>Can I stop it in the middle?</b></summary>

Yes: close the window or press Ctrl+C. The unfinished `.part` file is removed (or overwritten next time). If a result was finished but the original wasn't deleted yet, the next run checks that result and finishes the job.
</details>

<details><summary><b>Why 1200 pixels?</b></summary>

It looks sharp on phones, tablets and laptops, and it makes files much smaller than 1080p or 4K. For anything you want to watch on a big TV, use *Keep original resolution*. The width is the `VC_WIDTH` setting.
</details>

## Troubleshooting

| Problem | Try this |
|---|---|
| "ffmpeg not found" | Install FFmpeg (`winget install Gyan.FFmpeg`), then sign out and back in so File Explorer sees the new `PATH`. |
| No item in the menu | Run `install.cmd` again and read its output. Right-click the folder itself, not the empty space inside it. The item hides when the selection includes non-video files. |
| The item is only under *Show more options* | The certificate wasn't trusted, so the classic fallback item was installed. Run `install.cmd` again and allow the administrator prompt. |
| Windows asks "Do you want to run this file?" | `install.cmd` unblocks the downloaded files. If you moved or re-extracted the folder, run it again. |
| NVENC errors in the log | Update the NVIDIA driver. The script falls back to x265 anyway, just more slowly. |
| The menu stopped working after moving the folder | Run `install.cmd` from the new location. |

## Uninstall

Double-click **`uninstall.cmd`**. It removes the menu item, the package and its certificate (Windows asks for administrator rights to remove it from *Trusted People*), the *Send to* items and the language setting. A compression that is already running isn't stopped. Then delete the folder.

## How it works

```
File Explorer (right-click)
  └─ VideoConvertMenu.dll  - IExplorerCommand in a signed sparse MSIX package
       │                      (the new Windows 11 menu shows only packaged items);
       │                      runs in dllhost.exe, picks the title and the batch file by the selection
       └─ convert*.bat "path" "path" ... | "@list.txt"
            └─ PowerShell (the script after the ##PS## line of the batch file)
                 ├─ ffprobe: tracks, codecs, size, duration → the plan
                 ├─ ffmpeg:  HEVC NVENC 10-bit → name.mkv.part   (fallbacks: CPU decoding, then x265)
                 ├─ checks:  tracks · durations · decode test · size
                 └─ rename .part → .mkv, delete the original, write convert-log.txt
```

- The **menu extension** is a small C++ DLL (`IExplorerCommand`) inside a sparse MSIX package: the package holds only the manifest and logos, and the DLL is loaded from the `shellext\package` folder ("external location"). This gives it the package identity Windows 11 requires for its short menu, without Store distribution.
- The **batch files** are thin wrappers: they pass the settings and paths to a PowerShell script embedded in the same file, so each `.bat` is self-contained and can be copied anywhere.
- The **variants** differ only in their header and switches; they are generated from `convert.bat` by `tools/make_variants.py`.

| Path | What's inside |
|---|---|
| `convert.bat` | the whole compressor: batch header + PowerShell script after `##PS##` |
| `convert_recursive.bat`, `convert_force.bat`, `convert_fullres*.bat` | generated variants: other default settings |
| `install.cmd`, `install-menu.ps1` | language choice, the menu package, the certificate, *Send to* items, the classic fallback |
| `uninstall.cmd`, `uninstall-menu.ps1` | removes all of the above |
| `shellext/src/VideoConvertMenu.cpp` | the File Explorer menu item (IExplorerCommand) |
| `shellext/AppxManifest.xml`, `shellext/build.ps1` | the sparse package and its build: DLL, logos, signing |
| `tests/run_tests.py` | the batch files on synthetic clips: multitrack, HDR, interlaced, broken, rotated, forced, language |
| `tests/shellext_test.ps1`, `tests/menu_test.ps1` | the DLL directly, and the real menu taken from the Windows shell |
| `tools/make_variants.py`, `tools/make_icon.ps1`, `tools/make_readme_images.ps1` | generators of the variants, the icon and the README pictures |

## Build from source

The release zip contains a prebuilt and signed menu extension. To build it yourself you need **Visual Studio Build Tools** with the C++ workload and the **Windows SDK**:

```powershell
git clone https://github.com/megarohas/right-click-video-compressor.git
cd right-click-video-compressor
powershell -ExecutionPolicy Bypass -File shellext\build.ps1     # DLL + signed .msix (creates a self-signed certificate once)
.\install.cmd
```

If the extension isn't built, `install-menu.ps1` runs `build.ps1` itself. After editing `convert.bat`, regenerate the variants with `python tools/make_variants.py`. `convert.bat` must stay UTF-8 without a BOM, with CRLF line endings.

### Tests

Requirements: Python 3, FFmpeg, an NVIDIA GPU (some samples are made with NVENC).

```powershell
python tests\run_tests.py                         # the batch files on synthetic clips, ~3 minutes
python tests\run_tests.py --real D:\some\videos   # plus 20-second pieces of real files (the originals are only read)
powershell -STA -ExecutionPolicy Bypass -File tests\shellext_test.ps1   # the DLL without installing
powershell -STA -ExecutionPolicy Bypass -File tests\menu_test.ps1       # the installed menu, through the Windows shell
```

`menu_test.ps1` gets the menu from the Windows shell the same way File Explorer does, clicks the items and checks the results. Console windows flash on the screen while it runs.

## Credits

- [**FFmpeg**](https://ffmpeg.org) does all the actual work: decoding, NVENC and x265 encoding, and the checks. It isn't bundled; you install it yourself.
- [**x265**](https://www.videolan.org/developers/x265.html), the software HEVC encoder used as a fallback.
- **NVIDIA NVENC**, the hardware encoder on GeForce and RTX cards.

## Legal

This is an independent open-source project, not affiliated with NVIDIA, Microsoft or the FFmpeg project. NVIDIA, GeForce and NVENC are trademarks of NVIDIA Corporation; Windows is a trademark of Microsoft Corporation. The pictures in `docs/` are illustrations.

## License

[MIT](LICENSE) © 2026 megarohas
