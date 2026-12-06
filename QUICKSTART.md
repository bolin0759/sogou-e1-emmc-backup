# 快速开始（系统坏了、但还能开机连 adb）

> 适用：**搜狗 AI 录音笔 E1**（RK3308 / 原厂 ZhiyinOS 1.2.6）。
> 先确认型号，别刷错机器：
>
> ```bash
> adb shell "cat /proc/cmdline"   # 应包含 rockchip,rk3308
> ```
>
> 如果 adb 连不上（黑砖），看 [RESTORE.md](RESTORE.md) 的「场景 B：MaskROM」。

## 1. 下载并校验

从 [Release](https://github.com/bolin0759/sogou-e1-emmc-backup/releases/tag/backup-20251206)
下载需要的镜像（最少 `p4`/`p5`/`p6`/`p7` + `MD5SUMS.txt`），然后：

```bash
md5sum -c MD5SUMS.txt
```

## 2. 恢复（成套刷，boot 和 system 必须同源）

E1 的 `/tmp` 只有约 245 MB，**不要推到 `/tmp`**，推到 27 GB 的 `/mnt/sdcard`：

```bash
# 当前从哪个槽启动？看 cmdline 里的 slot_suffix
adb shell "cat /proc/cmdline | tr ' ' '\n' | grep slot"

# 假设当前在 B 槽，恢复 A 槽（A 槽没被挂载，可以安全写）
adb push mmcblk0p4.img /mnt/sdcard/boot_a.img
adb push mmcblk0p6.img /mnt/sdcard/system_a.img
adb shell "dd if=/mnt/sdcard/boot_a.img   of=/dev/block/mmcblk0p4 bs=1M conv=fsync"
adb shell "dd if=/mnt/sdcard/system_a.img of=/dev/block/mmcblk0p6 bs=1M conv=fsync"
adb shell sync

# 切到 A 槽并重启
adb shell "/usr/bin/updateEngine --misc=other --reboot"
```

也可以直接用脚本（默认预演，不加 `--yes` 不会写设备）：

```bash
bash flash_adb.sh --slot a          # 预演
bash flash_adb.sh --slot a --yes    # 真写
```

## 3. 三条红线

1. **不要写 `mmcblk0_first4MB.bin`** —— 里面是 GPT/引导器，写了会改分区表和 vendor storage；
   本仓库这份的 SN/MAC/激活串还是清零过的。只要引导器没坏，就不需要它。
2. **不要写你正在运行的那个 system 分区**（会 I/O 错误甚至半写）。要么写另一个槽再切过去，
   要么用 MaskROM。
3. **boot 和 system 必须来自同一份备份**，否则内核与根文件系统版本不匹配，起不来。

## 常见问题

| 问题 | 答案 |
|---|---|
| 恢复后 SN / 蓝牙 MAC 会变吗？ | **不会**。不写 `first4MB` 就不动 vendor storage |
| 录音（27 GB sdcard）会丢吗？ | 不会。恢复只写 p1~p8，不碰 p9（userdata）和 p10（sdcard） |
| 账号 / Wi-Fi 设置还在吗？ | 在。它们在 userdata（p9），本备份不包含、也不会覆盖 |
| 恢复后卡开机动画？ | 先 `adb shell /usr/bin/updateEngine --misc=wipe_userdata --reboot` 清 data 再试 |
| 只恢复 system 行不行？ | 行，但版本必须和现有 boot 匹配；不确定就 boot+system 一起刷 |
| 需要 root 吗？ | E1 原厂 adb 就是 root，不需要额外操作 |

## 恢复后想再装第三方系统

原厂 A/B 槽机制仍然有效：`/usr/bin/updateEngine --misc=other` 切槽，
`--misc=now` 标记当前槽为可启动（开机时 `S99_bootcontrol` 会自动执行）。
