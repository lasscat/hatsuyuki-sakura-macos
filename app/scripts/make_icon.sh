#!/usr/bin/env bash
# Extract the Windows PE application icon from a local read-only hatsuyuki.exe
# and build a native macOS Retina AppIcon.icns under build/icon/AppIcon.icns.
#
# Usage:
#   ./app/scripts/make_icon.sh <game_dir_or_exe> [output_icns]
#
# Requires only built-in macOS tools (python3, sips, iconutil).
# Never writes into the game directory.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

INPUT_PATH="${1:-${HATSUYUKI_DATA_DIR:-}}"
OUTPUT_ICNS="${2:-$REPO_ROOT/build/icon/AppIcon.icns}"

if [[ -z "$INPUT_PATH" ]]; then
    echo "Usage: $0 <game_dir_or_hatsuyuki.exe> [output_icns]" >&2
    exit 2
fi

if [[ -d "$INPUT_PATH" ]]; then
    EXE_PATH="$INPUT_PATH/hatsuyuki.exe"
else
    EXE_PATH="$INPUT_PATH"
fi

if [[ ! -f "$EXE_PATH" ]]; then
    echo "Error: executable not found: $EXE_PATH" >&2
    exit 1
fi

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/hatsuyuki_icon.XXXXXX")"
trap 'rm -rf "$WORK_DIR"' EXIT

RAW_DIR="$WORK_DIR/raw"
ICONSET_DIR="$WORK_DIR/AppIcon.iconset"
mkdir -p "$RAW_DIR" "$ICONSET_DIR" "$(dirname "$OUTPUT_ICNS")"

# Parse PE32/PE32+ RT_GROUP_ICON (14) and RT_ICON (3) resources directly to PNGs.
/usr/bin/python3 - "$EXE_PATH" "$RAW_DIR" <<'PY'
import os
import struct
import sys
import zlib

exe_path, out_dir = sys.argv[1], sys.argv[2]

with open(exe_path, "rb") as f:
    data = f.read()

if len(data) < 0x40 or data[:2] != b"MZ":
    sys.exit("Not a valid PE executable (missing MZ header).")

e_lfanew = struct.unpack_from("<I", data, 0x3C)[0]
if data[e_lfanew:e_lfanew + 4] != b"PE\0\0":
    sys.exit("Not a valid PE executable (missing PE signature).")

num_sec = struct.unpack_from("<H", data, e_lfanew + 6)[0]
opt_size = struct.unpack_from("<H", data, e_lfanew + 20)[0]
opt_off = e_lfanew + 24
magic = struct.unpack_from("<H", data, opt_off)[0]
if magic == 0x20B:
    rsrc_dd_off = opt_off + 112 + 2 * 8
elif magic == 0x10B:
    rsrc_dd_off = opt_off + 96 + 2 * 8
else:
    sys.exit(f"Unsupported PE optional header magic: {hex(magic)}")

rsrc_rva, _ = struct.unpack_from("<II", data, rsrc_dd_off)
if rsrc_rva == 0:
    sys.exit("PE executable has no resource directory.")

sec_off = opt_off + opt_size
sections = []
for i in range(num_sec):
    s = sec_off + i * 40
    vsize, vaddr, rsize, rptr = struct.unpack_from("<IIII", data, s + 8)
    sections.append((vaddr, max(vsize, rsize), rptr))


def rva_to_off(rva):
    for vaddr, vsz, rptr in sections:
        if vaddr <= rva < vaddr + vsz:
            return rptr + (rva - vaddr)
    raise ValueError(f"RVA {hex(rva)} outside sections")


rsrc_base = rva_to_off(rsrc_rva)


def parse_dir(off):
    named, id_cnt = struct.unpack_from("<HH", data, off + 12)
    entries = []
    for i in range(named + id_cnt):
        name_id, data_off = struct.unpack_from("<II", data, off + 16 + i * 8)
        entries.append((name_id, data_off))
    return entries


