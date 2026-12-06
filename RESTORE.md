# 救砖 / 还原指南

本备份包含**完整启动链 + 全部固件分区**，但**不含 userdata 和 vendor storage 中的设备标识**。
能不能救回来，取决于设备当前处于哪一层：

| 状态 | 能否用本备份恢复 | 需要什么 |
|---|---|---|
| 系统能启动，adb 可连（含卡在开机动画但 adb 在线） | ✅ 可以，最简单 | 只要 adb |
| 系统起不来，uboot 还在（能进 MaskROM，USB 可识别） | ✅ 可以 | `rkdeveloptool` + RK3308 loader（**本备份不含**，见下） |
| eMMC 硬件损坏 / 主控、OTP 损坏 | ❌ 不行 | 需换硬件 |

> 分区号与 GPT 布局来自本机实际 dump（`first4MB` 中的 GPT 已解析核对），见下表。

## 分区与写入位置（已核对）

| 镜像 | 分区 | 起始字节 | 起始扇区 (512B) | `dd` seek (1M) | 大小 |
|---|---|---:|---:|---:|---:|
| `mmcblk0_first4MB.bin` | 盘头（GPT + idbloader + vendor storage） | 0 | 0 | 0 | 4 MiB |
| `mmcblk0p1.img` | uboot | 4 MiB | 0x2000 (8192) | 4 | 2 MiB |
| `mmcblk0p2.img` | trust | 6 MiB | 0x3000 (12288) | 6 | 2 MiB |
| `mmcblk0p3.img` | misc | 8 MiB | 0x4000 (16384) | 8 | 1 MiB |
| `mmcblk0p4.img` | boot_a | 9 MiB | 0x4800 (18432) | 9 | 20 MiB |
| `mmcblk0p5.img` | boot_b | 29 MiB | 0xe800 (59392) | 29 | 20 MiB |
| `mmcblk0p6.img` | system_a | 49 MiB | 0x18800 (100352) | 49 | 400 MiB |
| `mmcblk0p7.img` | system_b | 449 MiB | 0xe0800 (919552) | 449 | 400 MiB |
| `mmcblk0p8.img` | oem | 849 MiB | 0x1a8800 (1738752) | 849 | 64 MiB |

（userdata 1 GiB @ 913 MiB、sdcard 27 GiB @ 1937 MiB —— 本备份**不包含**，写入上述分区不会影响它们。）

## 场景 A：设备还能 adb（最常用）

E1 的 `/tmp` 是 tmpfs（约 245 MB），**放不下 400 MiB 的 system 镜像**，必须推到
`/mnt/sdcard`（27 GiB，可读写）或 `/userdata`：

```bash
# 0) 校验本地文件
md5sum -c MD5SUMS.txt

# 1) 推送到设备 sdcard（只推需要恢复的分区）
adb push mmcblk0p6.img /mnt/sdcard/system_a.img

# 2) 写回（byname 路径存在则优先用 /dev/block/by-name/system_a）
adb shell "dd if=/mnt/sdcard/system_a.img of=/dev/block/mmcblk0p6 bs=1M conv=fsync"
adb shell sync

# 3) 重启
adb reboot
```

按症状选择要写哪些分区：

| 症状 | 建议写回 |
|---|---|
| 只换了 system（如刷了第三方 rootfs），boot/uboot 未动 | `p6`（system_a）；若系统当前在 B 槽则写 `p7` |
| 开机卡 logo / 反复重启，boot 分区被改 | `p4` + `p5`（boot_a/b），必要时 `p3`（misc） |
| OTA 中断、A/B 槽状态错乱 | `p3`（misc）先复位槽状态，再按需写 `p6`/`p7` |
| OEM 分区被清空（缺少工厂测试脚本） | `p8` |
| 想整体回原厂、保留原有 SN/MAC | 写 `p3`~`p8` 即可，**不要**写 `first4MB` |
| 启动器（uboot/trust）损坏 | `p1`+`p2`，或直接用场景 B |

A/B 槽说明：设备每次启动会执行 `S99_bootcontrol` → `updateEngine --misc=now`，
把当前槽标记为可启动。当前槽信息在 `misc`（p3）里。

