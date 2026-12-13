#!/bin/bash
# Emülatör yardımcıları: source test/tel.sh <ekran klasörü>
export MSYS_NO_PATHCONV=1
A=$HOME/AppData/Local/Android/Sdk/platform-tools/adb.exe; S=$1
t() { $A shell input tap $1 $2; sleep ${3:-1}; }
c() { $A exec-out screencap -p > $S/$1.png; }
agac() { $A shell uiautomator dump /sdcard/u.xml > /dev/null; $A shell cat /sdcard/u.xml | sed 's/<node/\n<node/g'; }
# Ekranda yazısı eşleşen öğeye dokunur
bas() { local b; b=$(agac | grep -E "(text|content-desc)=\"[^\"]*$1" | grep -oE 'bounds="\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]"' | head -1 | grep -oE '[0-9]+' | tr '\n' ' '); [ -z "$b" ] && { echo "yok: $1"; return 1; }; set -- $b "${2:-2}"; t $((($1 + $3) / 2)) $((($2 + $4) / 2)) $5; }
asagi() { $A shell input swipe 540 1900 540 ${1:-600} 350; sleep 1; }
