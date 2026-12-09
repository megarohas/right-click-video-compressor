"""Tests of convert.bat and its variants (with subfolders, forced, original resolution).
The File Explorer menu item is tested separately: tests/shellext_test.ps1 and tests/menu_test.ps1.

    python tests/run_tests.py           synthetic clips (lavfi), ~3 minutes
    python tests/run_tests.py --real [FILE_OR_FOLDER ...]
                                        plus 20-second pieces of real files: the paths after --real
                                        or in tests/real_sources.txt (in .gitignore)

The work folder tests/_work (in .gitignore) is recreated on every run.
Needs ffmpeg/ffprobe in PATH and an NVIDIA graphics card (some samples are made with NVENC).
The batch files run in English (VC_LANG=en); test_language checks the default and Russian.
Some file names are Cyrillic or full of special characters on purpose.
"""
import glob
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
WORK = ROOT / 'tests' / '_work'
BAT = ROOT / 'convert.bat'
BAT_R = ROOT / 'convert_recursive.bat'
BAT_F = ROOT / 'convert_force.bat'
BAT_FR = ROOT / 'convert_fullres.bat'
BAT_FRR = ROOT / 'convert_fullres_recursive.bat'
FAILS = []
OLD = 1_700_000_000     # an "old" modification time: files changed less than 2 minutes ago are skipped
CYRILLIC = re.compile('[А-Яа-яЁё]')


def ff(*args):
    r = subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', *map(str, args)], capture_output=True)
    if r.returncode:
        raise RuntimeError('ffmpeg: ' + r.stderr.decode('utf-8', 'replace')[-600:])


def probe(p):
    r = subprocess.run(['ffprobe', '-v', 'error', '-print_format', 'json', '-show_format', '-show_streams', str(p)],
                       capture_output=True)
    if r.returncode:
        return None
    return json.loads(r.stdout.decode('utf-8', 'replace'))


def streams(info, kind):
    return [s for s in info['streams'] if s['codec_type'] == kind and not s.get('disposition', {}).get('attached_pic')]


def run_bat(bat, *paths, extra_env=None, cwd=None):
    """Runs a batch file without the question and the pause, in English unless extra_env says otherwise
    (a None value removes the variable)."""
    env = dict(os.environ, VC_YES='1', VC_NOPAUSE='1', VC_LANG='en')
    for k, v in (extra_env or {}).items():
        if v is None:
            env.pop(k, None)
        else:
            env[k] = v
    r = subprocess.run(['cmd', '/c', str(bat), *map(str, paths)], env=env, capture_output=True, cwd=cwd)
    return r.returncode, (r.stdout + r.stderr).decode('utf-8', 'replace')


def check(name, cond, detail=''):
    print(('  ok   ' if cond else '  FAIL ') + name + ('' if cond else f'  <- {detail}'))
    if not cond:
        FAILS.append(name)


def make_old(folder):
    for p in folder.rglob('*'):
        if p.is_file():
            os.utime(p, (OLD, OLD))


V8 = ['-f', 'lavfi', '-i', 'testsrc2=size={size}:rate={rate}:duration=8']
A8 = ['-f', 'lavfi', '-i', 'sine=f=440:duration=8:sample_rate=48000']
X264 = ['-c:v', 'libx264', '-preset', 'veryfast', '-crf', '16', '-pix_fmt', 'yuv420p', '-c:a', 'aac']
HEVC = ['-c:v', 'hevc_nvenc', '-rc', 'cbr', '-c:a', 'aac']


def video(size='1920x1080', rate=30):
    return [a.format(size=size, rate=rate) for a in V8]


