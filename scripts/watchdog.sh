#!/bin/bash
# 大肥鱼 NapCat 看门狗：卡死自动重启 + 掉线弹通知 + 自动打开扫码页
export PATH=/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin
DOCKER="/opt/homebrew/bin/docker"
DIR="$HOME/dafeiyu-napcat"
LOG="$DIR/watchdog.log"
MARK="$DIR/.last_restart"
NOTIFY_MARK="$DIR/.last_notify"
QR="$DIR/cache/qrcode.png"
NAME=napcat-local
WEBUI="http://127.0.0.1:6099/webui?token=<WEBUI_TOKEN>"
NOTIFY_EVERY=1800   # 30 分钟最多提醒一次

log() { echo "$(date '+%m-%d %H:%M:%S') $*" >> "$LOG"; }

# 日志只留最近 500 行
if [ -f "$LOG" ] && [ "$(wc -l < "$LOG" 2>/dev/null || echo 0)" -gt 500 ]; then
  tail -300 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
fi

# 容器没运行 → 启动
if ! $DOCKER ps --format '{{.Names}}' | grep -q "^${NAME}$"; then
  log "容器不在运行，尝试启动"
  $DOCKER start "$NAME" >/dev/null 2>&1
  exit 0
fi

STARTED=$($DOCKER inspect -f '{{.State.StartedAt}}' "$NAME" 2>/dev/null)
START_TS=$(date -j -f "%Y-%m-%dT%H:%M:%S" "$(echo "$STARTED" | cut -c1-19)" +%s 2>/dev/null || echo 0)
NOW=$(date +%s)
UP=$((NOW - START_TS))

# 已登录 → 清空提醒状态，退出
if $DOCKER logs --since "${UP}s" "$NAME" 2>&1 | grep -q "适配器初始化完成"; then
  rm -f "$NOTIFY_MARK"
  exit 0
fi

# ===== 未登录：判断是否需要重启 =====
QR_AGE=99999
if [ -f "$QR" ]; then
  QR_MT=$(stat -f %m "$QR" 2>/dev/null || echo 0)
  QR_AGE=$((NOW - QR_MT))
fi

LAST=0
[ -f "$MARK" ] && LAST=$(cat "$MARK" 2>/dev/null || echo 0)
SINCE=$((NOW - LAST))

if [ "$UP" -gt 120 ] && [ "$QR_AGE" -gt 900 ] && [ "$SINCE" -gt 600 ]; then
  log "判定卡死（运行 ${UP}s，二维码 ${QR_AGE}s）→ 重启"
  $DOCKER restart "$NAME" >/dev/null 2>&1
  echo "$NOW" > "$MARK"
  exit 0
fi

# ===== 未登录但有二维码：弹通知 + 打开页面 =====
if [ -f "$QR" ] && [ "$QR_AGE" -lt 300 ]; then
  LAST_N=0
  [ -f "$NOTIFY_MARK" ] && LAST_N=$(cat "$NOTIFY_MARK" 2>/dev/null || echo 0)
  if [ $((NOW - LAST_N)) -gt "$NOTIFY_EVERY" ]; then
    log "掉线提醒：已离线 $((UP / 60)) 分钟，打开扫码页"
    echo "$NOW" > "$NOTIFY_MARK"
    osascript -e 'display notification "点开浏览器里的二维码，用手机 QQ 扫一下" with title "大肥鱼掉线了" sound name "Glass"' 2>/dev/null
    open "$WEBUI" 2>/dev/null
  fi
fi
