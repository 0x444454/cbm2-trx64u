#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build-copy overlay for the pinned SDK; print its path for pack_core.sh.

All modified translation units, and all users of Video's layout, are already
listed in SDK base/SIZED.txt. app_build.py recompiles them together for CBM-II.
The binary archives and public library ABI remain those of sdk.pin.
"""
import fcntl
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
PATCH = HERE / 'sdk-0.6.3-cbm2.patch'
ORIGINAL = {
    'base/src/coreapp/src/menuctl.cc': 'ffbc16580e592cd2cedb51798ca867beedd51a6387b3579f6a7c00fd48f6bed3',
    'base/src/coreapp/src/video.cc': 'b2c243547791d3958b664613b57b87e5c138b082aab2ba1dddf9dfae404e8a25',
    'base/src/coreapp/src/picture.cc': '467c24ec67acf6a52a9c519d2732904b369a9d813a84a67a7c1193b9931ad212',
    'base/inc/coreapp/src/video.h': 'c2f9e807b184978c236847887a43c652821c4b8db47ed6e2f906deffe654310c',
}


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def prepare(sdk):
    version = dict(line.split(' ', 1) for line in (sdk / 'VERSION').read_text().splitlines())
    pin = dict(line.strip().split('=', 1) for line in (ROOT / 'sdk.pin').read_text().splitlines()
               if line.strip() and not line.startswith('#'))
    if version.get('sdk') != '0.6.3' or version.get('commit') != '3b30599c':
        raise ValueError('CBM-II patches require sdk-0.6.3-3b30599c from sdk.pin; remove any SDK release override')
    if sha(sdk / 'lib/libtrxbase.a') != pin['base_archive_sha256']:
        raise ValueError('SDK base archive does not match sdk.pin; fetch the original SDK again')
    for name, digest in ORIGINAL.items():
        if sha(sdk / name) != digest:
            raise ValueError(f'SDK source differs from the pinned release: {name}')
    sized = set((sdk / 'base/SIZED.txt').read_text().splitlines())
    # No object compiled with the old Video layout may be reused from the base
    # archive. Its only SDK users are these per-core sources (checked with nm).
    for name in ['video', 'picture', 'menuctl', 'run', 'ui', 'engines', 'boot', 'fbwin']:
        if f'src/coreapp/src/{name}.cc' not in sized:
            raise ValueError(f'SDK no longer recompiles {name}.cc for each core')
    digest = hashlib.sha256(PATCH.read_bytes() + (sdk / 'VERSION').read_bytes()).hexdigest()
    dest = ROOT / '.sdk' / ('cbm2-0.1.9-' + digest[:16])
    marker = dest / 'CBM2_PATCH.json'
    if marker.is_file():
        saved = json.loads(marker.read_text())
        if (saved.get('patch_sha256') == digest and
                all((dest / n).is_file() and sha(dest / n) == h for n, h in saved['files'].items()) and
                sha(dest / 'lib/libtrxbase.a') == pin['base_archive_sha256']):
            return dest
        raise ValueError(f'Prepared SDK was modified; remove {dest} and run packaging again')
    temp = Path(tempfile.mkdtemp(prefix='cbm2-sdk-', dir=dest.parent))
    try:
        shutil.copytree(sdk, temp, dirs_exist_ok=True)
        for args in [['--check'], []]:
            subprocess.run(['git', 'apply', *args, str(PATCH)], cwd=temp, check=True)
        changed = list(ORIGINAL)
        # Keep the optional SDK menu simulator consistent with the compiled app.
        for name in ORIGINAL:
            source = name.split('/', 2)[2]
            target = 'menusim/' + source
            if (temp / target).is_file():
                shutil.copy2(temp / name, temp / target)
                changed.append(target)
        report = {'upstream_commit': version['commit'], 'patch_sha256': digest,
                  'files': {n: sha(temp / n) for n in changed}}
        (temp / 'CBM2_PATCH.json').write_text(json.dumps(report, indent=2) + '\n')
        temp.rename(dest)
        print('CBM-II: prepared SDK video geometry and menu fixes', file=sys.stderr)
    finally:
        if temp.exists():
            shutil.rmtree(temp)
    return dest


if __name__ == '__main__':
    try:
        if len(sys.argv) != 2:
            raise ValueError('usage: prepare_sdk.py ORIGINAL_SDK_DIRECTORY')
        (ROOT / '.sdk').mkdir(exist_ok=True)
        with (ROOT / '.sdk/cbm2-prepare.lock').open('w') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            print(prepare(Path(sys.argv[1]).resolve()))
    except (OSError, ValueError, subprocess.CalledProcessError) as e:
        sys.exit(f'CBM-II SDK preparation failed: {e}')
