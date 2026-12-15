#!/bin/sh
set -eu
export PATH=/sbin:/bin:/usr/sbin:/usr/bin:/usr/local/sbin:/usr/local/bin
export LC_ALL=C
umask 077
work=$(mktemp -d /tmp/wifibox-setup.XXXXXX)
trap 'rm -rf "$work"' EXIT HUP INT TERM

pciconf -lv > "$work/pci"
set --
while IFS= read -r line; do
	case "$line" in
		*@pci0:*:*)
			device=$(printf '%s\n' "$line" | sed -n 's/^[^@]*@\(pci0:[0-9][0-9]*:[0-9][0-9]*:[0-9][0-9]*\):.*/\1/p')
			[ -n "$device" ] || continue
			set -- "$@" "$device" "$line"
			;;
	esac
done < "$work/pci"
[ "$#" -gt 0 ] || {
	bsddialog --msgbox "No PCI devices found. Check pciconf -lv." 0 0
	exit 1
}
device=$(bsddialog --title "PCI device" --menu \
	"Select the wireless PCI device (not the graphics adapter)." 0 0 15 "$@" 2>&1 >/dev/tty) || exit 1
ssid=$(bsddialog --title "Wi-Fi" --inputbox "Network SSID:" 0 0 2>&1 >/dev/tty) || exit 1
if [ "${#ssid}" -lt 1 ] || [ "${#ssid}" -gt 32 ]; then
	bsddialog --msgbox "SSID must be 1 to 32 bytes." 0 0; exit 1
fi
psk=$(bsddialog --title "Wi-Fi" --insecure --passwordbox \
	"WPA/WPA2 passphrase (8 to 63 characters):" 0 0 2>&1 >/dev/tty) || exit 1
if [ "${#psk}" -lt 8 ] || [ "${#psk}" -gt 63 ]; then
	bsddialog --msgbox "Passphrase must be 8 to 63 characters." 0 0; exit 1
fi
key=$(printf '%s\n' "$psk" | wpa_passphrase "$ssid" | sed -n 's/^[[:space:]]*psk=\([0-9a-f]*\)$/\1/p')
unset psk
[ "${#key}" -eq 64 ] || { echo "Could not derive WPA key" >&2; exit 1; }
ssid_hex=$(printf '%s' "$ssid" | od -An -tx1 | tr -d ' \n')
unset ssid
mkdir -p /usr/local/etc/wifibox/wpa_supplicant
printf 'network={\n\tssid=%s\n\tpsk=%s\n}\n' "$ssid_hex" "$key" \
	> /usr/local/etc/wifibox/wpa_supplicant/wpa_supplicant.conf
unset key
chmod 600 /usr/local/etc/wifibox/wpa_supplicant/wpa_supplicant.conf

passthru=$(printf '%s' "${device#pci0:}" | tr ':' '/')
config=/usr/local/etc/wifibox/bhyve.conf
[ -f "$config" ] || cp "$config.sample" "$config"
sed -i '' "s|^passthru=.*|passthru=$passthru|" "$config"
driver=$(awk -v dev="$device" 'index($1, "@" dev ":") {sub(/@.*/, "", $1); sub(/[0-9]+$/, "", $1); print $1; exit}' "$work/pci")
case "$driver" in
	none|'') ;;
	*[!a-zA-Z0-9_]*) echo "Unexpected driver name" >&2; exit 1 ;;
	*) sysrc devmatch_blocklist+="if_$driver" ;;
esac
sysrc devmatch_enable=YES wifibox_enable=YES ifconfig_wifibox0=SYNCDHCP \
	background_dhclient_wifibox0=YES defaultroute_delay=0 xdm_enable=YES
if ! grep -q '^hw.vmm.amdvi.enable=' /boot/loader.conf; then
	printf '%s\n' 'hw.vmm.amdvi.enable="1"' >> /boot/loader.conf
fi
bsddialog --title "Setup complete" --msgbox \
	"Wi-Fi and xdm are enabled. Reboot now to release the native Wi-Fi driver and start both services." 0 0