> ⚠️ **不要覆盖正在运行的那个 system 分区**：根文件系统就在 p6 或 p7 上，
> 边运行边 `dd` 会 I/O 错误甚至半写。正确顺序是「先写非当前槽 → 切槽 → 再写另一个」：
>
> ```bash
> # 例：当前从 A 槽启动，要恢复 A 槽原厂系统
> adb push mmcblk0p7.img /mnt/sdcard/system_b.img
> adb shell "dd if=/mnt/sdcard/system_b.img of=/dev/block/mmcblk0p7 bs=1M conv=fsync"
> adb shell "/usr/bin/updateEngine --misc=other --reboot"   # 切到 B 槽
> # 重启后确认已在 B 槽，再写 p6(system_a)，最后切回 A
> ```
>
> 或者直接用 MaskROM（场景 B）写，不受挂载状态影响。

若只是 B 槽被写坏、A 槽完好，可以只切回 A 槽而不刷机：

```bash
adb shell "/usr/bin/updateEngine --misc=other --reboot"
```

## 场景 B：系统起不来（MaskROM）

RK3308 的 BootROM 永远可用：短接 eMMC 的 CLK 与 GND 后上电，或在断电状态下按住相应按键，
USB 会枚举为 Rockchip MaskROM 设备。

```bash
# 1) 确认识别
rkdeveloptool ld          # 应显示 Maskrom Device

# 2) 先载入 loader，把 DRAM / USB 跑起来
rkdeveloptool db rk3308_loader_xxx.bin
```

> ⚠️ **loader 不在本备份中**。`rkdeveloptool db` 需要的是带 USB plug 的
> `rk3308_loader_v*.bin`（Rockchip 官方工具/其他 RK3308 固件包里带），
> 与 `first4MB` 里的 idbloader（DDR + miniloader）不是同一个东西。
> 没有 loader 时，只能先用同批次 E1 的 loader，或用 `upgrade_tool` 的固件包。

载入 loader 之后按偏移写回（扇区单位）：

```bash
rkdeveloptool wl 8192    mmcblk0p1.img    # uboot   @ 4 MiB
rkdeveloptool wl 12288   mmcblk0p2.img    # trust   @ 6 MiB
rkdeveloptool wl 16384   mmcblk0p3.img    # misc    @ 8 MiB
rkdeveloptool wl 18432   mmcblk0p4.img    # boot_a  @ 9 MiB
rkdeveloptool wl 59392   mmcblk0p5.img    # boot_b  @ 29 MiB
rkdeveloptool wl 100352  mmcblk0p6.img    # system_a@ 49 MiB
rkdeveloptool wl 919552  mmcblk0p7.img    # system_b@ 449 MiB
rkdeveloptool wl 1738752 mmcblk0p8.img    # oem     @ 849 MiB
rkdeveloptool rd                          # 复位重启
```

只有 **GPT/引导器也损坏**（例如 `ld` 后连 loader 都跑不起来、或分区表被改）时，才需要写盘头：

```bash
rkdeveloptool wl 0 mmcblk0_first4MB.bin
```

注意：仓库里的 `mmcblk0_first4MB.bin` 已把 vendor storage（SN、蓝牙 MAC、激活串）**置零**。
写它 = 设备丢失原厂标识；想保留标识必须用本地原始 dump。

## 不能恢复的部分

| 内容 | 影响 |
|---|---|
| `userdata`（p9，1 GiB） | 不写它，原数据（账号、Wi-Fi、录音索引）保留；若该分区已损坏，可 `updateEngine --misc=wipe_userdata` 格式化后重新配网 |
| `sdcard`（p10，27 GiB 录音） | 本备份未包含；只要不重建 GPT/不格式化，录音仍在 |
| vendor storage（SN/MAC/激活） | 本备份中已清零，恢复后设备无原厂 SN/MAC |
| `rpmb` / `boot0`/`boot1` | 本机 boot 分区为空、rpmb 不可读，原厂启动不依赖它们 |

## 校验

```bash
md5sum -c MD5SUMS.txt
# 每个分区写回后也可回读校验：
adb shell "dd if=/dev/block/mmcblk0p6 bs=1M count=400 2>/dev/null" | md5sum
```

## 风险提示

- `p1`/`p2`/`first4MB` 写错会直接变砖，且 MaskROM 也无法救（只能靠 loader 重写）。
  不确定时只写 `p4`~`p8`，这几项出问题都能回到本指南重来。
- 写 `p6`（system_a）时要确认当前从哪个槽启动，避免写完仍未切槽。
- 所有 `dd` 都要带 `conv=fsync` 并 `sync`，避免掉电导致半写。
