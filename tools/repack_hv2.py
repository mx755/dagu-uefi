#!/usr/bin/env python3
"""Repack a kShimC4dagu hv=3 boot image into an Android bootimg v2 (hv=2) image.

Why this exists (Xiaomi Pad 5 Pro 12.4 / dagu):
  make_boot.py preserves stock_boot_a.img's Android bootimg v3 header
  (header_version=3, os_version=0x1a000196). On dagu, booting Silicium UEFI
  -> Windows 11 through a v3 header hangs indefinitely at the Silicium spinner,
  even under a zero-logic pure_chainload_uefi jump.

  Repacking the exact same MultiBootKernelPatcher-patched kernel
  (stock kernel + kShim runtime + BootShim/UEFI.fd + manifest) and stock
  Android ramdisk into boot-dagu-silicium-v21.img's v2 header
  (header_version=2, os_version=0x1400013b, kaddr=0x8000, raddr=0x1000000,
  tags_addr=0x100, dtb_addr=0x1f00000) together with dagu-uefi-v21.dtb boots
  cleanly into the Windows 11 desktop with the full 8s dual-boot menu.

Author / adaptation credit: 酷安@牙酷9527
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import struct
import sys

BOOT_MAGIC = b"ANDROID!"
DEFAULT_PAGE_SIZE = 4096


def align_up(value: int, alignment: int) -> int:
    return (value + alignment - 1) // alignment * alignment


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def parse_bootimg_sections(blob: bytes, label: str) -> dict:
    if len(blob) < 4096 or blob[:8] != BOOT_MAGIC:
        raise ValueError(f"{label}: invalid Android boot image magic")

    hv_v2 = struct.unpack_from("<I", blob, 40)[0]
    if hv_v2 == 2:
        (
            kernel_size,
            kernel_addr,
            ramdisk_size,
            ramdisk_addr,
            second_size,
            second_addr,
            tags_addr,
            page_size,
            header_version,
            os_version,
        ) = struct.unpack_from("<10I", blob, 8)
        recovery_dtbo_size, recovery_dtbo_offset, header_size, dtb_size, dtb_addr = (
            struct.unpack_from("<IQIIQ", blob, 1632)
        )
        if page_size == 0 or (page_size & (page_size - 1)) != 0:
            raise ValueError(f"{label}: invalid v2 page_size={page_size}")

        off = page_size
        kernel = blob[off : off + kernel_size]
        off += align_up(kernel_size, page_size)
        ramdisk = blob[off : off + ramdisk_size]
        off += align_up(ramdisk_size, page_size)
        second = blob[off : off + second_size]
        off += align_up(second_size, page_size)
        recovery_dtbo = blob[off : off + recovery_dtbo_size]
        off += align_up(recovery_dtbo_size, page_size)
        dtb = blob[off : off + dtb_size]
        return {
            "header_version": header_version,
            "header_page": bytearray(blob[:page_size]),
            "page_size": page_size,
            "os_version": os_version,
            "kernel_addr": kernel_addr,
            "ramdisk_addr": ramdisk_addr,
            "second_addr": second_addr,
            "tags_addr": tags_addr,
            "header_size": header_size,
            "dtb_addr": dtb_addr,
            "kernel": kernel,
            "ramdisk": ramdisk,
            "second": second,
            "recovery_dtbo": recovery_dtbo,
            "dtb": dtb,
        }

    header_version_v3 = struct.unpack_from("<I", blob, 40)[0]
    if header_version_v3 in (3, 4):
        kernel_size, ramdisk_size, os_version, header_size = struct.unpack_from(
            "<4I", blob, 8
        )
        page_size = DEFAULT_PAGE_SIZE
        off = page_size
        kernel = blob[off : off + kernel_size]
        off += align_up(kernel_size, page_size)
        ramdisk = blob[off : off + ramdisk_size]
        return {
            "header_version": header_version_v3,
            "header_page": bytearray(blob[:page_size]),
            "page_size": page_size,
            "os_version": os_version,
            "header_size": header_size,
            "kernel": kernel,
            "ramdisk": ramdisk,
            "dtb": b"",
        }

    raise ValueError(
        f"{label}: unsupported header_version={header_version_v3} (expected 2, 3, or 4)"
    )


def repack_hv2(
    src_path: Path,
    template_path: Path,
    output_path: Path,
    dtb_path: Path | None = None,
    dtb_addr: int | None = None,
    partition_size: int = 201326592,
) -> dict:
    src = parse_bootimg_sections(src_path.read_bytes(), str(src_path))
    tpl = parse_bootimg_sections(template_path.read_bytes(), str(template_path))

    if tpl["header_version"] != 2:
        raise ValueError(
            f"template image must be Android bootimg v2 (got hv={tpl['header_version']})"
        )

    page_size = tpl["page_size"]
    kernel = src["kernel"]
    ramdisk = src["ramdisk"]
    dtb = dtb_path.read_bytes() if dtb_path is not None else tpl["dtb"]
    final_dtb_addr = tpl["dtb_addr"] if dtb_addr is None else dtb_addr

    if not kernel:
        raise ValueError("source image contains an empty kernel")

    hdr = bytearray(tpl["header_page"])
    # bootimg v2 offsets:
    #   8: kernel_size (u32), 16: ramdisk_size (u32), 24: second_size (u32)
    #   1632: recovery_dtbo_size (u32), 1636: recovery_dtbo_offset (u64)
    #   1644: header_size (u32), 1648: dtb_size (u32), 1652: dtb_addr (u64)
    struct.pack_into("<I", hdr, 8, len(kernel))
    struct.pack_into("<I", hdr, 16, len(ramdisk))
    struct.pack_into("<I", hdr, 24, 0)
    struct.pack_into("<I", hdr, 28, 0)
    struct.pack_into("<IQ", hdr, 1632, 0, 0)
    struct.pack_into("<IIQ", hdr, 1644, tpl["header_size"], len(dtb), final_dtb_addr)

    chunks = [
        bytes(hdr),
        kernel,
        b"\x00" * (align_up(len(kernel), page_size) - len(kernel)),
        ramdisk,
        b"\x00" * (align_up(len(ramdisk), page_size) - len(ramdisk)),
    ]
    if dtb:
        chunks.append(dtb)
        chunks.append(b"\x00" * (align_up(len(dtb), page_size) - len(dtb)))

    result = b"".join(chunks)
    if partition_size > 0 and len(result) > partition_size:
        raise ValueError(
            f"repacked image ({len(result)} B) exceeds partition_size ({partition_size} B)"
        )

    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_bytes(result)

    return {
        "output": str(output_path),
        "size": len(result),
        "partition_size": partition_size,
        "free": partition_size - len(result) if partition_size > 0 else None,
        "header_version": 2,
        "page_size": page_size,
        "os_version": hex(tpl["os_version"]),
        "kernel_addr": hex(tpl["kernel_addr"]),
        "ramdisk_addr": hex(tpl["ramdisk_addr"]),
        "tags_addr": hex(tpl["tags_addr"]),
        "dtb_addr": hex(final_dtb_addr),
        "packed_kernel_size": len(kernel),
        "packed_kernel_sha256": sha256_bytes(kernel),
        "ramdisk_size": len(ramdisk),
        "ramdisk_sha256": sha256_bytes(ramdisk),
        "dtb_size": len(dtb),
        "dtb_sha256": sha256_bytes(dtb) if dtb else None,
        "sha256": sha256_bytes(result),
    }


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Repack a kShimC4dagu hv=3 boot image into an hv=2 boot image."
    )
    parser.add_argument(
        "--src",
        type=Path,
        required=True,
        help="Input hv=3 (or hv=2/4) boot image generated by make_boot.py",
    )
    parser.add_argument(
        "--template",
        type=Path,
        required=True,
        help="Reference hv=2 boot image (e.g. boot-dagu-silicium-v21.img)",
    )
    parser.add_argument(
        "--dtb",
        type=Path,
        default=None,
        help="Optional external DTB to embed (defaults to template's embedded DTB)",
    )
    parser.add_argument(
        "--dtb-addr",
        type=lambda v: int(v, 0),
        default=None,
        help="Override dtb_addr (defaults to template's dtb_addr, e.g. 0x1f00000)",
    )
    parser.add_argument(
        "--partition-size",
        type=lambda v: int(v, 0),
        default=201326592,
        help="Target boot_a partition size in bytes (default: 201326592 / 192 MiB; 0 disables check)",
    )
    parser.add_argument(
        "--out",
        type=Path,
        required=True,
        help="Output hv=2 boot image path",
    )
    parser.add_argument(
        "--meta",
        type=Path,
        default=None,
        help="Optional JSON metadata output path",
    )
    args = parser.parse_args()

    meta = repack_hv2(
        src_path=args.src,
        template_path=args.template,
        output_path=args.out,
        dtb_path=args.dtb,
        dtb_addr=args.dtb_addr,
        partition_size=args.partition_size,
    )
    if args.meta is not None:
        args.meta.parent.mkdir(parents=True, exist_ok=True)
        args.meta.write_text(
            json.dumps(meta, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
        )
    print(json.dumps(meta, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
