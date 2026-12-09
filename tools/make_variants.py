"""Builds the variants of the batch file from convert.bat, so that they never drift apart:

    convert_recursive.bat          VC_RECURSE=1             - the folder with its subfolders
    convert_force.bat              VC_FORCE=1               - the folder, forced, including already compressed and compact videos
    convert_fullres.bat            VC_WIDTH=0               - the folder without subfolders, the resolution is kept
    convert_fullres_recursive.bat  VC_WIDTH=0, VC_RECURSE=1 - the same with subfolders (the folder menu item)

Always edit convert.bat, then run: python tools/make_variants.py
"""
import pathlib

root = pathlib.Path(__file__).resolve().parent.parent
src = (root / 'convert.bat').read_bytes().decode('utf-8').replace('\r\n', '\n')
HEAD = 'rem  convert.bat - re-encodes videos to HEVC at a smaller resolution.'
LINE = 'rem  Takes the videos in THIS folder, without subfolders.'
DEEP = 'rem  Takes the videos in this folder AND ALL ITS SUBFOLDERS.'
FULLRES = [('set "VC_WIDTH=1200"', 'set "VC_WIDTH=0"')]
RECURSE = [('set "VC_RECURSE=0"', 'set "VC_RECURSE=1"')]
variants = {
    'convert_recursive.bat': [
        (HEAD, 'rem  convert_recursive.bat - re-encodes videos to HEVC at a smaller resolution.'),
        (LINE, DEEP),
        *RECURSE,
    ],
    'convert_force.bat': [
        (HEAD, 'rem  convert_force.bat - re-encodes videos to HEVC at a smaller resolution.'),
        (LINE, 'rem  FORCED: all videos in THIS folder without subfolders, including already compressed and compact ones.'),
        ('set "VC_FORCE=0"', 'set "VC_FORCE=1"'),
    ],
    'convert_fullres.bat': [
        (HEAD, 'rem  convert_fullres.bat - re-encodes videos to HEVC, KEEPS THE RESOLUTION.'),
        *FULLRES,
    ],
    'convert_fullres_recursive.bat': [
        (HEAD, 'rem  convert_fullres_recursive.bat - re-encodes videos to HEVC, KEEPS THE RESOLUTION.'),
        (LINE, DEEP),
        *FULLRES,
        *RECURSE,
    ],
}
for name, swaps in variants.items():
    out = src
    for old, new in swaps:
        assert out.count(old) == 1, f'convert.bat must contain exactly one: {old!r}'
        out = out.replace(old, new)
    (root / name).write_bytes(out.replace('\n', '\r\n').encode('utf-8'))   # CRLF, UTF-8 without BOM
    print('built', name)
