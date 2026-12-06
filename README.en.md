# Sogou E1 eMMC Partition Backup (2025-12-06)

**简体中文** | English

A partition-level eMMC dump of the **Sogou AI Voice Recorder E1 (SogouE1)**.
The device was rooted (adb shell runs as root, no SELinux enforcement); every image was
taken with `dd` straight from the block device and verified on-device with `md5sum`.

> This is a **personal device backup**, not an official firmware package.
> Firmware copyright belongs to Sogou and other rights holders — see [NOTICE.md](NOTICE.md).

## Start here

| Your situation | Read |
|---|---|
| System is broken, but the device still boots and adb works | ✅ **[QUICKSTART.md](QUICKSTART.md)** — three commands to flash it back |
| You want a script (auto slot, checksums, write guards) | ✅ `bash flash_adb.sh --slot a` — dry-run by default, `--yes` to write |
| Hard brick, only MaskROM available | ✅ [RESTORE.md](RESTORE.md), scenario B (you must supply an RK3308 loader) |
| Partition map / offsets | ✅ table in [RESTORE.md](RESTORE.md), cross-checked against the GPT |
| Privacy/sanitization details | ✅ [SANITIZATION.md](SANITIZATION.md) |

> The detailed step-by-step guides (`QUICKSTART.md`, `RESTORE.md`) are currently written in Chinese;
> the commands and tables below are enough to get started, and pull requests with translations are welcome.