def make_samples(d):
    a = d / 'a'
    (a / 'sub').mkdir(parents=True)
    x264 = ['-c:v', 'libx264', '-preset', 'veryfast', '-crf', '16', '-pix_fmt', 'yuv420p']
    aac = ['-c:a', 'aac', '-b:a', '128k']
    ff(*video(), *A8, *x264, *aac, a / 't01 plain.mp4')
    # multitrack: 3 audio tracks (AAC stereo, AC3 5.1(side), Opus), 2 subtitles, a font, a cover
    (d / 'rus.srt').write_text('1\n00:00:01,000 --> 00:00:03,000\nПривет\n\n2\n00:00:05,000 --> 00:00:07,500\nПока\n', 'utf-8')
    (d / 'eng.srt').write_text('1\n00:00:01,000 --> 00:00:03,000\nHello\n', 'utf-8')
    font = pathlib.Path(os.environ['WINDIR']) / 'Fonts' / 'arial.ttf'
    shutil.copy(font, d / 'arial.ttf')
    ff('-f', 'lavfi', '-i', 'testsrc2=size=600x900:duration=1', '-frames:v', '1', d / 'cover.jpg')
    ff(*video('1280x720'), *A8, '-f', 'lavfi', '-i', 'sine=f=220:duration=8:sample_rate=48000',
       '-f', 'lavfi', '-i', 'sine=f=330:duration=8:sample_rate=48000', '-i', d / 'rus.srt', '-i', d / 'eng.srt',
       '-map', '0:v', '-map', '1:a', '-map', '2:a', '-map', '3:a', '-map', '4:s', '-map', '5:s',
       *x264, '-c:a:0', 'aac', '-b:a:0', '128k',
       '-c:a:1', 'ac3', '-b:a:1', '448k', '-filter:a:1', 'aformat=channel_layouts=5.1(side)',
       '-c:a:2', 'libopus', '-b:a:2', '96k', '-c:s', 'srt',
       '-metadata:s:a:0', 'language=rus', '-metadata:s:a:1', 'language=eng', '-metadata:s:a:1', 'title=Original 5.1',
       '-metadata:s:s:0', 'language=rus', '-metadata:s:s:1', 'language=eng', '-disposition:s:0', '0', '-disposition:s:1', 'forced',
       '-attach', d / 'arial.ttf', '-metadata:s:t:0', 'mimetype=application/x-truetype-font',
       '-attach', d / 'cover.jpg', '-metadata:s:t:1', 'mimetype=image/jpeg', '-metadata:s:t:1', 'filename=cover.jpg',
       a / 't02 multitrack.mkv')
    ff(*video(), *x264, a / 't03 no audio.mp4')
    ff(*video('1280x720'), '-c:v', 'libx264', '-b:v', '20k', '-pix_fmt', 'yuv420p', a / 't04 tiny bitrate.mp4')
    ff(*video('1200x676'), *A8, '-c:v', 'hevc_nvenc', *aac, a / 't05 already hevc.mkv')
    ff(*video('1280x720'), *A8, *x264, *aac, a / 'sub' / 't06 in subfolder.mp4')
    ff(*video('1280x720'), *A8, *x264, *aac, a / "t07 it's & [x] «ёлки» 100% !.mp4")
    ff(*video(), '-c:v', 'libx265', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p10le',
       '-x265-params', 'log-level=error:colorprim=bt2020:transfer=smpte2084:colormatrix=bt2020nc',
       '-color_primaries', 'bt2020', '-color_trc', 'smpte2084', '-colorspace', 'bt2020nc', a / 't08 hdr.mkv')
    ff(*video(), *A8, *x264, *aac, a / 'same.mkv')
    ff(*video(), *A8, *x264, *aac, a / 'same.mp4')
    # "an interrupted run": rec.mkv is a finished result of rec.mp4, the source is not deleted yet
    ff(*video(), *A8, *x264, *aac, a / 'rec.mp4')
    ff('-i', a / 'rec.mp4', '-map', '0', '-vf', 'scale=1200:-2', '-c:v', 'hevc_nvenc', '-c:a', 'copy',
       '-metadata', 'CONVERTED_BY=video-convert test', '-metadata', 'CONVERTED_FROM=rec.mp4', a / 'rec.mkv')
    ff(*video(rate=25), *A8, '-c:v', 'mpeg2video', '-b:v', '15M', '-flags', '+ilme+ildct', '-top', '1',
       '-c:a', 'mp2', a / 't11 interlaced.ts')
    ff(*video('1280x720'), '-f', 'lavfi', '-i', 'sine=f=440:duration=8:sample_rate=48000', *x264,
       '-af', 'pan=5.1(side)|c0=c0|c1=c0|c2=c0|c3=c0|c4=c0|c5=c0,aformat=channel_layouts=6c', '-c:a', 'pcm_s16le',
       a / 't12 pcm 6ch no layout.mkv')
    ff(*video('176x144', 15), *A8, '-c:v', 'h263', '-b:v', '300k', '-c:a', 'aac', '-ar', '22050', '-b:a', '64k',
       a / 't13 phone.3gp')
    ff(*video('1280x720'), *A8, '-i', d / 'cover.jpg', '-map', '0:v', '-map', '1:a', '-map', '2:v', *x264, *aac,
       '-c:v:1', 'mjpeg', '-disposition:v:1', 'attached_pic', a / 't14 with cover.mp4')
    ff(*video('1280x720'), *A8, '-i', d / 'rus.srt', '-map', '0:v', '-map', '1:a', '-map', '2:s', *x264, *aac,
       '-c:s', 'mov_text', '-metadata:s:s:0', 'language=rus', a / 't15 mov_text.mp4')
    full = d / 'full.mkv'
    ff(*video(), *A8, *x264, *aac, full)
    data = full.read_bytes()
    (a / 't16 truncated.mkv').write_bytes(data[:int(len(data) * 0.6)])
    ff(*video('128x72'), *A8, *x264, *aac, a / 't17 tiny 128x72.mp4')
    make_old(a)


