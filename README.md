# Sogou E1 eMMC 分区备份（2025-12-06）

简体中文 | [English](README.en.md)

搜狗 AI 录音笔 **E1（SogouE1）** 的 eMMC 分区级备份存档。
设备已 root（adb shell 直接 root，无 SELinux 限制），通过 `dd` 从块设备原样导出。

> 这是**个人设备的备份存档**，不是官方固件包。固件版权归原厂所有，见 [NOTICE.md](NOTICE.md)。

## 开始使用

| 你的情况 | 看这里 |
|---|---|
| 系统坏了，但还能开机、adb 能连 | ✅ **[QUICKSTART.md](QUICKSTART.md)** —— 三段命令直接刷回 |
| 想用脚本（自动选槽、校验、防误刷） | ✅ `bash flash_adb.sh --slot a`（默认预演，加 `--yes` 才写） |
| 黑砖，只能进 MaskROM | ✅ **[RESTORE.md](RESTORE.md)** 场景 B（需自备 RK3308 loader） |
| 想先确认镜像/分区/偏移 | ✅ [RESTORE.md](RESTORE.md) 的分区表（已用 GPT 核对） |
| 关心隐私处理 | ✅ [SANITIZATION.md](SANITIZATION.md) |

> 镜像在 [Release](https://github.com/bolin0759/sogou-e1-emmc-backup/releases/tag/backup-20251206) 里，
> 仓库本身只存文档和脚本（单个分区 400 MiB，超过 GitHub 的 100 MiB 文件上限）。
> Release 附件走 GitHub 的 CDN（`release-assets.githubusercontent.com`），国内下载可能较慢，必要时自备代理/加速。
>
> **一句话原则**：只写 `p4`~`p7`（boot/system），**不要写 `mmcblk0_first4MB.bin`**，
> 这样不会碰分区表，也不会丢你自己机器的 SN / MAC / 激活信息。

## 设备信息

| 项目 | 值 |
|---|---|
| 型号 | 搜狗 AI 录音笔 E1（SogouE1） |
| SoC | Rockchip RK3308（4× Cortex-A35，aarch64） |
| 设备树 | `rockchip,rk3308-evb-dmic-pdm-v13` |
| 内核 | Linux 4.4.143（`#7 SMP PREEMPT 2020-07-14`） |
| 根文件系统 | Buildroot 2018.02-rc3，squashfs 只读 |
| 系统版本 | ZhiyinOS 1.2.6（build 2020-11-12 19:38:42） |
| eMMC | 29.6 GiB（`/dev/mmcblk0`，30310400 KB） |
| 备份日期 | 2025-12-06 |

## 内容清单（Release 附件）

| 文件 | 大小 | 分区 | 说明 |
|---|---:|---|---|
| `mmcblk0_first4MB.bin` | 4 MiB | — | 整盘前 4 MiB：MBR/GPT、idbloader（多份冗余）、vendor storage（**已脱敏**） |
| `mmcblk0p1.img` | 2 MiB | uboot | u-boot 镜像 |
| `mmcblk0p2.img` | 2 MiB | trust | trust 镜像（ATF/BL31） |
| `mmcblk0p3.img` | 1 MiB | misc | misc / BCB |
| `mmcblk0p4.img` | 20 MiB | boot_a | kernel + dtb + ramdisk（A 槽） |
| `mmcblk0p5.img` | 20 MiB | boot_b | kernel + dtb + ramdisk（B 槽） |
| `mmcblk0p6.img` | 400 MiB | system_a | 只读根文件系统（squashfs） |
| `mmcblk0p7.img` | 400 MiB | system_b | 根文件系统备份槽（squashfs） |
| `mmcblk0p8.img` | 64 MiB | oem | ext2，工厂音频自测脚本与测试音频 |
| `MD5SUMS.txt` | — | — | 上表全部文件的 MD5 |
| `QUICKSTART.md` / `README.en.md` | — | — | 最常用场景的三段命令 / 英文说明 |
| `flash_adb.sh` | — | — | adb 刷写脚本（预演/校验/防覆盖当前槽） |
| `RESTORE.md` / `SANITIZATION.md` | — | — | 完整救砖步骤 / 敏感数据处理记录 |
| `device_info.txt` | — | — | 设备端 `/proc/partitions` 原始输出 |
| `PARTITION_MAP.txt` | — | — | 分区/挂载点分析 |
| `parameter.txt` | — | — | Rockchip 分区参数（GPT 布局） |

分区布局（`parameter.txt`）：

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

## 未包含 / 已移除的内容

| 分区 | 大小 | 处理 | 原因 |
|---|---:|---|---|
| `mmcblk0p9`（userdata） | 1 GiB | **未上传** | 含个人数据：Wi-Fi SSID/密码、蓝牙配对记录、账号手机号、登录会话/令牌、设备 SN、日志与本地数据库 |
| `mmcblk0p10`（sdcard） | 27 GiB | **未备份** | 用户录音与文件 |
| `mmcblk0boot0` / `mmcblk0boot1` | 4 MiB ×2 | 未上传 | 实测全为 `0x00`（本机未使用 eMMC boot 分区） |
| `mmcblk0rpmb` | 4 MiB | 未备份 | 安全存储，不可读 |
| `mmcblk0_first4MB.bin` 中 vendor storage | 256 KiB | **已置零** | 含设备 SN、生产 ID、蓝牙 MAC、激活许可串 |

脱敏细节见 [SANITIZATION.md](SANITIZATION.md)。

## 校验

```bash
md5sum -c MD5SUMS.txt
```

`mmcblk0_first4MB.bin` 是脱敏后的文件，MD5 与设备原始 dump **不同**；
`mmcblk0p1.img` ~ `mmcblk0p8.img` 的 MD5 与设备端 `md5sum` 结果一致（备份时已逐项校验通过）。

## 能不能救砖 / 恢复原厂？

本备份包含**完整启动链**（idbloader、uboot、trust、misc、boot_a/b）和**全部固件分区**
（system_a/b、oem），因此可以把固件恢复到原厂状态。分三种情况：

| 设备状态 | 能否恢复 | 说明 |
|---|---|---|
| 系统能启动、adb 可连 | ✅ | `dd` 写回对应分区即可，见 [RESTORE.md](RESTORE.md) |
| 系统起不来，但能进 MaskROM | ✅（需额外 loader） | 用 `rkdeveloptool` 按偏移写回；**RK3308 loader 不在本备份内** |
| eMMC/主控硬件损坏 | ❌ | 备份救不了 |

需要注意的边界：

- **userdata（1 GiB）与 sdcard（27 GiB）不在备份内**：前者是个人数据，后者是录音。
  恢复固件不需要它们；不格式化就不会丢。
- **vendor storage（SN/蓝牙 MAC/激活串）已在 `mmcblk0_first4MB.bin` 中清零**：
  恢复后设备没有原厂标识。要保留标识，请用本地原始 dump（本仓库版不含）。
- 本备份**不是**一键刷机包：没有 Rockchip loader / OTA 镜像。
  MaskROM 模式下必须自备 `rk3308_loader_v*.bin`。

## 还原步骤

推送到 `/tmp` 不可行（E1 的 `/tmp` 是约 245 MB 的 tmpfs，放不下 400 MiB 镜像），
请推到 `/mnt/sdcard`：

```bash
adb push mmcblk0p6.img /mnt/sdcard/system_a.img
adb shell "dd if=/mnt/sdcard/system_a.img of=/dev/block/mmcblk0p6 bs=1M conv=fsync"
adb shell sync && adb reboot
```

完整的分区偏移表、按症状选择分区、MaskROM 恢复、A/B 槽处理，见
**[RESTORE.md](RESTORE.md)**。

> - 写入 `p1`~`p3`（uboot/trust/misc）风险最高，写错会变砖，务必确认分区号完全一致。
> - `mmcblk0_first4MB.bin` 写入会清空 vendor storage（SN/MAC/激活信息）。
> - 写入前确认 `mmcblk0p6/p7` 的 A/B 槽关系（当前槽记录在 `misc` 分区）。
> - `p6`/`p7` 为 squashfs（只读），整块写回即可，无需挂载。

## 免责声明

- 仅为个人设备的备份/研究存档，按现状提供，不保证可用于其他设备或批次。
- 刷写有变砖风险，操作者自行承担全部后果。
- 原厂固件与其中包含的软件、字库、模型等版权归搜狗（北京搜狗科技发展有限公司）及相关权利人所有，本项目不作任何再授权。
- 如权利人认为内容不当，请提 issue，会立即删除相关文件。