Images live in the [Release](https://github.com/bolin0759/sogou-e1-emmc-backup/releases/tag/backup-20251206);
the git repo only carries docs and scripts (a single partition is 400 MiB, above GitHub's 100 MiB file limit).
Release assets are served from GitHub's CDN, which may be slow or blocked in some networks.

> **One rule:** only write `p4`–`p7` (boot/system). **Never write `mmcblk0_first4MB.bin`**
> unless your bootloader/GPT is really gone — it holds the partition table and the vendor
> storage, and the copy here has your SN/MAC/activation data zeroed anyway.

## Device

| Item | Value |
|---|---|
| Model | Sogou AI Voice Recorder E1 (SogouE1) |
| SoC | Rockchip RK3308 (4× Cortex-A35, aarch64) |
| Device tree | `rockchip,rk3308-evb-dmic-pdm-v13` |
| Kernel | Linux 4.4.143 (`#7 SMP PREEMPT 2020-07-14`) |
| Root filesystem | Buildroot 2018.02-rc3, squashfs (read-only) |
| System version | ZhiyinOS 1.2.6 (build 2020-11-12 19:38:42) |
| eMMC | 29.6 GiB (`/dev/mmcblk0`, 30310400 KB) |
| Backup date | 2025-12-06 |

## Release contents

| File | Size | Partition | Notes |
|---|---:|---|---|
| `mmcblk0_first4MB.bin` | 4 MiB | — | First 4 MiB of the disk: MBR/GPT, idbloader (redundant copies), vendor storage (**sanitized**) |
| `mmcblk0p1.img` | 2 MiB | uboot | u-boot image (`LOADER` header) |
| `mmcblk0p2.img` | 2 MiB | trust | ARM Trusted Firmware (`BL3X`) |
| `mmcblk0p3.img` | 1 MiB | misc | misc / A-B slot metadata (BCB + AvbABData) |
| `mmcblk0p4.img` | 20 MiB | boot_a | kernel + dtb + ramdisk, slot A (`ANDROID!`) |
| `mmcblk0p5.img` | 20 MiB | boot_b | kernel + dtb + ramdisk, slot B |
| `mmcblk0p6.img` | 400 MiB | system_a | read-only rootfs, squashfs (`hsqs`) |
| `mmcblk0p7.img` | 400 MiB | system_b | rootfs backup slot, squashfs |
| `mmcblk0p8.img` | 64 MiB | oem | ext2; factory audio self-test scripts and test audio |
| `MD5SUMS.txt` | — | — | MD5 of every image above |
| `QUICKSTART.md`, `RESTORE.md`, `SANITIZATION.md` | — | — | usage guide, unbrick guide, sanitization record |
| `flash_adb.sh` | — | — | guarded adb flashing script |
| `device_info.txt`, `PARTITION_MAP.txt`, `parameter.txt` | — | — | raw device info, partition analysis, Rockchip parameter |

Partition layout (from `parameter.txt`):

```
uboot     0x00001000 @ 0x00002000
trust     0x00001000 @ 0x00003000
misc      0x00000800 @ 0x00004000
boot_a    0x0000a000 @ 0x00004800
boot_b    0x0000a000 @ 0x0000e800
system_a  0x000c8000 @ 0x00018800
system_b  0x000c8000 @ 0x000e0800
oem       0x00020000 @ 0x001a8800
userdata  0x00200000 @ 0x001c8800
sdcard    0x036077df @ 0x003c8800
```

## Missing or removed

| Partition | Size | Status | Why |
|---|---:|---|---|
| `mmcblk0p9` (userdata) | 1 GiB | **not uploaded** | Personal data: Wi-Fi SSID/PSK, Bluetooth pairings, account phone number, session tokens, device SN, logs and local databases |
| `mmcblk0p10` (sdcard) | 27 GiB | **not backed up** | User recordings and files |
| `mmcblk0boot0` / `mmcblk0boot1` | 4 MiB ×2 | not uploaded | Verified all-`0x00` on this unit |
| `mmcblk0rpmb` | 4 MiB | not backed up | Secure storage, unreadable |
| vendor storage inside `mmcblk0_first4MB.bin` | 256 KiB | **zeroed** | Held the device SN, production ID, BT MACs and activation license |

Details without any secret values: [SANITIZATION.md](SANITIZATION.md).

## Can it unbrick a device?

The boot chain is complete — idbloader (`first4MB`), u-boot (`p1`), trust (`p2`), misc (`p3`),
boot_a/b (`p4`/`p5`) — and so are all firmware partitions (system_a/b, oem).

| Device state | Possible? | Notes |
|---|---|---|
| Boots, adb reachable | ✅ | `dd` the right partitions back; see [QUICKSTART.md](QUICKSTART.md) |
| Won't boot, MaskROM reachable | ✅ but needs an extra file | `rkdeveloptool` + an **RK3308 loader**, which is **not** in this backup |
| eMMC/SoC hardware damage | ❌ | No software backup can help |

Boundaries you should know:

- **No userdata, no sdcard**: restoring firmware does not need them, and not formatting them
  keeps accounts, Wi-Fi settings and your 27 GiB of recordings intact.
- **Vendor storage is zeroed**: flashing `mmcblk0_first4MB.bin` from this repo wipes the
  device's own SN/BT MAC/activation. Only flash it if the partition table or bootloader is
  destroyed, and expect to lose factory identity.
- **Not a one-click image**: there is no Rockchip `update.img` and no loader. In MaskROM you
  must supply `rk3308_loader_v*.bin` yourself.

## Restoring over adb

Do **not** push to `/tmp`: it is a ~245 MB tmpfs on this device, far too small for a 400 MiB
image. Use `/mnt/sdcard` (27 GiB, writable):

```bash
md5sum -c MD5SUMS.txt

adb push mmcblk0p6.img /mnt/sdcard/system_a.img
adb shell "dd if=/mnt/sdcard/system_a.img of=/dev/block/mmcblk0p6 bs=1M conv=fsync"
adb shell sync
adb reboot
```

Or use the script (dry-run unless `--yes`):

```bash
bash flash_adb.sh              # dry-run, picks the non-running slot automatically
bash flash_adb.sh --slot a --yes
```

Never overwrite the system partition you are currently booted from — the rootfs is mounted
read-only from it. Write the inactive slot first, then switch with
`/usr/bin/updateEngine --misc=other --reboot`. Full details, offsets and the MaskROM path are
in **[RESTORE.md](RESTORE.md)**.

## Verifying

```bash
md5sum -c MD5SUMS.txt
```

`mmcblk0_first4MB.bin` is the sanitized copy, so its MD5 intentionally differs from the
original device dump. `mmcblk0p1.img` … `mmcblk0p8.img` match the on-device checksums taken
at backup time. GitHub also reports a sha256 digest for every release asset.

## Disclaimer

- Provided as-is, for personal backup/recovery and research only; no warranty of any kind.
- Flashing can brick your device. You do it at your own risk.
- Firmware, fonts, models and other vendor content remain the property of Sogou and their
  respective owners; no license is granted here.
- If a rights holder objects to this repository, open an issue and the files will be removed.
