# 敏感信息处理记录

上传前对全部备份镜像做了内容检查（ext2 解析、squashfs 解包、原始字节扫描），
结果与处理如下。**本文不记录任何敏感值本身。**

## 1. 未上传：`mmcblk0p9.img`（userdata，ext2，1 GiB）

该分区是设备的 `/userdata`，包含大量与个人身份绑定的内容，已整体排除：

| 类别 | 位置（设备路径） |
|---|---|
| Wi-Fi SSID 与预共享密钥（明文 `psk`） | `/userdata/cfg/wpa_supplicant.conf` |
| 蓝牙适配器 MAC、已配对设备名称与 MAC | `/userdata/cfg/lib/bluetooth/*` |
| 账号手机号、账号目录、云服务会话/令牌、设备 SN、unionId 等 | `/userdata/log/e1.log`、`/userdata/log/sogou_ota_update.log` |
| 本地数据库（设备参数、STT SDK 数据） | `/userdata/databases/*.db` |

设备 SN、手机号、Wi-Fi 密钥、蓝牙 MAC 在 p1~p8 及其余镜像中**均未出现**（已逐项扫描确认）。

## 2. 已置零：`mmcblk0_first4MB.bin` 中的 vendor storage

Rockchip vendor storage 位于整盘前 4 MiB 的 `0x380000`~`0x3C0000`（4 份 64 KiB 副本，`DVKR` 魔数），
其中保存了与设备唯一绑定的信息：

- 设备 SN
- 生产/物料 ID
- 蓝牙 MAC（2 个）
- 激活许可串（与账号日志中的 `ssn` 值一致）

处理方式：将 `0x380000`~`0x3C0000` 共 256 KiB 全部写 `0x00`。
镜像其余部分（MBR/GPT、idbloader、u-boot）**逐字节未改动**，文件长度不变（4 MiB）。

差异已校验：两份文件只有该 256 KiB 区间不同。

> 因此 `mmcblk0_first4MB.bin` 的 MD5 与设备原始 dump 不同，属预期。
> 写回该文件会清空设备的 vendor storage；需要保留 SN/激活信息时请使用自己的原始备份。

## 3. 已检查、无需处理

| 对象 | 检查结果 |
|---|---|
| `mmcblk0p1`~`p5`（uboot/trust/misc/boot） | 无个人标识；boot 分区为通用 kernel+dtb+ramdisk |
| `mmcblk0p6` / `p7`（squashfs 根文件系统） | 解包 4725 个文件检查：无用户数据、无 Wi-Fi 配置值、无账号信息、无私钥（`BEGIN * PRIVATE KEY` 零命中）；`/etc/shadow` 全部为锁定状态 |
| `mmcblk0p8`（oem，ext2） | 仅工厂音频自测脚本与测试音频（`AudioTest/`）、`.usb_config` |
| `mmcblk0boot0` / `boot1` | 全 `0x00`，无内容，故不纳入发布 |
| `mmcblk0p10`（sdcard） | 从未 dump（27 GiB 用户录音/文件） |
| `mmcblk0rpmb` | 未 dump（安全存储） |

## 4. 保留说明

根文件系统中保留了原厂固件自带的通用内容（CA 证书包、模型文件、Qt 库等）。
其中可能包含原厂服务端地址或已失效的云端配置，属于固件本体，未做改动；
这些内容不涉及本机用户身份。

## 5. 复核方法

如需自行复核，可按以下顺序检查：

```bash
# 1) p9 是否包含身份信息（本仓库不提供 p9，仅本地检查）
grep -a -iE "ssid|psk=|sn=|account=" mmcblk0p9.img

# 2) first4MB 的 vendor storage 是否已清空
python - <<'PY'
d=open("mmcblk0_first4MB.bin","rb").read()
print("vendor storage all zero:", set(d[0x380000:0x3C0000]) == {0})
print("DVKR magic still present elsewhere:", b"DVKR" in d[:0x380000])
PY
```
