#!/usr/bin/env python3
"""Build the self-extracting assets/adb for adbhelper.

Usage: python make_selfextract.py <accept4-aarch64-adb> <output-assets-adb>

The produced file starts with a /system/bin/sh script and has the ELF binary
appended right after the script text. On first run it writes the binary to
files/adb64, sets HOME/TMPDIR to files/home, then execs it.
"""
import hashlib
import sys

TEMPLATE = """#!/system/bin/sh
# ADBHelper arm64 (accept4) self-extracting wrapper.
# The ELF payload follows this text; adjust __OFF__/__SIZE__ only when regenerating.
D=/data/data/com.didjdk.adbhelper/files
B=$D/adb64
if [ "$(stat -c %s "$B" 2>/dev/null)" != "__SIZE__" ]; then
  tail -c +__OFF__ "$0" > "$B" || exit 1
  chmod 755 "$B" 2>/dev/null
fi
HOME=$D/home
TMPDIR=$D/home/tmp
mkdir -p "$HOME" "$TMPDIR" 2>/dev/null
export HOME TMPDIR
exec "$B" "$@"
"""


def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    inp, out = sys.argv[1], sys.argv[2]
    bin_data = open(inp, 'rb').read()
    if not bin_data.startswith(b'\x7fELF') or bin_data[4] != 2 or int.from_bytes(bin_data[18:20], 'little') != 183:
        raise SystemExit('input does not look like an aarch64 ELF')
    size = len(bin_data)
    off = 1
    for _ in range(20):
        s = TEMPLATE.replace('__SIZE__', str(size)).replace('__OFF__', str(off)).encode('ascii')
        new_off = len(s) + 1
        if new_off == off:
            break
        off = new_off
    else:
        raise SystemExit('offset did not converge')
    blob = s + bin_data
    assert blob[off - 1:] == bin_data
    open(out, 'wb').write(blob)
    print('wrapper bytes:', len(s), 'payload offset:', off, 'total:', len(blob))
    print('sha256:', hashlib.sha256(blob).hexdigest())


if __name__ == '__main__':
    main()
