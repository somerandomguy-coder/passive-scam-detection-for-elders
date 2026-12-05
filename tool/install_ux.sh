#!/bin/bash
# Put one UX experiment on the plugged-in phone (replaces the current
# Pausentry; settings and permissions carry over).
#   tool/install_ux.sh takeover|zero-ui|bubble|one-button|base
set -e
root="$(cd "$(dirname "$0")/../.." && pwd)"
case "$1" in
  base) dir="$root/passive-scam-detection-for-elders" ;;
  takeover|zero-ui|bubble|one-button) dir="$root/pausentry-ux-$1" ;;
  *) echo "usage: $0 takeover|zero-ui|bubble|one-button|base"; exit 1 ;;
esac
apk="$dir/build/app/outputs/flutter-apk/app-debug.apk"
[ -f "$apk" ] || (cd "$dir" && flutter build apk --debug)
for i in 1 2 3 4; do
  adb wait-for-device
  if timeout 200 adb install -r "$apk" 2>&1 | tail -1 | grep -q Success; then
    adb shell am start -n au.pausentry.pausentry/.MainActivity >/dev/null
    echo "Installed '$1' and opened Pausentry."; exit 0
  fi
  echo "Install try $i failed (cable?). Retrying..."; adb kill-server; sleep 2; adb start-server; sleep 4
done
echo "Could not install. Re-plug the phone and unlock it."; exit 1
