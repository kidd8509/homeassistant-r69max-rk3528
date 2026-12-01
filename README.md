# Home Assistant OS Port for R69MAX (Rockchip RK3528)

**English** | [简体中文](README_CN.md)

An unofficial board port of Home Assistant OS for the **R69MAX (RK3528, ARM64 TV box)**.
This repository contains **12 patches**. Apply them in order to the official
[operating-system](https://github.com/home-assistant/operating-system) source to
reproduce the complete board support and build a flashable SD card image, an
eMMC installer bundle, and a board-specific OTA bundle.

| Item | Value |
| --- | --- |
| Upstream project | `https://github.com/home-assistant/operating-system.git` |
| Base commit | `c7acf719b948b192ee11dd296f0cdb331e33f0c0` (`dev`, `18.5-29-gc7acf719b`, 2026-11-06) |
| Board version | `19.0.dev0` (`buildroot-external/meta`) |
| Kernel | Linux `6.18.60` (Rockchip config + board DTS/patches) |
| U-Boot | `proper` U-Boot `2026.04` (second stage) |
| Root filesystem | EROFS (read-only) + overlay, A/B slots |
| Update mechanism | RAUC, self-signed (development certificate) OTA |

<p align="center">
  <img src="images/r69max-hardware.webp" alt="R69MAX (RK3528) hardware" width="360">
</p>

> **Supported hardware**: R69MAX only (DTS compatible with
> `rockchip,rk3528-r69max`). Other RK3528 TV boxes may share the SoC but differ
> in DTS, power delivery, WiFi, front panel, and other details, so they cannot
> use this port directly.

> **Disclaimer**
> This is a personal/community port, **not** an officially supported Home
> Assistant target, and it has not gone through official hardware
> certification. Development images use a self-signed OTA certificate and a
> publicly known default root password (`1234`). Do not use them in production
> or expose them to the public Internet. Flashing carries a risk of bricking the
> device; back up the original firmware first.

## Table of Contents

- [Download](#download)
- [Documentation](#documentation)
- [Features and Verification Status](#features-and-verification-status)
- [Patch List](#patch-list)
- [1. Download the Base Source and Apply Patches](#1-download-the-base-source-and-apply-patches)
- [2. Build Environment](#2-build-environment)
- [3. Building](#3-building)
- [4. Flashing to an SD Card](#4-flashing-to-an-sd-card)
- [5. Installing to eMMC](#5-installing-to-emmc)
- [6. First Boot and Login](#6-first-boot-and-login)
- [7. A/B OTA Updates](#7-ab-ota-updates)
- [8. Known Issues and Limitations](#8-known-issues-and-limitations)
- [9. References and License](#9-references-and-license)

## Download

Prebuilt assets are attached to
[Release v1.0](https://github.com/kidd8509/homeassistant-r69max-rk3528/releases/tag/v1.0):

| Asset | Purpose |
| --- | --- |
| `haos_rk3528-r69max-19.0.dev0.img.xz` | SD card image (916 MB) |
| `haos-r69max-emmc.img.xz` | eMMC installer image (906 MB; decompress before use) |
| `install-emmc-image.sh` | eMMC installer |
| `SHA256SUMS` | Checksums for the raw eMMC image and the installer |
| `burning_haos_sd.sh` | SD card flashing helper (also at the repository root) |

GitHub limits each release asset to 2 GiB. The raw eMMC image is 2.2 GiB, so the
release ships it compressed as `haos-r69max-emmc.img.xz`. Before installing:

```bash
xz -dk haos-r69max-emmc.img.xz
sha256sum -c SHA256SUMS
```

## Documentation

Step-by-step guides live on the blog. Every screenshot in them comes from a running R69MAX:

- **Onboarding Home Assistant** — [English](https://blog.stoepfarm.cn/homeassistant/onboarding/) · [简体中文](https://blog.stoepfarm.cn/zh/homeassistant/onboarding/)
- **Adding WLAN** — [English](https://blog.stoepfarm.cn/homeassistant/wlan/) · [简体中文](https://blog.stoepfarm.cn/zh/homeassistant/wlan/)

Everything specific to this board — patches, build, flashing, OTA — stays in this README.

## Features and Verification Status

- Full-disk SD card boot; the installer runs from SD and writes the system to eMMC.
- Uses the device's existing boot chain and hands off through the FAT `boot.scr`
  to the board's `proper` U-Boot, which then starts the A/B slot via
  `haos-boot.scr`.
- A/B slots plus RAUC OTA; `bootstate` lives in a dedicated partition (`p6`,
  32 KiB U-Boot CRC environment) and supports automatic fallback when the
  kernel or DTB fails to load.
- Rockchip RK3528: USB 2.0/3.0, GMAC Ethernet, eMMC, SD, HDMI display and audio,
  analog AV codec, AIC8800 WiFi (MAC derived from the eMMC CID and fixed), and
  OpenVFD front-panel display.
- Native host OpenSSH (not inside Docker); root password changes survive reboots
  and OTA updates.
- Home Assistant Core `2026.11.1` and the official Apps are preinstalled.
- Self-healing for `hassio_dns`/mDNS startup hangs (systemd timer).

Status legend: ✅ verified on hardware; ⚠️ partially verified or has known
limitations; ❌ not working or not verified. Data comes from the 2026-11-18 and
2026-11-26 development records; see `buildroot-external/board/rockchip/rk3528_r69max/*.md`
inside the patches.

| Feature | Status | Notes |
| --- | --- | --- |
| SD card boot | ✅ | Both A/B slots on `mmcblk0` have booted on hardware |
| A/B OTA (SD) | ✅ | Real signed bundle A→B→A; Supervisor marked slots good automatically |
| A/B OTA (eMMC) | ✅ | Early eMMC image tested; the 2026-11-26 installer bundle still needs a full-disk reinstall test |
| eMMC installer | ⚠️ | Install logic and bundle checks pass; full-disk overwrite and cold boot of the latest bundle still need re-testing |
| USB 2.0 / 3.0 | ✅ | USB 3.0 depends on the USB PHY/GRF kernel patches and DTS (patches 02/03) |
| Ethernet | ✅ | GMAC0, DHCP works |
| WiFi (AIC8800) | ✅ | Fixed MAC avoids the bogus DHCP lease caused by a random MAC |
| HDMI display / HDMI audio | ✅ | HDMI audio confirmed by the user on hardware |
| Analog AV audio | ❌ | Software path is healthy but there is no sound on hardware; suspected AV cable pinout mismatch, unresolved |
| OpenVFD front panel | ✅ | Power icon adapted; stopping the service takes about 90 seconds on shutdown |
| Host OpenSSH | ⚠️ | Integrated and unit-tested; full login acceptance is still listed as pending |
| HA Core | ✅ | `2026.11.1` preinstalled; `http://127.0.0.1:8123` returned HTTP 200 |
| SD + eMMC with HAOS both present | ⚠️ | Supervisor reports `duplicate_os_installation`/`multiple_data_disks` |

## Patch List

The patches use the standard `git format-patch` format. Each patch is one
commit and **must be applied in numeric order**.

| # | Patch | Contents |
| --- | --- | --- |
| 01 | [0001-draft-of-rk3528-r69max-config.patch](patches/0001-draft-of-rk3528-r69max-config.patch) | Board scaffold: DTS, genimage layout, `meta`, rescue boot script, `rk3528_r69max_defconfig` |
| 02 | [0002-working-commit-20261115.patch](patches/0002-working-commit-20261115.patch) | SD-card boot chain and U-Boot handoff; USB 2.0 and basic eMMC; hwrng/USB PHY kernel patches; one-command build and SD flashing scripts |
| 03 | [0003-update-202601115-to-make-usb3.0-working-well.patch](patches/0003-update-202601115-to-make-usb3.0-working-well.patch) | USB 3.0, HDMI display, analog codec kernel patches; AIC8800 WiFi and OpenVFD packages; DTS display/audio nodes |
| 04 | [0004-haos-core-built-into-image-and-update-openvfd-power-.patch](patches/0004-haos-core-built-into-image-and-update-openvfd-power-.patch) | Preinstall Core `2026.11.1` and official Apps into the data partition; OpenVFD power icon; hassio data-partition script adjustments |
| 05 | [0005-verified-the-uboot-proper-image-and-add-a-emmc-image.patch](patches/0005-verified-the-uboot-proper-image-and-add-a-emmc-image.patch) | `proper` U-Boot build script/config, eMMC image builder `build-emmc-image.sh`, installer `install-emmc-image.sh`, handoff scripts |
| 06 | [0006-update-emmc-image-kernel-config-for-supporting-emmc-.patch](patches/0006-update-emmc-image-kernel-config-for-supporting-emmc-.patch) | Enable the eMMC controller in the kernel config; improve the installer (partition bounds, GPT, verification) |
| 07 | [0007-make-the-wifi-aic8800-fix-mac-with-the-emmc-cid-algo.patch](patches/0007-make-the-wifi-aic8800-fix-mac-with-the-emmc-cid-algo.patch) | Derive the WiFi MAC from the eMMC CID; AIC8800 load service and udev boot-medium rules; `haos-expand` adaptation |
| 08 | [0008-add-sshd-service-in-native-linux.patch](patches/0008-add-sshd-service-in-native-linux.patch) | Native host OpenSSH, root password and host key persistence, A/B boot script `uboot-ab.ush`, RAUC templates and image script changes, tests and verification docs |
| 09 | [0009-enter-the-sd-card-node-for-burning.patch](patches/0009-enter-the-sd-card-node-for-burning.patch) | SD flashing script asks for/confirms the target device node to reduce mistaken writes |
| 10 | [0010-fix-haos-self-heal-hassio_dns-mdns-startup-hang.patch](patches/0010-fix-haos-self-heal-hassio_dns-mdns-startup-hang.patch) | `fix-hassio-dns` systemd timer/service to self-heal `hassio_dns` and mDNS startup hangs |
| 11 | [0011-build-default-the-cache-to-the-sibling-cache-directory.patch](patches/0011-build-default-the-cache-to-the-sibling-cache-directory.patch) | Build scripts: default the cache to the sibling `cache/` directory (`../cache`) instead of `$HOME/hassos-cache`; `build-r69-rk3528.sh` exports `CACHE_DIR` so the container mounts that directory |
| 12 | [0012-fix-haos-raise-zram-backed-tmp-to-256m-for-docker-exec.patch](patches/0012-fix-haos-raise-zram-backed-tmp-to-256m-for-docker-exec.patch) | Raise the zram-backed `/tmp` from 16 MiB to 256 MiB so `docker exec` / the `ha` CLI / runc do not fail with ENOSPC |

> The patches contain source and scripts only. They do **not** include the
> U-Boot source tarball or the development signing keys; prepare those on the
> build machine as described in the next section.

## 1. Download the Base Source and Apply Patches

### 1.1 Get the Source from the Official Home Assistant Repository

```bash
mkdir -p ~/haos-r69max && cd ~/haos-r69max

git clone https://github.com/home-assistant/operating-system.git
cd operating-system

# Pin the upstream base commit validated by this port to keep the patches clean
# This leaves you in detached HEAD state, which is expected
git checkout c7acf719b948b192ee11dd296f0cdb331e33f0c0

# The Buildroot submodule must be initialized (~90 MiB; whole tree ~300 MiB)
git submodule update --init --recursive
```

Official release page (for upstream version reference only; **do not** flash
images for other boards onto this device):
<https://github.com/home-assistant/operating-system/releases>

### 1.2 Apply the Patches

Place this repository's `patches/` directory anywhere, then run:

```bash
# git am needs a committer identity; the author comes from each patch
git config user.name  "Your Name"
git config user.email "you@example.com"

# Apply from the repository root; the glob expands 0001..0012 in filename order
git am /path/to/repo-for-github/patches/*.patch
```

A successful run looks roughly like:

```text
Applying: draft of rk3528-r69max config
Applying: working commit 20261115 ...
...
Applying: fix(haos): self-heal hassio_dns mdns startup hang
Applying: build: default the cache to the sibling ../cache directory
Applying: fix(haos): raise zram-backed /tmp to 256M for docker exec
```

Check the result:

```bash
git log --oneline -12     # should show the 12 commits
git status --short        # should be empty
```

Optional consistency check: the resulting tree object should be
`eea20e2fd30cea2f4110b787b8bc33badc346bc8` — the original development tree
`321c64b5bc552001365a5cdb79876d19890aba5b` plus the patch 11 build-script fix and the patch 12 zram `/tmp` fix:

```bash
git rev-parse HEAD^{tree}
# dd3c5b340705fc01e5d7bb0442a8c49123fc907e
```

`git apply` also works if you only want the content without the commit
history, but `git am` is recommended: it keeps each patch's commit message,
which makes debugging and regenerating patches easier. After changing the
development tree, maintainers can regenerate the series with
`git format-patch c7acf719b..HEAD -o patches`.

### 1.3 Key Files Added by the Patches

```text
build-r69-rk3528.sh                     # one-command build entry point
build-emmc-image.sh                     # build the eMMC installer bundle (USB bundle)
burning_haos_sd.sh                      # SD card flashing
buildroot-external/configs/rk3528_r69max_defconfig
buildroot-external/board/rockchip/rk3528_r69max/
├── dts/rockchip/rk3528-r69max*.dts*    # board DTS
├── patches/linux/                      # 6 kernel patches
├── uboot-proper/                       # proper U-Boot source patches/config/build script
├── rootfs-overlay/                     # sshd, root password, hassio-dns self-heal, etc.
├── install-emmc-image.sh               # eMMC installer (runs on the HAOS host)
├── uboot-ab.ush / uboot-boot.ush       # A/B and rescue boot scripts
└── *.md                                # A/B, SSH, audio verification records
```

## 2. Build Environment

### 2.1 Host Requirements

The following is the environment actually used; other versions usually work but
have not been verified.

| Item | Requirement |
| --- | --- |
| OS | Linux x86_64 (tested: Ubuntu 20.04.4 LTS) |
| CPU / RAM | 4 cores / 8 GB is sufficient (tested); 8 cores / 16 GB recommended, enable swap with 8 GB |
| Disk | ≥ 100 GB free (source, Docker images, Buildroot output, download/ccache) |
| Docker | **Rootful** Docker ≥ 20.10 (tested 20.10.21), with `--privileged` and loop device support |
| User | Regular non-root user in the `docker` group (`scripts/enter.sh` refuses root) |
| Network | GitHub, ghcr.io, `version.home-assistant.io`, `ftp.denx.de`, Buildroot mirrors, Docker Hub/ECR |

The build runs inside a `hassos:local` container produced by the upstream
`Dockerfile` (Debian trixie + cross toolchain + `dockerd`). The host only needs
Docker and a few utilities.

### 2.2 Install Dependencies

```bash
sudo apt-get update
sudo apt-get install -y git curl xz-utils mtools gdisk

# Docker (Ubuntu 20.04 ships 20.10.x)
sudo apt-get install -y docker.io
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
# Log in again, or use newgrp docker, then verify:
docker info

# The build container needs loop devices
sudo modprobe loop
ls -l /dev/loop-control
```

> Docker Desktop, rootless Docker, Podman, or a remote Docker daemon will fail
> because loop devices/privileged mode are unavailable. Use a local rootful
> Docker daemon.

### 2.3 Cache Directory

All downloads, ccache, and the dind image live in one cache directory. This
port keeps that directory **inside the project folder**, next to the source tree
(`../cache` relative to `operating-system/`), instead of the upstream
`$HOME/hassos-cache` default, so source, cache, and build output can be moved,
backed up, or deleted together:

```bash
HAOS_ROOT="$HOME/haos-r69max"          # contains operating-system/ and cache/
export CACHE_DIR="$HAOS_ROOT/cache"    # optional: this is the default location
mkdir -p "$CACHE_DIR/dl/uboot"
```

The layout then looks like:

```text
~/haos-r69max/
├── operating-system/   # source + output_rk3528_r69max
└── cache/              # downloads, ccache, dind tar
```

`cache/` is a sibling of the source tree and is not part of the git repository,
so it is never committed. `build-r69-rk3528.sh` resolves this directory
(`$CACHE_DIR` when set, `../cache` otherwise) and exports it before calling
`scripts/enter.sh`, which mounts exactly that directory at `/cache`.
`build-emmc-image.sh` uses the same fallback, so **the build and the eMMC bundle
step always share one cache**. Set `CACHE_DIR` only when the cache must live
outside the project folder.

### 2.4 First Build on a New Machine: the 2 Cache Files

On a **new machine** or with an **empty cache directory**, the following 2 files
are not produced by `git clone`, `git am`, or Buildroot and must be prepared
before the first build. They are **not** part of this repository; the build
scripts check for them.

| Path (relative to `$CACHE_DIR`) | Size | Source | Purpose |
| --- | --- | --- | --- |
| `dl/uboot/u-boot-2026.04.tar.bz2` | 33 MiB | Official U-Boot source tarball | Build `proper` U-Boot |
| `docker-29.8.2-dind.qtrhUO.tar` | 354 MiB | Docker Hub/ECR | Build the preinstalled Core data partition |

Run a quick preflight before starting (both should print `OK`):

```bash
for f in \
  "$CACHE_DIR/dl/uboot/u-boot-2026.04.tar.bz2" \
  "$CACHE_DIR/docker-29.8.2-dind.qtrhUO.tar"; do
  [[ -r "$f" ]] && echo "OK   $f" || echo "MISS $f"
done
```

The failure points differ:

- **Missing dind tar**: `build-r69-rk3528.sh` exits immediately, before entering
  the build container.
- **Missing U-Boot tar**: it fails late, in the image generation stage
  (`haos_pre_image`) after the kernel/rootfs have been built, possibly hours in.

If another machine has already completed a build, copying its `$CACHE_DIR` is
usually faster than downloading everything again.

#### 2.4.1 U-Boot 2026.04 Source Tarball

```bash
curl -fL -o "$CACHE_DIR/dl/uboot/u-boot-2026.04.tar.bz2" \
  https://ftp.denx.de/pub/u-boot/u-boot-2026.04.tar.bz2

echo "ac7c04b8b7004923b00a4e5d6699c5df4d21233bac9fda690d8cfbc209fff2fd  $CACHE_DIR/dl/uboot/u-boot-2026.04.tar.bz2" \
  | sha256sum -c -
```

`uboot-proper/build.sh` verifies this SHA-256 again and will not continue if it
does not match. If the official mirror is slow, any trusted mirror is fine, but
the checksum must match.

#### 2.4.2 dind Image

While building the data partition, HAOS starts `dockerd` inside the build
container and imports the preinstalled container images with
`docker:29.8.2-dind`. `build-r69-rk3528.sh` requires a cached tarball of that
image (the script uses the filename `docker-29.8.2-dind.qtrhUO.tar`):

```bash
docker pull public.ecr.aws/docker/library/docker:29.8.2-dind
docker save -o "$CACHE_DIR/docker-29.8.2-dind.qtrhUO.tar" \
  public.ecr.aws/docker/library/docker:29.8.2-dind
```

The image in the tarball must carry the
`public.ecr.aws/docker/library/docker:29.8.2-dind` tag. Inside the container the
script first runs `docker load`, then:

```bash
docker tag public.ecr.aws/docker/library/docker:29.8.2-dind docker:29.8.2-dind
```

If the tag differs, this step fails; fix the tag locally and run `docker save`
again. To use a different filename, update the `archive=` variable at the top of
`build-r69-rk3528.sh` as well.

> The tarball only avoids re-pulling the image for every build; it must still
> exist because the script checks for it first.

### 2.5 Build Image

On the first run, `scripts/enter.sh` automatically runs:

```bash
docker build -t hassos:local .          # about 1.5 GiB
git submodule update --init             # if not initialized yet
```

No manual step is needed, but the build needs access to the Debian/Docker
package repositories.

## 3. Building

### 3.1 One-Command Build

```bash
cd ~/haos-r69max/operating-system
./build-r69-rk3528.sh
```

Run it as a regular user. The script resolves the cache directory from 2.3
(`$CACHE_DIR` when set, otherwise `../cache`), exports it for
`scripts/enter.sh`, switches to the repository root and then:

1. Checks that `docker-29.8.2-dind.qtrhUO.tar` exists in that cache directory.
2. Starts the `hassos:local` container through `scripts/enter.sh`
   (`--privileged`, repository mounted at `/build`, cache at `/cache`).
3. Starts `dockerd` in the container, loads, and tags the dind image.
4. Runs `make O=output_rk3528_r69max rk3528_r69max-config`.
5. Rebuilds the host U-Boot tools if `output_rk3528_r69max/host/bin/mkimage`
   already exists.
6. Runs `linux-dirclean` when a kernel patch is newer than `.stamp_patched`,
   and `linux-rebuild` when the kernel has been built before.
7. Runs `make O=output_rk3528_r69max rk3528_r69max` to produce the full image.

The first complete build takes hours, depending on CPU, RAM, and network. Most
time goes into the toolchain, kernel, Docker, and the preinstalled Core images.
Keep a log:

```bash
./build-r69-rk3528.sh 2>&1 | tee build-$(date +%Y%m%d).log
```

### 3.2 Build Outputs

```text
output_rk3528_r69max/images/
├── haos_rk3528-r69max-19.0.dev0.img.xz        # SD card/full-disk image
├── haos_rk3528-r69max-19.0.dev0.raucb         # board OTA bundle (kernel + rootfs only)
├── r69-kernel/                                # Image + DTB packaged for the slots
├── boot/                                      # FAT contents: proper, boot.scr, etc.
└── R69MAX_AB_VALIDATION.md                    # A/B notes copied from the board docs
```

The version comes from `buildroot-external/meta` (`19.0.dev0`). Changing that
file, or rebasing onto a different upstream base whose `meta` differs, changes
the output filenames; adjust the commands below accordingly.

### 3.3 Enter the Build Container / Manual Build

When passed arguments, `build-r69-rk3528.sh` runs them as a command inside the
container after loading the dind image:

```bash
./build-r69-rk3528.sh bash
# Inside the container (working directory /build):
make O=output_rk3528_r69max rk3528_r69max-config
make O=output_rk3528_r69max rk3528_r69max
```

`scripts/enter.sh` can also be called directly, but it falls back to
`$HOME/hassos-cache`; export `CACHE_DIR` first so it mounts the same cache as
the build script:

```bash
export CACHE_DIR=/path/to/cache
./scripts/enter.sh bash
```

### 3.4 Incremental Builds and Cleanup

- Re-running `./build-r69-rk3528.sh` is enough; Buildroot skips completed targets.
- After changing a kernel patch, the script detects the newer timestamp and runs
  `linux-dirclean`.
- The kernel directory is hard-coded to
  `output_rk3528_r69max/build/linux-6.18.60`; update `build-r69-rk3528.sh` when
  upgrading the kernel.
- Clean rebuild: `rm -rf output_rk3528_r69max` (keeping `$CACHE_DIR/dl` and
  `cc` significantly shortens the next build).
- Do not delete the U-Boot tarball or the dind tar.

## 4. Flashing to an SD Card

> Use a 16 GB or larger SD card. Writing **destroys** all data on the target
> disk, so confirm the device name first. Unmount all partitions on the target
> before writing.

### 4.1 Identify the Target Device

```bash
lsblk -o NAME,SIZE,TYPE,MODEL,MOUNTPOINT
```

The examples below assume a 32 GB SD card at `/dev/sdd`; do not copy that
blindly, confirm with your own output.

### 4.2 Option A: `burning_haos_sd.sh`

The script has two variables, `archive` and `card`; set them to the real image
and device:

```bash
cd output_rk3528_r69max/images
cp ../../burning_haos_sd.sh .
vi burning_haos_sd.sh
#   archive=haos_rk3528-r69max-19.0.dev0.img.xz
#   card=/dev/sdd
./burning_haos_sd.sh
```

The script checks the block device, confirms no partitions are mounted, runs
`xz -t`, decompresses the image (it stops if a same-named `.img` already exists,
to avoid flashing a stale file), checks card capacity, asks you to type the
device name, then writes with `dd` and verifies by reading the data back with
`cmp`.

### 4.3 Option B: Manual Write

```bash
cd output_rk3528_r69max/images
xz -dk haos_rk3528-r69max-19.0.dev0.img.xz

sudo dd if=haos_rk3528-r69max-19.0.dev0.img of=/dev/sdX \
  bs=4M status=progress conv=fsync
sudo blockdev --flushbufs /dev/sdX

# Read-back verification
size=$(stat -c %s haos_rk3528-r69max-19.0.dev0.img)
sudo cmp -n "$size" haos_rk3528-r69max-19.0.dev0.img /dev/sdX && echo OK
```

### 4.4 Adjust the SD Card GPT Entry Count

```bash
card=/dev/sdd  # adjust to the actual lsblk output
sudo sgdisk -S 32 -e "$card" &&
sudo sgdisk -v "$card" &&
sudo sgdisk -p "$card" &&
sync
```

This reduces the GPT entry table to 32 entries and moves the backup header to
the end of the card. Run it after flashing and before the first boot.

After writing (and the optional GPT adjustment), remove the SD card, insert it
into the R69MAX, and power on. On first boot the system moves the GPT backup
header to the end of the card and expands `hassos-data` (`p8`) to fill the card.
Do not cut power during this process.

## 5. Installing to eMMC

Installing to eMMC is not a plain `dd` of the SD image: it must preserve the
first 32768 sectors of the eMMC (the GPT is copied separately from the image)
and use the `mmc 0:1` boot-script variant. `build-emmc-image.sh` produces a
complete bundle that includes the installer.

### 5.1 Generate the eMMC Bundle

From the successfully built repository root:

```bash
./build-emmc-image.sh \
  output_rk3528_r69max/images/haos_rk3528-r69max-19.0.dev0.img.xz \
  emmc-bundle-$(date +%Y%m%d)
```

It uses the same cache as the build (`$CACHE_DIR` when set, otherwise `../cache`).

Arguments: the first is the full-disk SD image `.img.xz`; the second is a
**non-existing** output directory (the script uses `[[ ! -e $bundle ]]` and
exits if the directory already exists; choose another name or delete it first).
The host needs `xz`, `sgdisk`, `mtools`, Docker, and a built `hassos:local`
image.

The script:

1. Decompresses the image and verifies that the first partition starts at
   sector 32768.
2. Checks that `r69-ab-layout.txt` in the FAT partition is `r69-ab-v1`
   (kernel/DTB paired for A/B); otherwise it refuses to build a bundle from an
   old fixed-slot-A image.
3. Rebuilds `proper` U-Boot in `emmc` mode (boot scripts use `mmc 0:1`).
4. Replaces `boot.scr`, `boot-vendor.scr`, `haos-boot.scr`, and
   `u-boot-r69max-auto.img` in the FAT partition.
5. Resizes the GPT to 32 entries, moves the backup header, and verifies the
   table.
6. Copies `install-emmc-image.sh` and generates `SHA256SUMS`.

Output:

```text
emmc-bundle-YYYYMMDD/
├── haos-r69max-emmc.img     # about 2.2 GiB, full image of p1–p8
├── install-emmc-image.sh
└── SHA256SUMS
```

### 5.2 Transfer the Bundle to the Device

If you downloaded the release asset, decompress `haos-r69max-emmc.img.xz`
first. The recommended path is SCP directly to the device's data partition
(boot from SD first and confirm SSH works; if SCP/SFTP is unavailable, use the
USB stick method below):

```bash
scp -r emmc-bundle-20261126 root@192.168.3.168:/mnt/data/
```

Alternatively, copy it to a FAT32 USB stick, insert it, and mount it manually
(confirm that `/dev/sda1` is the USB stick first):

```bash
mkdir -p /mnt/usb
mount -o ro /dev/sda1 /mnt/usb
cd /mnt/usb/emmc-bundle-20261126
```

### 5.3 Run the Installer

The installer must run as root in a HAOS host shell (SSH or serial), and the
system must be **booted from the SD card**. If using the release asset, run
`xz -dk haos-r69max-emmc.img.xz` in the bundle directory first:

```bash
cd /mnt/data/emmc-bundle-20261126
sha256sum -c SHA256SUMS
sh install-emmc-image.sh --confirm
```

When using a USB stick, replace the first line with
`cd /mnt/usb/emmc-bundle-20261126`.

The installer:

- Finds the single eMMC in `/sys/class/block` (`device/type=MMC`).
- Requires the root filesystem, `/mnt/boot`, `/mnt/data`, and `/mnt/overlay` to
  all be on the SD card.
- Requires the target eMMC to have no mount points and no holders (unmount
  everything and disable swap first).
- Verifies `SHA256SUMS`, 512-byte logical sectors, target capacity, and
  partition boundaries.
- Writes only from the start of p1 (sector 32768) to the end of p8, **preserving
  the first 32768 sectors**.
- Reads the data back for comparison, copies the GPT, randomizes partition
  GUIDs, and verifies that the reserved area is unchanged.

`Installation verified.` means success. If power is lost or the write fails,
re-run without `--resume` to rewrite everything; `--resume` is only for the case
where the write completed but a later verification step was interrupted, and it
skips `dd` to verify the existing content.

Finish with:

```bash
poweroff
```

Remove the SD card and USB stick, then power on; the system boots from eMMC. The
data partition is expanded on first boot as well.

## 6. First Boot and Login

### 6.1 Serial Console

Debug UART settings: **1500000 8N1**, TTL level (usually 3.3 V; check the board
silkscreen/schematic), signal on `ttyS0` (UART0 M0). Both U-Boot and the kernel
use this baud rate, so U-Boot and kernel logs appear as soon as the device is
powered on.

### 6.2 Network and Web UI

The device gets an address over DHCP with hostname `homeassistant`. After the
first boot, open:

```text
http://homeassistant.local:8123
# or http://<device-ip>:8123
```

Follow the onboarding wizard to create the HA account.

### 6.3 SSH

The image ships a native host OpenSSH server (port 22) with these factory
credentials:

```text
Username: root
Password: 1234
```

The password is stored in the overlay (`/mnt/overlay/etc/haos-auth/`) and is
not reset by reboots or A/B OTA; only a full reinstall restores the factory
value. The SSH host key is generated on first boot and stored in the overlay;
the fingerprint changes after a reflash, which is expected.

For public-key login, place `authorized_keys` on the `CONFIG` volume of a USB
stick or in the `CONFIG` directory of the boot partition; `haos-config` imports
it at boot. An empty `authorized_keys` only removes public keys and does not
disable password login.

> If an SD card with HAOS and the eMMC system are both present, Supervisor
> discovers two systems through the GPT partition names and reports
> `duplicate_os_installation`. Remove the SD card after installing to eMMC.

## 7. A/B OTA Updates

### 7.1 Signing Keys (Important)

On the first build, `scripts/rauc.sh` generates a self-signed development
certificate in the repository root:

```text
key.pem    # private key; *.pem is ignored by .gitignore
cert.pem   # certificate
```

The certificate is added to `/etc/rauc/keyring.pem` in the image. **Back up
these two files**: rebuilding on another machine or deleting them creates a
different key, and then new OTA bundles will not be accepted by old systems (and
vice versa). Always sign a device fleet with the same key pair.

### 7.2 Install an OTA Bundle

Put a `.raucb` signed with the device's key on the data partition, then run on
the HAOS host:

```bash
rauc info /mnt/data/haos_rk3528-r69max-19.0.dev0.raucb
rauc install /mnt/data/haos_rk3528-r69max-19.0.dev0.raucb
reboot
```

RAUC writes only to the inactive slot (kernel + rootfs) and does not touch the
shared FAT, `proper`, GPT, the first 32768 sectors, overlay, or data. After the
reboot, `haos-boot.scr` selects the slot according to `BOOT_ORDER`; once the
system is healthy, Supervisor marks the slot good automatically and restores
its retry counter.

Check status:

```bash
rauc status
cat /proc/cmdline
fw_printenv BOOT_ORDER BOOT_A_LEFT BOOT_B_LEFT
```

Fallback: if the current slot's kernel/DTB cannot be loaded, the boot script
tries the other slot; when all attempts are exhausted it stops in the boot
environment instead of refilling the counters forever.

> A normal OTA bundle does not contain the boot chain. Upgrading `proper` U-Boot
> requires the maintenance flow and regenerated installation media. **Do not**
> install official HAOS OTA bundles for other boards, and do not mix bundles
> signed with different keys.

## 8. Known Issues and Limitations

1. **Development build**: version `19.0.dev0`, self-signed OTA certificate, and a
   publicly known default password. Not suitable for production or direct
   exposure to the Internet.
2. **Analog AV audio does not work**: HDMI audio is confirmed on hardware; the
   AV software path looks healthy (PCM RUNNING, correct clocks/gain) but there
   is no sound on hardware. An AV cable pinout mismatch is suspected but not
   confirmed.
3. **Slow OpenVFD shutdown**: stopping the service takes about 90 seconds. The
   verification run only set a 5-second timeout in `/run` temporarily; the
   persistent configuration was not changed.
4. **Dual-media warning**: with HAOS on both SD and eMMC, Supervisor reports
   `duplicate_os_installation` / `multiple_data_disks` because UDisks sees two
   installations. It does not affect single-media boot; remove the SD card when
   using eMMC.
5. **SSH acceptance**: native sshd, password persistence, and host key
   persistence pass configuration and unit tests, but full login acceptance
   (wrong password, SFTP, fingerprint across reboot/OTA) is still listed as
   pending in the development records.
6. **Recovery boundaries**: fallback when the kernel/DTB fails to load has been
   verified; kernel panic, userspace hang, power loss during writes, and
   watchdog reset have not been fully verified.
7. **Cold boot on new media**: a freshly flashed SD image (first boot) and a
   full-disk overwrite plus cold boot of the latest eMMC bundle still need
   re-testing.
8. **GPT entry count**: the built SD image defaults to a 128-entry partition
   table. After adjusting it to 32 entries as described in 4.4, it better fits
   the boot firmware's memory limit; `sgdisk -v` may still warn about the entry
   table size.
9. **Build-time local files**: the U-Boot source tarball and the dind image tar
   are not in this repository; missing files stop the build (see 2.4).
10. **Upstream drift**: the patches are only guaranteed to apply cleanly on
    base commit `c7acf719b`; later upstream changes may conflict.

## 9. References and License

- Home Assistant Operating System: <https://github.com/home-assistant/operating-system>
- HAOS developer documentation: <https://contributors.home-assistant.io/os/operating-system/>
- Buildroot: <https://buildroot.org/>
- RAUC: <https://rauc.io/>
- U-Boot: <https://www.denx.de/wiki/U-Boot>
- OpenVFD: <https://github.com/Arthur-Liberman/linux_openvfd>
- AIC8800 driver: <https://github.com/friendlyarm/aic8800>

The patches in this repository are modifications of Home Assistant OS (Apache
License 2.0) and remain under the upstream license. The U-Boot source tarball
and hardware documentation are not distributed here; their copyright belongs to
their respective owners. This project is not affiliated with Home Assistant /
the Open Home Foundation, Rockchip, or the device vendor.
