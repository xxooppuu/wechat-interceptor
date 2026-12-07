#!/bin/sh
# run on device: sh layout/usr/local/bin/wechatspy.sh {on|off|drop|keep|log|tail|clear}
DIR=/var/mobile/Library/WeChatSpy
mkdir -p "$DIR"
case "$1" in
  on)    touch "$DIR/enabled" ;;
  off)   rm -f "$DIR/enabled" ;;
  drop)  touch "$DIR/drop" ;;
  keep)  rm -f "$DIR/drop" ;;
  log)   cat "$DIR/capture.jsonl" ;;
  tail)  tail -n 40 "$DIR/capture.jsonl" ;;
  clear) : > "$DIR/capture.jsonl" ;;
  *)     echo "usage: $0 {on|off|drop|keep|log|tail|clear}" ;;
esac