def test_synthetic():
    d = WORK / 'synthetic'
    d.mkdir(parents=True)
    print('== making synthetic clips')
    make_samples(d)
    a = d / 'a'
    sizes = {p.name: p.stat().st_size for p in a.iterdir() if p.is_file()}
    rec_mtime = (a / 'rec.mkv').stat().st_mtime

    print('== a dry run (VC_DRYRUN) changes nothing')
    rc, out = run_bat(BAT, a, extra_env={'VC_DRYRUN': '1'})
    check('dry run: exit code 0', rc == 0, out[-500:])
    check('dry run: the files are as they were', {p.name: p.stat().st_size for p in a.iterdir() if p.is_file()} == sizes)

    print('== convert.bat (without subfolders)')
    rc, out = run_bat(BAT, a)
    (d / 'run1.txt').write_text(out, 'utf-8')
    check('exit code 1 (the expected error of t16)', rc == 1, out[-800:])

    i = probe(a / 't01 plain.mkv')
    check('t01: the result is there, the source deleted', i and not (a / 't01 plain.mp4').exists())
    if i:
        v = streams(i, 'video')[0]; au = streams(i, 'audio')[0]
        check('t01: HEVC 1200x676 10-bit', (v['codec_name'], v['width'], v['height'], v['pix_fmt']) == ('hevc', 1200, 676, 'yuv420p10le'), v)
        check('t01: AAC copied (128k)', au['codec_name'] == 'aac' and abs(int(i['format'].get('bit_rate', 0))) > 0)
        check('t01: the CONVERTED_* tags', i['format'].get('tags', {}).get('CONVERTED_FROM') == 't01 plain.mp4', i['format'].get('tags'))

    i = probe(a / 't02 multitrack.mkv')
    check('t02: replaced in place', i and i['format'].get('tags', {}).get('CONVERTED_FROM') == 't02 multitrack.mkv')
    if i:
        aus = streams(i, 'audio'); subs = streams(i, 'subtitle')
        check('t02: 3 audio tracks', len(aus) == 3, [s['codec_name'] for s in aus])
        check('t02: all audio is AAC', all(s['codec_name'] == 'aac' for s in aus), [s['codec_name'] for s in aus])
        check('t02: a standard 5.1', len(aus) == 3 and aus[1].get('channel_layout') == '5.1', aus[1].get('channel_layout') if len(aus) > 1 else '')
        check('t02: audio languages and title', [s.get('tags', {}).get('language') for s in aus[:2]] == ['rus', 'eng']
              and aus[1].get('tags', {}).get('title') == 'Original 5.1', [s.get('tags') for s in aus])
        check('t02: 2 subtitles, their languages', [s.get('tags', {}).get('language') for s in subs] == ['rus', 'eng'], [s.get('tags') for s in subs])
        check('t02: subtitle flags as in the source', [(s['disposition']['default'], s['disposition']['forced']) for s in subs] == [(0, 0), (0, 1)],
              [s['disposition'] for s in subs])
        att = [s for s in i['streams'] if s['codec_type'] == 'attachment']
        check('t02: the font is kept', any(s.get('tags', {}).get('filename', '').endswith('arial.ttf')
                                           and s.get('codec_name') == 'ttf' for s in att), att)
        check('t02: one video track', len(streams(i, 'video')) == 1)

    check('t03: no audio - compressed', (a / 't03 no audio.mkv').exists() and not (a / 't03 no audio.mp4').exists())
    check('t04: no gain - the source is intact', (a / 't04 tiny bitrate.mp4').exists()
          and (a / 't04 tiny bitrate.mp4').stat().st_size == sizes['t04 tiny bitrate.mp4']
          and not (a / 't04 tiny bitrate.mkv').exists())
    skip = (a / 'convert-skip.txt').read_text('utf-8') if (a / 'convert-skip.txt').exists() else ''
    check('t04: written to convert-skip.txt', 't04 tiny bitrate.mp4' in skip, skip)
    check('t05: already HEVC - untouched', (a / 't05 already hevc.mkv').stat().st_size == sizes['t05 already hevc.mkv'])
    check('t06: the subfolder is untouched', (a / 'sub' / 't06 in subfolder.mp4').exists())
    check('t07: special characters in the name', (a / "t07 it's & [x] «ёлки» 100% !.mkv").exists()
          and not (a / "t07 it's & [x] «ёлки» 100% !.mp4").exists())
    i = probe(a / 't08 hdr.mkv')
    if i:
        v = streams(i, 'video')[0]
        check('t08: HDR tags and 10 bits kept', (v.get('color_transfer'), v.get('color_primaries'), v['pix_fmt'], v['width'])
              == ('smpte2084', 'bt2020', 'yuv420p10le', 1200), v)
    i1 = probe(a / 'same.mkv'); i2 = probe(a / 'same_converted.mkv')
    check('same: the mkv replaced in place, the mp4 -> same_converted.mkv',
          i1 and i2 and i1['format']['tags'].get('CONVERTED_FROM') == 'same.mkv'
          and i2['format']['tags'].get('CONVERTED_FROM') == 'same.mp4' and not (a / 'same.mp4').exists())
    check('rec: the interrupted run is finished', not (a / 'rec.mp4').exists() and (a / 'rec.mkv').stat().st_mtime == rec_mtime)
    i = probe(a / 't11 interlaced.mkv')
    check('t11: .ts compressed, progressive frames', i and streams(i, 'video')[0].get('field_order') in (None, 'progressive'),
          i and streams(i, 'video')[0].get('field_order'))
    i = probe(a / 't12 pcm 6ch no layout.mkv')
    check('t12: 6 channels without a layout -> AAC 5.1', i and streams(i, 'audio')[0]['codec_name'] == 'aac'
          and streams(i, 'audio')[0].get('channel_layout') == '5.1', i and streams(i, 'audio'))
    check('t13: 3gp 176x144 compressed', (a / 't13 phone.mkv').exists() and not (a / 't13 phone.3gp').exists())
    i = probe(a / 't14 with cover.mkv')
    check('t14: mp4 with a cover compressed', i and len(streams(i, 'video')) == 1 and not (a / 't14 with cover.mp4').exists())
    i = probe(a / 't15 mov_text.mkv')
    check('t15: mov_text -> srt', i and [s['codec_name'] for s in streams(i, 'subtitle')] == ['subrip'], i and streams(i, 'subtitle'))
    check('t16: truncated - an error, the source is intact', (a / 't16 truncated.mkv').stat().st_size == sizes['t16 truncated.mkv']
          and 'ERROR' in out)
    i = probe(a / 't17 tiny 128x72.mkv')
    check('t17: 128x72 compressed (with x265 if NVENC refuses it)', i is not None and not (a / 't17 tiny 128x72.mp4').exists(), out[-1500:])
    check('no .part leftovers', not list(a.rglob('*.part')))
    log = (a / 'convert-log.txt').read_text('utf-8')
    check('log: the interrupted run is finished', 'finished an earlier run' in log)

    print('== convert_recursive.bat (with subfolders)')
    rc, out = run_bat(BAT_R, a)
    (d / 'run2.txt').write_text(out, 'utf-8')
    check('t06: the subfolder is compressed', (a / 'sub' / 't06 in subfolder.mkv').exists()
          and not (a / 'sub' / 't06 in subfolder.mp4').exists(), out[-800:])
    check('t04: skipped thanks to convert-skip.txt', 'does not shrink (checked before)' in out, out[-800:])
    check('the compressed ones are skipped', 'already compressed by this script' in out)

    print('== the batch file copied into a folder, no arguments (run from another folder)')
    b = d / 'b'
    b.mkdir()
    shutil.copy(BAT, b / 'convert.bat')
    ff(*video('1280x720'), *A8, *X264, b / 'один.mp4')
    os.utime(b / 'один.mp4', (OLD, OLD))
    rc, out = run_bat(b / 'convert.bat', cwd=str(WORK))
    check('finds its own folder', rc == 0 and (b / 'один.mkv').exists() and not (b / 'один.mp4').exists(), out[-800:])

    print('== protection: a drive root is not processed')
    g = d / 'guard'
    g.mkdir()
    shutil.copy(b / 'один.mkv', g / 'x.mkv')
    letter = next(L for L in 'QRTUVWYZ' if not pathlib.Path(f'{L}:\\').exists())
    subprocess.run(['subst', f'{letter}:', str(g)], check=True)
    try:
        rc, out = run_bat(BAT_R, f'{letter}:\\')
        check('a drive root: refused', rc == 1 and 'Refused' in out, out[-500:])
    finally:
        subprocess.run(['subst', f'{letter}:', '/d'])


