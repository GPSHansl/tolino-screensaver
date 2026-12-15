#!/usr/bin/env python3
"""Patcht ein Tolino-Boot-Image (Android boot.img v0, gzip-cpio-Ramdisk).

- default.prop: ro.secure=0, ro.debuggable=1, ro.adb.secure=0, ADB per USB an
- init.rc: Root-Dienste
    rootcmd     startet /data/local/tmp/rootcmd.sh als root bei
                "setprop debug.rootcmd 1" (vorher auf 0 setzen)
    tolinoboot  startet /data/local/tmp/boot.sh als root nach dem Booten

Der adbd der Stock-Firmware ist ein Produktions-Build und laeuft trotz
ro.secure=0 nicht als root - daher die init-Dienste.

Aufruf:
    python3 patch_boot.py boot.img boot-patched.img
Flashen:
    fastboot flash boot boot-patched.img && fastboot reboot
"""

import gzip
import hashlib
import struct
import sys

PROPS = {
    "ro.secure": "0",
    "ro.adb.secure": "0",
    "ro.debuggable": "1",
    "persist.sys.usb.config": "mass_storage,adb",
    "persist.service.adb.enable": "1",
}

INIT_RC_BLOCK = b"""
service rootcmd /system/bin/sh /data/local/tmp/rootcmd.sh
    class main
    user root
    group root
    disabled
    oneshot

on property:debug.rootcmd=1
    start rootcmd

service tolinoboot /system/bin/sh /data/local/tmp/boot.sh
    class main
    user root
    group root
    disabled
    oneshot

on property:sys.boot_completed=1
    start tolinoboot
"""


def patch_props(body):
    lines = [l for l in body.decode().splitlines()
             if l.split("=", 1)[0].strip() not in PROPS]
    lines += [f"{k}={v}" for k, v in PROPS.items()]
    return ("\n".join(lines) + "\n").encode()


def patch_init_rc(body):
    # Bereits gepatchte Images: alten Block entfernen und neu anhaengen
    marker = b"\nservice rootcmd "
    if marker in body:
        body = body[:body.index(marker)].rstrip(b"\n") + b"\n"
    return body + INIT_RC_BLOCK


def rebuild_cpio(cpio):
    out = bytearray()
    i = 0
    done = set()
    while True:
        h = cpio[i:i + 110]
        if h[:6] not in (b"070701", b"070702"):
            raise ValueError(f"ungueltiger cpio-Header bei {i}")
        namesize = int(h[94:102], 16)
        filesize = int(h[54:62], 16)
        name = cpio[i + 110:i + 110 + namesize - 1].decode()
        npad = (110 + namesize + 3) & ~3
        namebytes = cpio[i + 110:i + npad]
        body = cpio[i + npad:i + npad + filesize]
        if name == "default.prop":
            body = patch_props(body)
            done.add(name)
        elif name == "init.rc":
            body = patch_init_rc(body)
            done.add(name)
        if name in done:
            h = h[:54] + b"%08X" % len(body) + h[62:]
        out += h + namebytes + body + b"\0" * ((-len(body)) % 4)
        i = i + npad + ((filesize + 3) & ~3)
        if name == "TRAILER!!!":
            break
    if done != {"default.prop", "init.rc"}:
        raise ValueError(f"nicht gefunden: {{'default.prop', 'init.rc'}} - {done}")
    out += b"\0" * ((-len(out)) % 512)
    return bytes(out)


def main(src, dst):
    data = open(src, "rb").read()
    if data[:8] != b"ANDROID!":
        raise ValueError("kein Android-Boot-Image")
    hdr = bytearray(data[:2048])
    kernel_size, _, ramdisk_size, _, second_size, _, _, page = struct.unpack("<8I", data[8:40])
    if second_size or page != 2048:
        raise ValueError("nur Images ohne second stage und mit 2048er Seiten unterstuetzt")

    kernel = data[page:page + kernel_size]
    roff = page * (1 + (kernel_size + page - 1) // page)
    ramdisk = gzip.compress(rebuild_cpio(gzip.decompress(data[roff:roff + ramdisk_size])),
                            compresslevel=9, mtime=0)

    struct.pack_into("<I", hdr, 16, len(ramdisk))
    sha = hashlib.sha1()
    for part in (kernel, ramdisk, b""):
        sha.update(part)
        sha.update(struct.pack("<I", len(part)))
    hdr[576:608] = sha.digest().ljust(32, b"\0")

    def pad(b):
        return b + b"\0" * ((-len(b)) % page)

    with open(dst, "wb") as f:
        f.write(bytes(hdr) + pad(kernel) + pad(ramdisk))
    print(f"geschrieben: {dst}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
