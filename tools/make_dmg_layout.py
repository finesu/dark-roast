#!/usr/bin/env python3
"""Writes the look of the DMG window: tools/dmg/DS_Store, the file in which Finder keeps a folder's layout.

Usage: python3 tools/make_dmg_layout.py tools/dmg/DS_Store
Needs only the standard library. It writes the same bytes on every run and reads nothing from this Mac, so the
file can't hold a user name, a path or a disk of whoever ran it.
"""
import plistlib, struct, sys
from pathlib import Path

VOLUME = "Dark Roast"             # -volname in tools/release.sh
BACKGROUND = ".background.tiff"   # its name in the DMG
CONTENT = (680, 440)              # the background, in points
TITLE_BAR = 32                    # WindowBounds has the title bar in it
ORIGIN = (200, 200)
# The centres of the icons, from the top left of the background. The name of the app has to fall on its plate there.
ICONS = {
    "Dark Roast.app": (170, 218),
    "Applications": (510, 218),
    # Below the window, for people who show hidden files.
    BACKGROUND: (170, 640),
    ".DS_Store": (510, 640),
}


def utf16(text): return struct.pack(">I", len(text)) + text.encode("utf-16-be")


def pascal(text, size): return struct.pack(f"{size}p", text.encode("ascii"))


def alias():
    """An alias record, version 2. Finder finds the picture by its path in the volume: the dates and file numbers
    are different in every DMG, so they are zero here."""
    def tag(number, data): return struct.pack(">hH", number, len(data)) + data + b"\0" * (len(data) % 2)
    def name(text): return struct.pack(">H", len(text)) + text.encode("utf-16-be")
    body = struct.pack(">H28sI2sHI64sII4s4shhI2s10s", 0, pascal(VOLUME, 28), 0, b"H+", 5, 2,
                       pascal(BACKGROUND, 64), 0, 0, b"", b"", -1, -1, 0, b"", b"")
    body += tag(2, f"{VOLUME}:{BACKGROUND}".encode()) + tag(14, name(BACKGROUND)) + tag(15, name(VOLUME))
    body += tag(18, f"/{BACKGROUND}".encode()) + tag(19, f"/Volumes/{VOLUME}".encode())
    body += struct.pack(">hH", -1, 0)
    return struct.pack(">4sHH", b"", 8 + len(body), 2) + body


def records():
    def plist(data): return plistlib.dumps(data, fmt=plistlib.FMT_BINARY)
    window = {
        "WindowBounds": f"{{{{{ORIGIN[0]}, {ORIGIN[1]}}}, {{{CONTENT[0]}, {CONTENT[1] + TITLE_BAR}}}}}",
        "ShowToolbar": False, "ShowSidebar": False, "ContainerShowSidebar": False,
        "ShowStatusBar": False, "ShowPathbar": False, "ShowTabView": False,
    }
    icons = {
        "viewOptionsVersion": 1, "arrangeBy": "none", "iconSize": 128.0, "textSize": 13.0, "labelOnBottom": True,
        "showIconPreview": True, "showItemInfo": False, "gridSpacing": 100.0, "gridOffsetX": 0.0, "gridOffsetY": 0.0,
        "scrollPositionX": 0.0, "scrollPositionY": 0.0,
        # 2 is a picture. No pBBk record, the newer bookmark to it: it would describe the disk it was made on.
        "backgroundType": 2, "backgroundImageAlias": alias(),
        "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0,
    }
    def blob(data): return b"blob" + struct.pack(">I", len(data)) + data
    found = [(".", b"bwsp", blob(plist(window))), (".", b"icvp", blob(plist(icons))),
             (".", b"icvl", b"typeicnv"), (".", b"vSrn", b"long" + struct.pack(">I", 1))]
    found += [(name, b"Iloc", blob(struct.pack(">IIII", x, y, 0xFFFFFFFF, 0xFFFF0000))) for name, (x, y) in ICONS.items()]
    return sorted(found, key=lambda r: (r[0].lower(), r[1]))


def ds_store():
    """A B-tree with a single leaf, in blocks of a buddy allocator. A block's address is its offset plus the
    power of two of its size."""
    found = records()
    leaf = struct.pack(">II", 0, len(found)) + b"".join(utf16(name) + kind + data for name, kind, data in found)
    tree = struct.pack(">IIIII", 2, 0, len(found), 1, 4096)
    assert len(leaf) <= 4096, "the records need a second leaf"
    sizes = {"tree": 5, "root": 11, "leaf": 12}
    blocks = [2 ** sizes["root"] | sizes["root"], 2 ** sizes["tree"] | sizes["tree"], 2 ** sizes["leaf"] | sizes["leaf"]]
    root = struct.pack(">II", len(blocks), 0) + struct.pack(">256I", *blocks, *[0] * (256 - len(blocks)))
    root += struct.pack(">I", 1) + b"\x04DSDB" + struct.pack(">I", 1)
    for power in range(32):  # The free blocks: one of each size that isn't taken.
        free = [2 ** power] if 5 < power < 31 and power not in sizes.values() else []
        root += struct.pack(f">I{len(free)}I", len(free), *free)
    header = struct.pack(">4sIII", b"Bud1", 2048, 2048, 2048) + bytes.fromhex("0000100c000000870000200b00000000")
    data = bytearray(8192)
    for offset, part in ((0, header), (32, tree), (2048, root), (4096, leaf)):
        data[offset:offset + len(part)] = part
    return struct.pack(">I", 1) + bytes(data)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    Path(sys.argv[1]).write_bytes(ds_store())
