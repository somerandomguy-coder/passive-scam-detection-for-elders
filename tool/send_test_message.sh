#!/bin/bash
# Pretend a message arrived, so Pausentry checks it (debug builds only:
# notifications posted over adb come from com.android.shell, which debug
# builds accept as a messaging app). Phone must be plugged in with USB
# debugging on. Made-up messages only; invented web addresses.
#
#   tool/send_test_message.sh stop     # bank scam        -> STOP
#   tool/send_test_message.sh toll     # toll scam        -> STOP
#   tool/send_test_message.sh check    # family money ask -> CHECK
#   tool/send_test_message.sh normal   # ordinary text    -> nothing
#   tool/send_test_message.sh hidden   # "sent a photo"   -> "couldn't read" reminder
set -e
tag="pausentry-test-$(date +%s)"
case "${1:-stop}" in
  stop)   title="CommBank"; text="CommBank: your account is locked due to unusual activity. Verify now at commbank-secure-login.help" ;;
  toll)   title="Linkt";    text="Linkt: Your toll account has an unpaid balance. Pay within 24 hours to avoid a late fee: https://linkt-au-pay.help/pay" ;;
  check)  title="Sam";      text="Hi Mum, I dropped my phone and this is my new number. Can you help me pay a bill today? I'll pay you back tomorrow." ;;
  normal) title="Sam";      text="Hi Nan, are we still on for lunch on Sunday at 12? Love, Sam" ;;
  hidden) title="Sam";      text="Sam sent you a photo." ;;
  *) echo "usage: $0 stop|toll|check|normal|hidden"; exit 1 ;;
esac
adb shell "cmd notification post -S bigtext -t '$title' $tag '$text'" >/dev/null
echo "Sent '$1' message as '$title'. Watch the phone."
