#!/bin/sh
set -eu
target=${1:?missing target root}
custom=/custom
[ -f "$custom/build.conf" ] || exit 1
username=$(sed -n '1p' "$custom/build.conf")
graphics=$(sed -n '2p' "$custom/build.conf")
module=$(sed -n '3p' "$custom/build.conf")

mkdir -p "$target/tmp/custom" "$target/usr/local/etc/pkg/repos"
cp -R "$custom/repo" "$target/tmp/custom/repo"
cp "$custom/pkg-static" "$target/tmp/custom/pkg-static"
cat > "$target/tmp/custom/repo.conf" <<'EOF'
custom: { url: "file:///tmp/custom/repo", enabled: yes }
EOF
trap 'rm -rf "$target/tmp/custom"' EXIT HUP INT TERM
case "$graphics" in
	intel|amd) gpu_packages="drm-kmod" ;;
	nvidia) gpu_packages="nvidia-driver nvidia-xconfig" ;;
	*) exit 1 ;;
esac
# shellcheck disable=SC2086
chroot "$target" /tmp/custom/pkg-static -o REPOS_DIR=/tmp/custom \
	install -y pkg wifibox xorg cwm doas xdm $gpu_packages

for group in staff audio video; do
	chroot "$target" pw groupshow "$group" >/dev/null 2>&1 ||
		chroot "$target" pw groupadd "$group"
done
if chroot "$target" pw usershow "$username" >/dev/null 2>&1; then
	echo "The requested user already exists: $username" >&2
	exit 1
fi
printf 'user\n' | chroot "$target" pw useradd "$username" -m -s /bin/sh \
	-G staff,audio,video -h 0
chroot "$target" sysrc kld_list+="$module"
chroot "$target" sysrc xdm_enable=NO wifibox_enable=NO
if [ "$graphics" = nvidia ]; then
	chroot "$target" nvidia-xconfig
fi
install -m 0440 "$custom/doas.conf" "$target/usr/local/etc/doas.conf"
install -m 0755 "$custom/setup-root.sh" "$target/usr/local/sbin/wifibox-setup"
install -m 0755 "$custom/setup-user.sh" "$target/usr/home/$username/setup"
install -m 0755 "$custom/xsession" "$target/usr/home/$username/.xsession"
chroot "$target" chown "$username" "/home/$username/setup" "/home/$username/.xsession"
install -m 0644 "$custom/motd" "$target/etc/motd"
install -m 0644 "$custom/Xresources" "$target/usr/local/etc/X11/xdm/Xresources"
install -m 0755 "$custom/Xsetup_0" "$target/usr/local/etc/X11/xdm/Xsetup_0"
install -m 0644 "$custom/beastie.xpm" "$target/usr/local/etc/X11/xdm/beastie.xpm"