def test_file_and_force():
    d = WORK / 'force'
    d.mkdir(parents=True)

    print('== a selected file: only it is processed')
    c = d / 'c'
    c.mkdir()
    for name in ('one.mp4', 'neighbor.mp4'):
        ff(*video('1280x720'), *A8, *X264, c / name)
    make_old(c)
    rc, out = run_bat(BAT, c / 'one.mp4')
    check('file: only the selected one is compressed', (c / 'one.mkv').exists() and not (c / 'one.mp4').exists()
          and (c / 'neighbor.mp4').exists() and not (c / 'neighbor.mkv').exists(), out[-600:])
    check('file: the plan says "File:", not "Folder:"', 'File: ' in out and 'Folder: ' not in out, out[-600:])

    print('== several selected files and an "@file" list (Cyrillic names: the list is UTF-8)')
    for name in ('два.mp4', 'три.mp4', 'четыре.mp4'):
        ff(*video('1280x720'), *A8, *X264, c / name)
    make_old(c)
    rc, out = run_bat(BAT, c / 'два.mp4', c / 'три.mp4', extra_env={'VC_DRYRUN': '1'})
    check('files: the plan says "Files: 2 selected in ..."', f'Files: 2 selected in {c}' in out and 'To compress: 2 file' in out,
          out[-600:])
    lst = d / 'список.txt'
    lst.write_text(f'{c / "два.mp4"}\r\n\r\n  {c / "четыре.mp4"}  \r\n', 'utf-8')
    rc, out = run_bat(BAT, '@' + str(lst))
    check('list: the files from it are compressed, the others are untouched',
          all((c / f'{n}.mkv').exists() and not (c / f'{n}.mp4').exists() for n in ('два', 'четыре'))
          and (c / 'три.mp4').exists() and not (c / 'три.mkv').exists() and (c / 'neighbor.mp4').exists(), out[-600:])
    check('list: our own list is kept (only the temporary lists of the menu item are deleted)', lst.exists())

    print('== the forced mode (convert_force.bat)')
    f = d / 'f'
    f.mkdir()
    ff(*video('1200x676'), *A8, *HEVC, '-b:v', '8M', f / 'compact fat.mkv')          # HEVC 1200, but with a high bitrate
    ff(*video('1200x676'), *A8, *HEVC, '-b:v', '60k', f / 'compact lean.mkv')        # re-encoding would only bloat it
    ff(*video('1200x676'), *A8, *HEVC, '-b:v', '8M', '-metadata', 'CONVERTED_BY=video-convert w1200 cq24',
       '-metadata', 'CONVERTED_FROM=already compressed.mkv', f / 'already compressed.mkv')   # as if by an older version
    make_old(f)
    sizes = {p.name: p.stat().st_size for p in f.iterdir()}
    rc, out = run_bat(BAT, f)
    check('the normal mode skips all of them', {p.name: p.stat().st_size for p in f.iterdir() if p.suffix == '.mkv'} == sizes, out[-600:])
    rc, out = run_bat(BAT_F, f)
    (d / 'force_run.txt').write_text(out, 'utf-8')
    i = probe(f / 'compact fat.mkv')
    check('force: the compact fat one is re-encoded in place', i and i['format']['tags'].get('CONVERTED_FROM') == 'compact fat.mkv'
          and (f / 'compact fat.mkv').stat().st_size < sizes['compact fat.mkv'], out[-800:])
    i = probe(f / 'already compressed.mkv')
    check('force: the compressed one is re-encoded again', i and (f / 'already compressed.mkv').stat().st_size < sizes['already compressed.mkv']
          and 'cq26' in i['format']['tags'].get('CONVERTED_BY', ''), i and i['format'].get('tags'))
    check('force: the lean one is not bloated - the source is intact', (f / 'compact lean.mkv').stat().st_size == sizes['compact lean.mkv']
          and 'bigger than the source' in out, out[-800:])
    check('force: no _converted duplicates', not list(f.glob('*_converted*')))


