#!/usr/bin/env bash
# flash_adb.sh —— 用本文档仓库的分区镜像，通过 adb 把原厂固件写回搜狗 E1
#
# 安全设计：
#   * 默认只预演（dry-run），必须显式 --yes 才会写设备
#   * 默认只写「非当前运行」的槽，拒绝覆盖正在使用的 system 分区
#   * 绝不写 mmcblk0_first4MB.bin / p1 / p2（引导器与 vendor storage）
#   * 写入前校验本地镜像 MD5（MD5SUMS.txt），检查设备剩余空间
#
# 用法：
#   bash flash_adb.sh                      # 预演：自动选非当前槽
#   bash flash_adb.sh --slot a --yes       # 写 A 槽（boot_a + system_a）
#   bash flash_adb.sh --images ./fw --yes  # 指定镜像目录
#
# 依赖：adb、md5sum（macOS 用 md5）
set -u

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
IMAGES="$SCRIPT_DIR"
TARGET_SLOT="auto"
DO=0
FORCE=0
VERIFY=1

usage() {
  sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
}

while [ $# -gt 0 ]; do
  case "$1" in
    --slot)    TARGET_SLOT="${2:-}"; shift 2 ;;
    --images)  IMAGES="${2:-}"; shift 2 ;;
    --yes)     DO=1; shift ;;
    --force)   FORCE=1; shift ;;
    --no-verify) VERIFY=0; shift ;;
    -h|--help) usage ;;
    *) echo "[!] 未知参数: $1（-h 看帮助）"; exit 2 ;;
  esac
done

case "$TARGET_SLOT" in
  a|A) TARGET_SLOT=a ;;
  b|B) TARGET_SLOT=b ;;
  auto|"") TARGET_SLOT=auto ;;
  *) echo "[!] --slot 只能是 a / b / auto"; exit 2 ;;
esac

ADB=${ADB:-adb}

say()  { printf '%s\n' "$*"; }
fail() { printf '[!] %s\n' "$*" >&2; exit 1; }

# ---------- 1. adb 与设备 ----------
command -v "$ADB" >/dev/null 2>&1 || fail "找不到 adb，请先安装 platform-tools 并加入 PATH"
SERIAL=$("$ADB" devices 2>/dev/null | awk 'NR>1 && $2=="device"{print $1; exit}')
[ -n "${SERIAL:-}" ] || fail "没有看到已授权的设备（adb devices 为空 / unauthorized）。黑砖请走 MaskROM，见 RESTORE.md"
say "[*] 设备: $SERIAL"

UID_ON_DEV=$("$ADB" -s "$SERIAL" shell id -u 2>/dev/null | tr -d '\r')
[ "$UID_ON_DEV" = "0" ] || fail "设备 adb 不是 root（id -u=$UID_ON_DEV）。E1 原厂系统应为 root，异常请排查"
say "[*] adb 身份: root"

CMDLINE=$("$ADB" -s "$SERIAL" shell cat /proc/cmdline 2>/dev/null | tr -d '\r')
case "$CMDLINE" in
  *rk3308*) : ;;
  *) say "[!] 警告：/proc/cmdline 里没看到 rk3308，确认这不是别的机器？"; ;;
esac

RUNNING=""
for s in a b; do
  case " $CMDLINE " in
    *"slot_suffix=_${s} "*) RUNNING=$s ;;
    *"slot_suffix=${s} "*)  RUNNING=$s ;;
  esac
done
[ -n "$RUNNING" ] && say "[*] 当前启动槽: $RUNNING" || say "[*] 当前启动槽: 未知（cmdline 无 slot_suffix）"

if [ "$TARGET_SLOT" = "auto" ]; then
  [ -n "$RUNNING" ] || fail "无法自动判断当前槽。请用 --slot a 或 --slot b 明确指定要写哪个槽"
  if [ "$RUNNING" = "a" ]; then TARGET_SLOT=b; else TARGET_SLOT=a; fi
  say "[*] 自动选择：写入非当前槽 $TARGET_SLOT"
fi

if [ "$TARGET_SLOT" = "$RUNNING" ] && [ "$FORCE" -ne 1 ]; then
  fail "目标槽 $TARGET_SLOT 正是当前运行的槽。边运行边写自己的根文件系统会 I/O 错误。
      请改为写另一个槽（去掉 --slot 让脚本自动选），确实要覆盖请加 --force（不推荐）"
fi

# ---------- 2. 镜像与校验 ----------
[ -d "$IMAGES" ] || fail "镜像目录不存在: $IMAGES"

BOOT="mmcblk0p4.img"; DEV_BOOT="mmcblk0p4"
SYS="mmcblk0p6.img";  DEV_SYS="mmcblk0p6"
[ "$TARGET_SLOT" = "b" ] && { BOOT="mmcblk0p5.img"; DEV_BOOT="mmcblk0p5"; SYS="mmcblk0p7.img"; DEV_SYS="mmcblk0p7"; }

