#!/bin/sh
set -eu
bsddialog --title "First-time setup" --msgbox \
	"First change your login password. Then configure Wi-Fi and enable graphical login." 0 0
passwd
exec doas /usr/local/sbin/wifibox-setup