def test_fullres():
    d = WORK / 'fullres'
    d.mkdir(parents=True)
    ff(*video(), *A8, *X264, d / '1080p.mp4')
    # odd sides (like screen recordings): 4:2:0 cannot be encoded so, x264 4:4:4 can
    ff(*video('641x361'), *A8, '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '16', '-pix_fmt', 'yuv444p', '-c:a', 'aac',
       d / 'odd 641x361.mkv')
    ff(*video('1200x676'), *A8, *HEVC, '-b:v', '8M', d / 'hevc fat.mkv')        # "compact" for the normal mode
    ff(*video('1200x676'), *A8, *HEVC, '-b:v', '8M', '-metadata', 'CONVERTED_BY=video-convert w1200 cq26 10bit',
       '-metadata', 'CONVERTED_FROM=already compressed.mkv', d / 'already compressed.mkv')
    (d / 'sub').mkdir()
    ff(*video('1280x720'), *A8, *X264, d / 'sub' / 'in subfolder.mp4')
    make_old(d)
    sizes = {p.name: p.stat().st_size for p in d.iterdir() if p.is_file()}

    print('== convert_fullres.bat (original resolution, without subfolders)')
    rc, out = run_bat(BAT_FR, d)
    (d.parent / 'fullres_run1.txt').write_text(out, 'utf-8')
    check('fullres: exit code 0, the plan says "original resolution"', rc == 0 and 'original resolution' in out, out[-800:])
    i = probe(d / '1080p.mkv')
    v = i and streams(i, 'video')[0]
    check('fullres: 1080p stays 1920x1080, HEVC 10-bit', v and (v['codec_name'], v['width'], v['height'], v['pix_fmt'])
          == ('hevc', 1920, 1080, 'yuv420p10le') and not (d / '1080p.mp4').exists(), v or out[-800:])
    check('fullres: the fullres tag', i and 'fullres' in i['format'].get('tags', {}).get('CONVERTED_BY', ''), i and i['format'].get('tags'))
    i = probe(d / 'odd 641x361.mkv')
    v = i and streams(i, 'video')[0]
    check('fullres: 641x361 -> 640x360', v and (v['width'], v['height']) == (640, 360)
          and i['format'].get('tags', {}).get('CONVERTED_FROM') == 'odd 641x361.mkv', v or out[-800:])
    i = probe(d / 'hevc fat.mkv')
    check('fullres: HEVC is not skipped as compact, re-encoded in place', i and i['format'].get('tags', {}).get('CONVERTED_FROM')
          == 'hevc fat.mkv' and (d / 'hevc fat.mkv').stat().st_size < sizes['hevc fat.mkv'], out[-800:])
    check('fullres: the compressed one is skipped', (d / 'already compressed.mkv').stat().st_size == sizes['already compressed.mkv']
          and 'already compressed by this script' in out, out[-800:])
    check('fullres: the subfolder is untouched', (d / 'sub' / 'in subfolder.mp4').exists())

    print('== convert_fullres_recursive.bat (original resolution, with subfolders)')
    rc, out = run_bat(BAT_FRR, d)
    (d.parent / 'fullres_run2.txt').write_text(out, 'utf-8')
    i = probe(d / 'sub' / 'in subfolder.mkv')
    v = i and streams(i, 'video')[0]
    check('fullres+subfolders: the subfolder is compressed, 1280x720', v and (v['width'], v['height']) == (1280, 720)
          and not (d / 'sub' / 'in subfolder.mp4').exists(), out[-800:])
    check('fullres+subfolders: the plan says "with subfolders"', 'with subfolders' in out, out[-800:])

    print('== convert-skip.txt: records of the original-resolution mode have their own mark')
    s = WORK / 'fullres_skip'
    s.mkdir()
    ff(*video(), *A8, *HEVC, '-b:v', '60k', s / 'lean 1080p.mkv')        # at the original resolution it would only grow
    ff(*video('1280x720'), *A8, *X264, s / 'checked.mp4')
    make_old(s)
    lean = (s / 'lean 1080p.mkv').stat().st_size
    size = (s / 'checked.mp4').stat().st_size
    (s / 'convert-skip.txt').write_text(f'{size}\tchecked.mp4\n', 'utf-8')    # as if it did not shrink in the normal mode
    rc, out = run_bat(BAT_FR, s)
    (s.parent / 'fullres_run3.txt').write_text(out, 'utf-8')
    skip = (s / 'convert-skip.txt').read_text('utf-8')
    check('skip: the lean one is kept at the original resolution and written with the fullres mark',
          (s / 'lean 1080p.mkv').stat().st_size == lean and f'{lean}\tlean 1080p.mkv\tfullres' in skip, skip + out[-600:])
    check('skip: a record of the normal mode applies without downscaling too', not (s / 'checked.mkv').exists()
          and 'does not shrink (checked before)' in out, out[-600:])
    rc, out = run_bat(BAT, s, extra_env={'VC_DRYRUN': '1'})
    check('skip: a record with the fullres mark does not stop downscaling', 'To compress: 1 file' in out
          and 'Skipped (1): does not shrink' in out, out[-600:])


