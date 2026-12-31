#!/usr/bin/env python3
"""Bypass adbhelper 1.3.1 signature self-check in an unsigned repacked APK.

Usage: python apply_sigbypass_patch.py <unsigned-in.apk> <unsigned-out.apk>

Only patches 8 bytes in lib/arm64-v8a/libadbhelper.so:
  file/vaddr 0x1dd80 = entry of Java_b_s_m_s__Ljava_lang_String_2
  ff4305d1 (sub sp, sp, #0x150) -> c0035fd6 (ret)
Everything else is copied verbatim. Input must not contain META-INF signatures.
"""
import hashlib
import os
import sys
import zipfile

LIB = 'lib/arm64-v8a/libadbhelper.so'
LIB_SIZE = 1799592
PATCH_OFF = 0x1dd80
ORIG = bytes.fromhex('ff4305d1fc6f0fa9')
NEW = bytes.fromhex('c0035fd6fc6f0fa9')


def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    src, out = sys.argv[1], sys.argv[2]
    with zipfile.ZipFile(src) as zin:
        names = zin.namelist()
        sig = [n for n in names if n.startswith('META-INF/') and n.upper().endswith(('.SF', '.RSA', '.DSA', '.EC', '.MF'))]
        if sig:
            raise SystemExit('input still has signature files %r; use repack_apk.py to build an unsigned APK first' % sig)
        lib = zin.read(LIB)
        if len(lib) != LIB_SIZE:
            raise SystemExit('unexpected %s size %d (want %d) - different app version?' % (LIB, len(lib), LIB_SIZE))
        if lib[PATCH_OFF:PATCH_OFF + 8] != ORIG:
            raise SystemExit('unexpected bytes at 0x%x: %s' % (PATCH_OFF, lib[PATCH_OFF:PATCH_OFF + 8].hex()))
        patched = lib[:PATCH_OFF] + NEW + lib[PATCH_OFF + 8:]
        with zipfile.ZipFile(out, 'w') as zout:
            for info in zin.infolist():
                data = patched if info.filename == LIB else zin.read(info.filename)
                zi = zipfile.ZipInfo(info.filename, date_time=info.date_time)
                zi.compress_type = info.compress_type
                zi.external_attr = info.external_attr
                zout.writestr(zi, data)
    with zipfile.ZipFile(out) as z:
        bad = z.testzip()
        if bad:
            raise SystemExit('zip test failed: ' + bad)
        assert z.read(LIB)[PATCH_OFF:PATCH_OFF + 8] == NEW
    print('wrote', out, os.path.getsize(out), 'bytes')
    print('patched lib sha256', hashlib.sha256(patched).hexdigest())
    print('reminder: zipalign + sign with your key before installing (signature check is bypassed)')


if __name__ == '__main__':
    main()