icons = {}
groups = {}
for type_id, off1 in parse_dir(rsrc_base):
    if type_id in (3, 14) and (off1 & 0x80000000):
        for res_id, off2 in parse_dir(rsrc_base + (off1 & 0x7FFFFFFF)):
            if off2 & 0x80000000:
                for _, off3 in parse_dir(rsrc_base + (off2 & 0x7FFFFFFF)):
                    if not (off3 & 0x80000000):
                        drva, dsz = struct.unpack_from("<II", data, rsrc_base + off3)
                        doff = rva_to_off(drva)
                        blob = data[doff:doff + dsz]
                        if type_id == 3:
                            icons[res_id] = blob
                        elif res_id not in groups:
                            groups[res_id] = blob


def write_png_rgba(path, width, height, rgba_rows):
    def chunk(tag, payload):
        crc = zlib.crc32(tag + payload) & 0xFFFFFFFF
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", crc)

    raw = b"".join(b"\x00" + row for row in rgba_rows)
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", zlib.compress(raw, 9))
        + chunk(b"IEND", b"")
    )
    with open(path, "wb") as out:
        out.write(png)


def dib32_to_png(blob, out_path):
    hdr_size, w, h_raw, planes, bpp, comp = struct.unpack_from("<IiiHHI", blob, 0)
    if bpp != 32 or comp != 0:
        return False
    top_down = h_raw < 0
    h = abs(h_raw) // 2  # Windows icon DIBs store XOR + AND mask height (2x)
    if w <= 0 or h <= 0:
        return False
    px_off = hdr_size
    stride = w * 4
    if px_off + stride * h > len(blob):
        return False
    rows = []
    y_order = range(h) if top_down else range(h - 1, -1, -1)
    for y in y_order:
        src = blob[px_off + y * stride:px_off + (y + 1) * stride]
        dst = bytearray(stride)
        # BGRA -> RGBA
        dst[0::4] = src[2::4]
        dst[1::4] = src[1::4]
        dst[2::4] = src[0::4]
        dst[3::4] = src[3::4]
        rows.append(bytes(dst))
    write_png_rgba(out_path, w, h, rows)
    return True


if not groups:
    sys.exit("No RT_GROUP_ICON resources found.")

first_group_id = sorted(groups.keys())[0]
gblob = groups[first_group_id]
_, _, gcnt = struct.unpack_from("<HHH", gblob, 0)

extracted = {}
for i in range(gcnt):
    w, h, _, _, _, bpp, _, nid = struct.unpack_from("<BBBBHHIH", gblob, 6 + i * 14)
    w = w or 256
    h = h or 256
    blob = icons.get(nid)
    if not blob:
        continue
    out_png = os.path.join(out_dir, f"icon_{w}x{h}.png")
    if blob[:8] == b"\x89PNG\r\n\x1a\n":
        with open(out_png, "wb") as out:
            out.write(blob)
        extracted[w] = out_png
    elif bpp == 32 and w == h and dib32_to_png(blob, out_png):
        extracted[w] = out_png

if not extracted:
    sys.exit("No 32-bit or PNG icon entries could be decoded.")

max_sz = max(extracted.keys())
print(f"Extracted {len(extracted)} icon frames (largest: {max_sz}x{max_sz}).")
PY

# Pick native frame if available, otherwise resize from the largest extracted frame.
LARGEST_PNG="$(ls -1 "$RAW_DIR"/icon_*.png | sort -t_ -k2 -n | tail -n 1)"

emit_size() {
    local px="$1"
    local name="$2"
    local native="$RAW_DIR/icon_${px}x${px}.png"
    if [[ -f "$native" ]]; then
        cp "$native" "$ICONSET_DIR/$name"
    else
        /usr/bin/sips -z "$px" "$px" "$LARGEST_PNG" --out "$ICONSET_DIR/$name" >/dev/null
    fi
}

emit_size 16   "icon_16x16.png"
emit_size 32   "icon_16x16@2x.png"
emit_size 32   "icon_32x32.png"
emit_size 64   "icon_32x32@2x.png"
emit_size 128  "icon_128x128.png"
emit_size 256  "icon_128x128@2x.png"
emit_size 256  "icon_256x256.png"
emit_size 512  "icon_256x256@2x.png"
emit_size 512  "icon_512x512.png"
emit_size 1024 "icon_512x512@2x.png"

/usr/bin/iconutil -c icns "$ICONSET_DIR" -o "$OUTPUT_ICNS"
echo "Generated: $OUTPUT_ICNS"