def test_mac_and_mov():
    d = WORK / 'mac'
    d.mkdir(parents=True)
    ff(*video('1280x720'), *A8, *X264, '-f', 'mov', d / 'клип.MOV')
    # a vertical phone video: the frame is stored as 1280x720, the rotation is written in the container
    ff(*video('1280x720'), *A8, *X264, d / 'flat.mp4')
    ff('-display_rotation:v:0', '-90', '-i', d / 'flat.mp4', '-map', '0', '-c', 'copy', '-f', 'mov', d / 'vertical.MOV')
    (d / 'flat.mp4').unlink()
    # macOS helper files "._name" (AppleDouble, 4 KB): they come from a Mac hidden, but not always
    apple = bytes.fromhex('0005160700020000') + bytes(4088)
    for name in ('._клип.MOV', '._vertical.MOV'):
        (d / name).write_bytes(apple)
    ff(*video('1280x720'), *A8, *X264, d / 'hidden.mp4')
    for name in ('._клип.MOV', 'hidden.mp4'):
        subprocess.run(['attrib', '+h', str(d / name)], check=True)
    make_old(d)

    print('== MOV, a vertical video, macOS "._" helper files and hidden files')
    rc, out = run_bat(BAT, d, extra_env={'VC_DRYRUN': '1'})
    check('mac: 2 files in the plan, no complaints about "._" and the hidden file', 'To compress: 2 file' in out
          and 'cannot be read' not in out and '   ! ' not in out, out[-800:])
    rc, out = run_bat(BAT, d)
    (d.parent / 'mac_run.txt').write_text(out, 'utf-8')
    i = probe(d / 'клип.mkv')
    v = i and streams(i, 'video')[0]
    check('mac: клип.MOV compressed to 1200x676', v and (v['width'], v['height']) == (1200, 676) and not (d / 'клип.MOV').exists(),
          v or out[-800:])
    i = probe(d / 'vertical.mkv')
    v = i and streams(i, 'video')[0]
    check('mac: the vertical one is upright: 720x1280, no rotation tag', v and (v['width'], v['height']) == (720, 1280)
          and not any('rotation' in sd for sd in v.get('side_data_list', [])), v or out[-800:])
    check('mac: "._" and the hidden file are untouched', (d / '._клип.MOV').read_bytes() == apple
          and (d / '._vertical.MOV').read_bytes() == apple and (d / 'hidden.mp4').exists()
          and not (d / 'hidden.mkv').exists())
    rc, out = run_bat(BAT, d / '._vertical.MOV', extra_env={'VC_DRYRUN': '1'})
    check('mac: a selected "._" is skipped without complaints', 'macOS helper file' in out and 'cannot be read' not in out, out[-600:])


