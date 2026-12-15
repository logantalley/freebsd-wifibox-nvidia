# FreeBSD desktop installer

Build a custom **amd64** FreeBSD installer ISO with wifibox, Xorg, cwm,
doas, xdm, and a selected graphics driver. The normal interactive
bsdinstall partitioning and system configuration screens are retained;
the additional packages are installed from the ISO without networking.

## Build

Run **Actions → Build installer → Run workflow** and choose:

* `username`: a new lowercase login name (up to 16 characters, starting
  with a letter or underscore; subsequent characters may also include
  digits and hyphens).
* `version`: a FreeBSD **RELEASE** version such as `15.1`. The matching
  release ISO, FreeBSD VM image and package repository must be available.
* `flavor`: the FreeBSD package repository branch, `quarterly` or `latest`.
  This is not a FreeBSD STABLE or CURRENT snapshot selector.
* `graphics`: `intel`, `amd`, or `nvidia`. Intel and AMD use `drm-kmod`;
  NVIDIA uses `nvidia-driver` and `nvidia-xconfig`.

Download the workflow artifact containing the ISO and SHA-256 checksum.
The build downloads the ISO from the USA 5 mirror, retrying up to three
times if the transfer stays below 1 MB/s for 60 seconds, and checks it
against the checksum published by FreeBSD over HTTPS. Packages come from
the selected official repository at build time, so builds are not pinned
to a specific package revision. A local build requires a root
FreeBSD/amd64 host of the selected release, the `curl` package, and the
same four environment variables; run `sh build/build-iso.sh`.

## Install and configure

Boot the ISO and use the standard installer. Do not create the configured
username in the installer's optional user-creation screen; the custom
post-install step creates it. Choose a root password and other system
settings as usual. If the custom step fails, the installer aborts rather
than reporting a successful installation.

The new account belongs to `staff`, `audio`, and `video`, and has the
initial password **`user`**. This password is public and insecure: keep
the machine isolated until it is changed. Members of `staff` have doas
administrative access. After installation, log in on the console and run
`~/setup`. The text UI first runs `passwd`, then asks for the wireless PCI
device, SSID, and WPA/WPA2 passphrase. It stores a derived WPA key in a
root-only wifibox configuration, enables wifibox and xdm, and asks for a
reboot. Neither service is enabled by the custom installer before setup
completes. The xdm login starts cwm; its default terminal shortcut is
Alt+Enter.

Wifibox requires a supported PCI wireless device, bhyve/IOMMU support
enabled in firmware, and a compatible Linux driver. It does not support
USB Wi-Fi. The selected native driver is added to the devmatch blocklist;
boot-time or built-in drivers and pre-existing network settings may need
manual adjustment. See `man wifibox`, `man wifibox-guest` and
`/var/log/wifibox.log` for troubleshooting. The wizard configures one
WPA-PSK network; other Wi-Fi authentication methods require manual
configuration. Hardware and GPU compatibility depend on the selected
FreeBSD release and packages.