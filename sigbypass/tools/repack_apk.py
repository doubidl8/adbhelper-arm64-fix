#!/usr/bin/env python3
"""Replace assets/adb in an APK and strip old META-INF signatures.

Usage: python repack_apk.py <official-base.apk> <assets-adb-selfextract> <unsigned-out.apk>
"""
import os
import sys
import zipfile

DROP = {'assets/adb', 'META-INF/KEY0.SF', 'META-INF/KEY0.RSA', 'META-INF/MANIFEST.MF'}


def main():
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    orig, new_adb, out = sys.argv[1:4]
    with zipfile.ZipFile(orig, 'r') as zin, zipfile.ZipFile(out, 'w') as zout:
        for info in zin.infolist():
            if info.filename in DROP:
                continue
            if info.filename.startswith('META-INF/') and info.filename.upper().endswith(('.SF', '.RSA', '.DSA', '.EC', '.MF')):
                continue
            data = zin.read(info.filename)
            zi = zipfile.ZipInfo(info.filename, date_time=info.date_time)
            zi.compress_type = info.compress_type
            zi.external_attr = info.external_attr
            zout.writestr(zi, data)
        payload = open(new_adb, 'rb').read()
        zi = zipfile.ZipInfo('assets/adb', date_time=(2026, 12, 31, 0, 0, 0))
        zi.compress_type = zipfile.ZIP_DEFLATED
        zi.external_attr = 0o100755 << 16
        zout.writestr(zi, payload)
    print('wrote', out, os.path.getsize(out), 'bytes')


if __name__ == '__main__':
    main()