def test_language():
    d = WORK / 'lang'
    d.mkdir(parents=True)
    for name in ('default.mp4', 'english.mp4', 'russian.mp4'):
        ff(*video('1280x720'), *A8, *X264, d / name)
    make_old(d)
    log = d / 'convert-log.txt'

    print('== the interface language: English by default, Russian with VC_LANG=ru')
    rc, out = run_bat(BAT, d / 'default.mp4', extra_env={'VC_LANG': None})
    check('no VC_LANG: English', rc == 0 and 'File: ' in out and 'source deleted' in out and 'Done in ' in out, out[-800:])
    bare = lambda s: s.replace(str(d), '')        # the folder itself may have Cyrillic in its path
    check('no VC_LANG: not a single Cyrillic letter on the screen', not CYRILLIC.search(bare(out)), CYRILLIC.findall(bare(out))[:20])
    text = log.read_text('utf-8')
    check('no VC_LANG: the log is in English', '==== start: ' in text and '==== result: Done in' in text
          and not CYRILLIC.search(bare(text)), text)
    log.unlink()
    rc, out = run_bat(BAT, d / 'english.mp4', extra_env={'VC_LANG': 'EN '})
    check('VC_LANG=en: English', rc == 0 and 'File: ' in out and not CYRILLIC.search(bare(out)), out[-800:])
    log.unlink()
    rc, out = run_bat(BAT, d / 'russian.mp4', extra_env={'VC_LANG': 'ru', 'VC_DRYRUN': '1'})
    check('VC_LANG=ru, dry run: the plan is in Russian', 'Файл: ' in out and 'Сжать: 1 файл' in out
          and 'Настройки: ширина до 1200' in out, out[-800:])
    rc, out = run_bat(BAT, d / 'russian.mp4', extra_env={'VC_LANG': 'ru'})
    check('VC_LANG=ru: the run is in Russian', rc == 0 and 'исходник удалён' in out and 'Готово за' in out
          and (d / 'russian.mkv').exists(), out[-800:])
    text = log.read_text('utf-8')
    check('VC_LANG=ru: the log is in Russian', '==== запуск: ' in text and '==== итог: Готово за' in text, text)


def cut(src, dst, start, length=20):
    dur = float(probe(src)['format'].get('duration', 0) or 0)
    start = min(start, max(0, dur / 2 - length))
    ff('-ss', start, '-i', src, '-t', length, '-map', '0', '-c', 'copy', dst)
    os.utime(dst, (OLD, OLD))


REAL_EXTS = {'.mp4', '.m4v', '.mov', '.mkv', '.webm', '.avi', '.wmv', '.flv', '.ts', '.m2ts', '.mts', '.mpg', '.mpeg', '.vob', '.3gp'}


