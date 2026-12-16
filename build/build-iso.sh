#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
root=$(pwd)
: "${USERNAME:?}" "${FREEBSD_VERSION:?}" "${PKG_FLAVOR:?}" "${GRAPHICS:?}"

case "$USERNAME" in
	[a-z_]* ) ;;
	* ) echo "Invalid username" >&2; exit 1 ;;
esac
case "$USERNAME" in
	*[!a-z0-9_-]*|root|daemon|operator|nobody) echo "Invalid username" >&2; exit 1 ;;
esac
[ "${#USERNAME}" -le 16 ] || { echo "Username is too long" >&2; exit 1; }
case "$FREEBSD_VERSION" in
	*[!0-9.]*|.*|*.|*.*.*|'') echo "Invalid release version" >&2; exit 1 ;;
	*.*) ;;
	*) echo "Use a major.minor release" >&2; exit 1 ;;
esac
case "$PKG_FLAVOR" in latest|quarterly) ;; *) exit 1 ;; esac
case "$GRAPHICS" in
	intel) gpu_packages="drm-kmod"; gpu_module=i915kms ;;
	amd) gpu_packages="drm-kmod"; gpu_module=amdgpu ;;
	nvidia) gpu_packages="nvidia-driver nvidia-xconfig"; gpu_module=nvidia-modeset ;;
	*) exit 1 ;;
esac
if [ "$(uname -s)" != FreeBSD ] || [ "$(uname -m)" != amd64 ]; then
	echo "Build on FreeBSD/amd64" >&2; exit 1
fi
[ "$(freebsd-version | cut -d- -f1)" = "$FREEBSD_VERSION" ] || {
	echo "Build VM must match the requested release" >&2; exit 1;
}
command -v curl >/dev/null 2>&1 || {
	echo "curl is required to download the ISO" >&2; exit 1;
}

work=$(mktemp -d /tmp/custom-iso.XXXXXX)
trap 'rm -rf "$work"' EXIT HUP INT TERM
mkdir -p "$work/iso" "$work/repo" "$work/repos" "$work/src/release/amd64" "$work/src/release/scripts" \
	"$work/src/tools/boot" "$root/output"
image="FreeBSD-${FREEBSD_VERSION}-RELEASE-amd64-disc1.iso"
url="https://download.freebsd.org/releases/ISO-IMAGES/${FREEBSD_VERSION}"
fetch -T 60 -o "$work/CHECKSUM.SHA256" "$url/CHECKSUM.SHA256-FreeBSD-${FREEBSD_VERSION}-RELEASE-amd64"
echo "Downloading $image from download.freebsd.org (up to 4 attempts)"
curl --fail --location --retry 3 --connect-timeout 30 \
	--speed-limit 1000000 --speed-time 60 \
	--output "$work/$image" "$url/$image"
expected=$(awk -v file="$image" '$2 == "(" file ")" {print $4}' "$work/CHECKSUM.SHA256")
if [ -z "$expected" ] || [ "$(sha256 -q "$work/$image")" != "$expected" ]; then
	echo "ISO checksum mismatch" >&2; exit 1
fi
tar -xpf "$work/$image" -C "$work/iso"

cat > "$work/repos/FreeBSD.conf" <<EOF
FreeBSD: {
	url: "pkg+https://pkg.FreeBSD.org/\${ABI}/$PKG_FLAVOR",
	mirror_type: "srv",
	signature_type: "fingerprints",
	fingerprints: "/usr/share/keys/pkg",
	enabled: yes
}
EOF
env ASSUME_ALWAYS_YES=yes pkg bootstrap -f
pkg -o "REPOS_DIR=$work/repos" update -f
# shellcheck disable=SC2086
pkg -o "REPOS_DIR=$work/repos" fetch -y -d -o "$work/repo" \
	pkg wifibox xorg cwm doas xdm $gpu_packages
pkg repo "$work/repo"
mkdir -p "$work/iso/custom"
cp -R "$work/repo" "$work/iso/custom/repo"
# The repository may store packages beneath All/Hashed instead of All/.
# shellcheck disable=SC2046
set -- $(find "$work/repo" -type f -name 'pkg-[0-9]*.pkg' -print)
[ "$#" -eq 1 ] || { echo "Expected exactly one pkg bootstrap package; found $#" >&2; exit 1; }
tar -xOf "$1" /usr/local/sbin/pkg-static > "$work/iso/custom/pkg-static"
[ -s "$work/iso/custom/pkg-static" ] || { echo "Extracted pkg-static is empty" >&2; exit 1; }
chmod 755 "$work/iso/custom/pkg-static"
cp -R "$root/installer/." "$work/iso/custom/"
printf '%s\n%s\n%s\n' "$USERNAME" "$GRAPHICS" "$gpu_module" > "$work/iso/custom/build.conf"
cp "$root/installer/post-configure.sh" "$work/iso/usr/libexec/bsdinstall/local.post-configure"

# bsdinstall otherwise ignores errors returned by local hooks.
auto="$work/iso/usr/libexec/bsdinstall/auto"
# The dollar sign is part of the installer script, not a build variable.
# shellcheck disable=SC2016
grep -q 'sh /usr/libexec/bsdinstall/local.post-configure "\$BSDINSTALL_CHROOT"' "$auto"
# shellcheck disable=SC2016
sed -i '' '/sh \/usr\/libexec\/bsdinstall\/local.post-configure "\$BSDINSTALL_CHROOT"/s/$/ || exit 1/' "$auto"

src="https://raw.githubusercontent.com/freebsd/freebsd-src/releng/${FREEBSD_VERSION}"
fetch -o "$work/src/release/amd64/mkisoimages.sh" "$src/release/amd64/mkisoimages.sh"
fetch -o "$work/src/tools/boot/install-boot.sh" "$src/tools/boot/install-boot.sh"
if grep -q 'scripts/tools.subr' "$work/src/release/amd64/mkisoimages.sh"; then
	fetch -o "$work/src/release/scripts/tools.subr" "$src/release/scripts/tools.subr"
fi
rm -f "$work/iso/METALOG"
sh "$work/src/release/amd64/mkisoimages.sh" -b CUSTOM_FREEBSD \
	"$root/output/freebsd-custom-${FREEBSD_VERSION}-${GRAPHICS}.iso" "$work/iso"
(cd "$root/output" && sha256 ./*.iso > CHECKSUM.SHA256)