for f in "$BOOT" "$SYS"; do
  [ -f "$IMAGES/$f" ] || fail "缺少镜像: $IMAGES/$f（可从 Release 下载）"
done

host_md5() {
  if command -v md5sum >/dev/null 2>&1; then md5sum "$1" | awk '{print $1}'
  elif command -v md5 >/dev/null 2>&1; then md5 -q "$1"
  else echo ""; fi
}

if [ "$VERIFY" -eq 1 ]; then
  SUMS="$IMAGES/MD5SUMS.txt"
  if [ -f "$SUMS" ]; then
    for f in "$BOOT" "$SYS"; do
      want=$(awk -v n="$f" '$2==n {print $1}' "$SUMS" | head -1)
      [ -n "$want" ] || fail "MD5SUMS.txt 里没有 $f 的校验值"
      got=$(host_md5 "$IMAGES/$f")
      [ -n "$got" ] || fail "本机没有 md5sum / md5，无法校验；可加 --no-verify 跳过（不建议）"
      [ "$got" = "$want" ] || fail "MD5 不匹配: $f（期望 $want，实际 $got），请重新下载"
      say "[*] MD5 OK: $f"
    done
  else
    say "[!] 没找到 $SUMS，跳过校验（建议下载 MD5SUMS.txt）"
  fi
fi

# ---------- 3. 设备空间 ----------
REMOTE_DIR=/mnt/sdcard/restore
"$ADB" -s "$SERIAL" shell "mkdir -p $REMOTE_DIR" >/dev/null 2>&1 || fail "无法在设备上创建 $REMOTE_DIR"
FREE_KB=$("$ADB" -s "$SERIAL" shell "df -k /mnt/sdcard | tail -1 | awk '{print \$4}'" 2>/dev/null | tr -d '\r')
NEED_KB=$(( (20+400+8) * 1024 ))
if [ -n "${FREE_KB:-}" ] && [ "$FREE_KB" -lt "$NEED_KB" ] 2>/dev/null; then
  fail "/mnt/sdcard 剩余 ${FREE_KB}KB，不足 ${NEED_KB}KB。请先清理录音或用 --slot 换个思路"
fi
say "[*] /mnt/sdcard 剩余: ${FREE_KB:-未知} KB（需要约 ${NEED_KB} KB）"

# ---------- 4. 执行 ----------
say ""
say "---- 将执行 ----"
say "  adb push $BOOT -> $REMOTE_DIR/$BOOT"
say "  adb push $SYS  -> $REMOTE_DIR/$SYS"
say "  dd if=$REMOTE_DIR/$BOOT of=/dev/block/$DEV_BOOT bs=1M conv=fsync"
say "  dd if=$REMOTE_DIR/$SYS  of=/dev/block/$DEV_SYS  bs=1M conv=fsync"
say "  写入槽: $TARGET_SLOT（当前槽: ${RUNNING:-未知}）"
say "  不会写: first4MB / p1 / p2 / p3 / p8 / p9 / p10"
say "----------------"

if [ "$DO" -ne 1 ]; then
  say ""
  say "[*] 这是预演。确认无误后加 --yes 真正写入，例如："
  say "    bash $0 --images \"$IMAGES\" --slot $TARGET_SLOT --yes"
  exit 0
fi

set -e
say ""
say "[*] 推送镜像…"
"$ADB" -s "$SERIAL" push "$IMAGES/$BOOT" "$REMOTE_DIR/$BOOT"
"$ADB" -s "$SERIAL" push "$IMAGES/$SYS"  "$REMOTE_DIR/$SYS"

say "[*] 写入 boot_$TARGET_SLOT ($DEV_BOOT)…"
"$ADB" -s "$SERIAL" shell "dd if=$REMOTE_DIR/$BOOT of=/dev/block/$DEV_BOOT bs=1M conv=fsync 2>&1 | tail -2"

say "[*] 写入 system_$TARGET_SLOT ($DEV_SYS)，约 400 MiB，请勿断电…"
"$ADB" -s "$SERIAL" shell "dd if=$REMOTE_DIR/$SYS of=/dev/block/$DEV_SYS bs=1M conv=fsync 2>&1 | tail -2"

say "[*] sync…"
"$ADB" -s "$SERIAL" shell "sync; sync"
"$ADB" -s "$SERIAL" shell "rm -f $REMOTE_DIR/$BOOT $REMOTE_DIR/$SYS; rmdir $REMOTE_DIR 2>/dev/null" || true

say ""
say "[+] 写入完成。下一步切到 $TARGET_SLOT 槽并重启："
say "    adb -s $SERIAL shell \"/usr/bin/updateEngine --misc=other --reboot\""
say ""
say "    如果切槽后起不来，可以再切回原槽："
say "    adb -s $SERIAL shell \"/usr/bin/updateEngine --misc=other --reboot\""