def real_sources():
    """Real files for --real: the paths after the switch or from tests/real_sources.txt (one per line, # - a comment).
    A file is taken as it is, a folder gives its first two videos by name (subfolders too). The files themselves are
    not changed: pieces are cut out of them (or they are copied whole) into tests/_work."""
    args = [a for a in sys.argv[sys.argv.index('--real') + 1:] if not a.startswith('--')]
    lst = ROOT / 'tests' / 'real_sources.txt'
    if not args and lst.exists():
        args = [l.strip() for l in lst.read_text('utf-8-sig').splitlines() if l.strip() and not l.strip().startswith('#')]
    picks = []
    for a in args:
        p = pathlib.Path(a)
        if p.is_file():
            picks.append(p)
        elif p.is_dir():
            picks += sorted(q for q in p.rglob('*') if q.suffix.lower() in REAL_EXTS and q.is_file()
                            and not q.name.startswith('._'))[:2]
        else:
            print('   no such path:', a)
    return picks


def test_real():
    d = WORK / 'real'
    d.mkdir(parents=True)
    picks = real_sources()
    print('== real files:', len(picks), '' if picks else '(the paths go after --real or into tests/real_sources.txt)')
    srcinfo = {}
    for k, p in enumerate(picks):
        dst = d / f'r{k} {p.stem[:40]}{p.suffix}'
        try:
            cut(p, dst, 600)
        except RuntimeError as e:
            # e.g. an iPhone MOV: its mebx data tracks cannot be cut - a small file is taken whole
            if p.stat().st_size > 400 * 2**20:
                print(f'   {p.name}: a piece cannot be cut and the whole file is big - skipped ({e})')
                continue
            shutil.copyfile(p, dst)
            os.utime(dst, (OLD, OLD))
        srcinfo[dst.stem] = probe(dst)
    if not srcinfo:
        return
    stamp = {p.stem: (p.stat().st_size, p.stat().st_mtime) for p in d.iterdir() if p.stem in srcinfo}
    rc, out = run_bat(BAT, d)
    (d / 'run.txt').write_text(out, 'utf-8')
    print(out[-2500:])
    for stem, si in srcinfo.items():
        v0 = streams(si, 'video')[0]
        tags = si['format'].get('tags') or {}
        if (v0['codec_name'] in ('hevc', 'av1', 'vp9') and v0['width'] <= 1200) or 'CONVERTED_BY' in tags:
            # compact or compressed by this script already (a piece of a compressed film keeps the tags) - left as it was
            src = next(d.glob(glob.escape(stem) + '.*'))
            check(f'{stem}: compact or compressed already - untouched', (src.stat().st_size, src.stat().st_mtime) == stamp.get(stem))
            continue
        o = probe(d / (stem + '.mkv'))
        if not o or o['format'].get('tags', {}).get('CONVERTED_FROM') is None:
            check(f'{stem}: compressed', False, 'no result')
            continue
        sa, oa = streams(si, 'audio'), streams(o, 'audio')
        ss, os_ = streams(si, 'subtitle'), streams(o, 'subtitle')
        check(f'{stem}: audio {len(sa)} -> {len(oa)}, subtitles {len(ss)} -> {len(os_)}',
              len(sa) == len(oa) and len(ss) == len(os_))
        check(f'{stem}: audio in a standard layout', all(s.get('channel_layout') in ('mono', 'stereo', '5.1') for s in oa),
              [s.get('channel_layout') for s in oa])
        # "und" (not set, like on an iPhone) stays unset in MKV - there is simply no tag
        lang = lambda s: s.get('tags', {}).get('language') or 'und'
        check(f'{stem}: audio and subtitle languages kept', [lang(s) for s in sa + ss] == [lang(s) for s in oa + os_],
              ([lang(s) for s in sa + ss], [lang(s) for s in oa + os_]))
        sv, ov = streams(si, 'video')[0], streams(o, 'video')[0]
        if sv.get('color_transfer') in ('smpte2084', 'arib-std-b67'):
            check(f'{stem}: HDR kept', ov.get('color_transfer') == sv.get('color_transfer') and ov['pix_fmt'] == 'yuv420p10le', ov)
        if any(abs(int(float(sd.get('rotation', 0)))) == 90 for sd in sv.get('side_data_list', [])):
            check(f'{stem}: a vertical one - the frame is turned', ov['height'] > ov['width'], ov)


if __name__ == '__main__':
    WORK.mkdir(parents=True, exist_ok=True)
    for child in WORK.iterdir():          # not the folder itself: File Explorer or an editor may hold it open
        shutil.rmtree(child) if child.is_dir() else child.unlink()
    test_synthetic()
    test_file_and_force()
    test_fullres()
    test_mac_and_mov()
    test_language()
    if '--real' in sys.argv:
        test_real()
    print('\nRESULT:', 'all passed' if not FAILS else f'{len(FAILS)} failed: ' + '; '.join(FAILS))
    sys.exit(1 if FAILS else 0)
