#!/usr/bin/env python3
"""
Rewrite MIPS32R2 `rdhwr $rt, $29` (0x7c00e83b | rt<<16) to Realtek Taroko
`mflxc0 $rt, $8` (0x40604000 | rt<<16) strictly inside executable ELF sections
(SHF_EXECINSTR) of 32-bit little-endian MIPS binaries.
"""
import os, struct, sys

SHF_EXECINSTR = 0x4

def scan_or_patch_elf(path, check_only=False):
    with open(path, "rb") as f:
        data = bytearray(f.read())
    if len(data) < 52 or data[:4] != b"\x7fELF" or data[4] != 1 or data[5] != 1:
        return 0
    e_shoff = struct.unpack_from("<I", data, 32)[0]
    e_shentsize, e_shnum = struct.unpack_from("<HH", data, 46)
    if e_shoff == 0 or e_shnum == 0:
        return 0
    count = 0
    for idx in range(e_shnum):
        off = e_shoff + idx * e_shentsize
        if off + 40 > len(data):
            break
        sh_type, sh_flags, _, sh_offset, sh_size = struct.unpack_from("<IIIII", data, off + 4)
        if not (sh_flags & SHF_EXECINSTR) or sh_type == 8:
            continue
        end = min(len(data), sh_offset + sh_size)
        for pos in range(sh_offset, end - 3, 4):
            w = struct.unpack_from("<I", data, pos)[0]
            if (w & 0xffe0ffff) == 0x7c00e83b:
                if not check_only:
                    rt = (w >> 16) & 0x1f
                    struct.pack_into("<I", data, pos, 0x40604000 | (rt << 16))
                count += 1
    if count and not check_only:
        with open(path, "wb") as f:
            f.write(data)
    return count

def main():
    args = sys.argv[1:]
    check_only = False
    if args and args[0] == "--check":
        check_only = True
        args = args[1:]
    if len(args) != 1:
        sys.exit("usage: patch-taroko-tls.py [--check] <rootfs_dir>")
    root = args[0]
    total_insns = 0
    total_files = 0
    for dirpath, _, filenames in os.walk(root):
        for fn in filenames:
            p = os.path.join(dirpath, fn)
            if os.path.islink(p) or not os.path.isfile(p):
                continue
            if "/lib/modules/saturn/" in p or fn in ("libca-sdk.so", "libca-plat-user.so"):
                continue
            c = scan_or_patch_elf(p, check_only=check_only)
            if c:
                total_files += 1
                total_insns += c
                if check_only:
                    print(f"ERROR: unpatched rdhwr $rt,$29 ({c}) in {p}", file=sys.stderr)
    if check_only:
        if total_insns:
            sys.exit(f"patch-taroko-tls --check FAILED: {total_insns} unpatched instructions in {total_files} ELF files")
        print(f"patch-taroko-tls --check OK: 0 unpatched rdhwr $rt,$29 in {root}")
    else:
        print(f"patch-taroko-tls: patched {total_insns} instructions across {total_files} ELF files")

if __name__ == "__main__":
    main()
