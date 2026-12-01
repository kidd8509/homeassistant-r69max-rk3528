# Home Assistant OS 移植：R69MAX（Rockchip RK3528）

[English](README.md) | **简体中文**

面向 **R69MAX（RK3528，ARM64 TV Box）** 的 Home Assistant OS 非官方板级移植。
本仓库只包含 **12 个补丁**，按顺序应用到 Home Assistant 官方
[operating-system](https://github.com/home-assistant/operating-system) 源码后，
即可得到与本项目开发树一致的完整板级支持，并编译出可烧录的 SD 卡镜像、eMMC
安装包和本板 OTA 包。

| 项目 | 值 |
| --- | --- |
| 上游项目 | `https://github.com/home-assistant/operating-system.git` |
| 基线提交 | `c7acf719b948b192ee11dd296f0cdb331e33f0c0`（`dev`，`18.5-29-gc7acf719b`，2026-11-06） |
| 本板版本号 | `19.0.dev0`（`buildroot-external/meta`） |
| 内核 | Linux `6.18.60`（Rockchip 配置 + 本板 DTS/补丁） |
| U-Boot | `proper` U-Boot `2026.04`（第二阶段） |
| 根文件系统 | EROFS（只读）+ overlay，A/B 双槽 |
| 更新机制 | RAUC，自签名（开发证书）OTA |

<p align="center">
  <img src="images/r69max-hardware.webp" alt="R69MAX (RK3528) 硬件" width="360">
</p>

> **适用设备**：仅适用于 R69MAX 板型（DTS 兼容 `rockchip,rk3528-r69max`）。
> 其他 RK3528 电视盒子即使 SoC 相同，DTS、供电、WiFi、前面板等也可能不同，
> 不能直接套用。

> **免责声明**
> 这是个人/社区开发中的移植，**不是** Home Assistant 官方支持的目标，未经过
> 官方硬件认证。开发版镜像使用自签名 OTA 证书，默认 root 密码为公开的
> `1234`，请勿直接用于生产或暴露在公网。刷机有变砖风险，请先备份原机固件。

## 目录

- [下载](#下载)
- [文档](#文档)
- [特性与验证状态](#特性与验证状态)
- [补丁清单](#补丁清单)
- [一、下载基础源码并应用补丁](#一下载基础源码并应用补丁)
- [二、编译环境准备](#二编译环境准备)
- [三、编译](#三编译)
- [四、烧录到 SD 卡](#四烧录到-sd-卡)
- [五、安装到 eMMC](#五安装到-emmc)
- [六、首次启动与登录](#六首次启动与登录)
- [七、A/B OTA 更新](#七ab-ota-更新)
- [八、已知问题与限制](#八已知问题与限制)
- [九、参考与许可](#九参考与许可)

## 下载

预编译产物见
[Release v1.0](https://github.com/kidd8509/homeassistant-r69max-rk3528/releases/tag/v1.0)：

| 文件 | 用途 |
| --- | --- |
| `haos_rk3528-r69max-19.0.dev0.img.xz` | SD 卡整盘镜像（916 MB） |
| `haos-r69max-emmc.img.xz` | eMMC 安装包镜像（906 MB，使用前先解压） |
| `install-emmc-image.sh` | eMMC 安装器 |
| `SHA256SUMS` | 原始 eMMC 镜像和安装器的校验和 |
| `burning_haos_sd.sh` | SD 卡烧录脚本（仓库根目录也有一份） |

GitHub 单个 release asset 上限为 2 GiB，原始 eMMC 镜像为 2.2 GiB，因此发布为
`haos-r69max-emmc.img.xz`。安装前先解压并校验：

```bash
xz -dk haos-r69max-emmc.img.xz
sha256sum -c SHA256SUMS
```

## 文档

分步指南在博客上，截图全部来自真实 R69MAX 的实测：

- **初始化 Home Assistant** — [English](https://blog.stoepfarm.cn/homeassistant/onboarding/) · [简体中文](https://blog.stoepfarm.cn/zh/homeassistant/onboarding/)
- **添加 WLAN** — [English](https://blog.stoepfarm.cn/homeassistant/wlan/) · [简体中文](https://blog.stoepfarm.cn/zh/homeassistant/wlan/)

与本板相关的内容（补丁、编译、烧录、OTA）仍在本文下面的章节里。

## 特性与验证状态

- SD 卡整盘启动；从 SD 运行安装器把系统写入 eMMC。
- 使用设备原有引导链，通过 FAT 中的 `boot.scr` 接力到本板 `proper` U-Boot，
  再由 `haos-boot.scr` 按 A/B 槽启动。
- A/B 双槽 + RAUC OTA；`bootstate` 放在独立分区 `p6`（32 KiB U-Boot CRC 环境），
  支持内核/DTB 加载失败自动回退。
- Rockchip RK3528：USB 2.0/3.0、GMAC 以太网、eMMC、SD、HDMI 显示与音频、
  模拟 AV codec、AIC8800 WiFi（MAC 由 eMMC CID 派生并固定）、OpenVFD 前面板显示。
- 主机原生 OpenSSH（非 Docker 内），root 密码修改可跨重启和 OTA 保留。
- 预装 Home Assistant Core `2026.11.1` 与官方 Apps。
- `hassio_dns`/mDNS 启动挂起自愈（systemd timer）。

状态说明：✅ 实机验证通过；⚠️ 部分验证/有已知限制；❌ 未通过或未验证。
数据来自 2026-11-18 / 2026-11-26 的开发记录，详见补丁内
`buildroot-external/board/rockchip/rk3528_r69max/*.md`。

| 功能 | 状态 | 说明 |
| --- | --- | --- |
| SD 卡启动 | ✅ | `mmcblk0` 上的 A/B 槽均已实际启动 |
| A/B OTA（SD） | ✅ | 真实签名包 A→B→A，Supervisor 自动 mark-good |
| A/B OTA（eMMC） | ✅ | 早期 eMMC 镜像已实测；2026-11-26 新安装包待整盘覆盖复测 |
| eMMC 安装器 | ⚠️ | 安装逻辑与包校验通过；最新包的整盘覆盖与冷启动待复测 |
| USB 2.0 / 3.0 | ✅ | USB 3.0 依赖 USB PHY/GRF 内核补丁与 DTS（补丁 02/03） |
| 以太网 | ✅ | GMAC0，DHCP 正常 |
| WiFi（AIC8800） | ✅ | 固定 MAC 后不再因随机 MAC 拿到异常 DHCP 地址 |
| HDMI 显示 / HDMI 音频 | ✅ | 用户实机确认 HDMI 出声 |
| 模拟 AV 音频 | ❌ | 软件通路正常，但实机未出声；疑似 AV 转接线针序问题，未定论 |
| OpenVFD 前面板 | ✅ | 电源图标已适配；关机时服务停止约需 90 秒 |
| 主机 OpenSSH | ⚠️ | 已集成，单元测试通过；完整登录验收记录仍列为待补测 |
| HA Core | ✅ | 预装 `2026.11.1`，本机 8123 返回 HTTP 200 |
| SD + eMMC 同时装 HAOS | ⚠️ | Supervisor 报 `duplicate_os_installation`/`multiple_data_disks` |

## 补丁清单

补丁是标准 `git format-patch` 格式，每个补丁对应一个提交，**必须按编号顺序应用**。

| # | 补丁 | 内容 |
| --- | --- | --- |
| 01 | [0001-draft-of-rk3528-r69max-config.patch](patches/0001-draft-of-rk3528-r69max-config.patch) | 板级骨架：DTS、genimage 分区、`meta`、救援引导脚本、`rk3528_r69max_defconfig` |
| 02 | [0002-working-commit-20261115.patch](patches/0002-working-commit-20261115.patch) | 打通 SD 卡启动链与 U-Boot 接力；USB 2.0、eMMC 基本可用；hwrng / USB PHY 内核补丁；新增一键编译脚本和 SD 烧录脚本 |
| 03 | [0003-update-202601115-to-make-usb3.0-working-well.patch](patches/0003-update-202601115-to-make-usb3.0-working-well.patch) | USB 3.0、HDMI 显示、模拟 codec 内核补丁；新增 AIC8800 WiFi、OpenVFD 软件包；扩展 DTS 显示/音频节点 |
| 04 | [0004-haos-core-built-into-image-and-update-openvfd-power-.patch](patches/0004-haos-core-built-into-image-and-update-openvfd-power-.patch) | 把 Core `2026.11.1` 与官方 Apps 预装进 data 分区；OpenVFD 电源图标；调整 hassio data 分区脚本 |
| 05 | [0005-verified-the-uboot-proper-image-and-add-a-emmc-image.patch](patches/0005-verified-the-uboot-proper-image-and-add-a-emmc-image.patch) | 新增 `proper` U-Boot 构建脚本/配置、eMMC 整盘镜像构建脚本 `build-emmc-image.sh`、安装器 `install-emmc-image.sh`、接力脚本 |
| 06 | [0006-update-emmc-image-kernel-config-for-supporting-emmc-.patch](patches/0006-update-emmc-image-kernel-config-for-supporting-emmc-.patch) | 打开 eMMC 控制器内核配置；完善安装器（分区边界、GPT、校验） |
| 07 | [0007-make-the-wifi-aic8800-fix-mac-with-the-emmc-cid-algo.patch](patches/0007-make-the-wifi-aic8800-fix-mac-with-the-emmc-cid-algo.patch) | WiFi MAC 由 eMMC CID 派生；AIC8800 加载服务与 udev 引导介质规则；`haos-expand` 适配 |
| 08 | [0008-add-sshd-service-in-native-linux.patch](patches/0008-add-sshd-service-in-native-linux.patch) | 主机原生 OpenSSH、root 密码/主机密钥持久化、A/B 引导脚本 `uboot-ab.ush`、RAUC 模板与镜像脚本改造、测试与验收文档 |
| 09 | [0009-enter-the-sd-card-node-for-burning.patch](patches/0009-enter-the-sd-card-node-for-burning.patch) | SD 烧录脚本支持确认目标设备节点，减少误写 |
| 10 | [0010-fix-haos-self-heal-hassio_dns-mdns-startup-hang.patch](patches/0010-fix-haos-self-heal-hassio_dns-mdns-startup-hang.patch) | 新增 `fix-hassio-dns` systemd timer/service，自愈 `hassio_dns` 与 mDNS 启动挂起 |
| 11 | [0011-build-default-the-cache-to-the-sibling-cache-directory.patch](patches/0011-build-default-the-cache-to-the-sibling-cache-directory.patch) | 编译脚本：缓存目录默认改为源码同级的 `cache/`（`../cache`），不再回退 `$HOME/hassos-cache`；`build-r69-rk3528.sh` 导出 `CACHE_DIR`，让容器挂载同一目录 |
| 12 | [0012-fix-haos-raise-zram-backed-tmp-to-256m-for-docker-exec.patch](patches/0012-fix-haos-raise-zram-backed-tmp-to-256m-for-docker-exec.patch) | 把 zram 承载的 `/tmp` 从 16 MiB 提升到 256 MiB，避免 `docker exec` / `ha` CLI / runc 因 ENOSPC 失败 |

> 补丁只包含源码和脚本，**不包含** U-Boot 源码包和开发签名密钥，
> 这些需要在构建机本地准备，见下一节。

## 一、下载基础源码并应用补丁

### 1.1 从 Home Assistant 官方地址获取源码

```bash
mkdir -p ~/haos-r69max && cd ~/haos-r69max

git clone https://github.com/home-assistant/operating-system.git
cd operating-system

# 固定到本移植验证过的上游基线，避免上游变动导致补丁偏移
# 这会进入 detached HEAD 状态，属于正常现象
git checkout c7acf719b948b192ee11dd296f0cdb331e33f0c0

# Buildroot 子模块必须初始化（约 90 MiB，整个仓库约 300 MiB）
git submodule update --init --recursive
```

官方发布页（仅用于了解上游版本，**不要**下载其他机型的镜像刷本机）：
<https://github.com/home-assistant/operating-system/releases>

### 1.2 应用补丁

把本仓库的 `patches/` 目录放到任意位置，然后：

```bash
# git am 需要 committer 身份；作者信息来自补丁本身
git config user.name  "Your Name"
git config user.email "you@example.com"

# 从仓库根目录应用，通配符会按文件名顺序展开 0001..0012
git am /path/to/repo-for-github/patches/*.patch
```

应用成功的输出大致为（英文 locale 下为 `Applying:`）：

```text
应用：draft of rk3528-r69max config
应用：working commit 20261115 ...
...
应用：fix(haos): self-heal hassio_dns mdns startup hang
应用：build: default the cache to the sibling ../cache directory
应用：fix(haos): raise zram-backed /tmp to 256M for docker exec
```

检查：

```bash
git log --oneline -12     # 应看到上面 12 个提交
git status --short        # 应为空
```

可选的一致性校验：应用后工作树的 tree 对象应为
`eea20e2fd30cea2f4110b787b8bc33badc346bc8`，即原始开发树
`321c64b5bc552001365a5cdb79876d19890aba5b` 加上第 11 个补丁的脚本修正和第 12 个补丁的 zram `/tmp` 修正：

```bash
git rev-parse HEAD^{tree}
# dd3c5b340705fc01e5d7bb0442a8c49123fc907e
```

如果只想看内容而不保留提交历史，也可以 `git apply`；但推荐 `git am`，
它保留每个补丁的提交说明，后续排查和再生成补丁都更方便。维护者修改开发树后，
可用 `git format-patch c7acf719b..HEAD -o patches` 重新生成补丁集。

### 1.3 打补丁后新增的关键文件

```text
build-r69-rk3528.sh                     # 一键编译入口
build-emmc-image.sh                     # 生成 eMMC 安装包（U 盘 bundle）
burning_haos_sd.sh                      # SD 卡烧录
buildroot-external/configs/rk3528_r69max_defconfig
buildroot-external/board/rockchip/rk3528_r69max/
├── dts/rockchip/rk3528-r69max*.dts*    # 本板 DTS
├── patches/linux/                      # 6 个内核补丁
├── uboot-proper/                       # proper U-Boot 源码补丁/配置/构建脚本
├── rootfs-overlay/                     # sshd、root 密码、hassio-dns 自愈等
├── install-emmc-image.sh               # eMMC 安装器（运行在 HAOS 主机）
├── uboot-ab.ush / uboot-boot.ush       # A/B 与救援引导脚本
└── *.md                                # A/B、SSH、音频验收记录
```

## 二、编译环境准备

### 2.1 主机要求

以下为实际使用的环境；其他版本通常可行，但未验证。

| 项目 | 要求 |
| --- | --- |
| 操作系统 | Linux x86_64（实测 Ubuntu 20.04.4 LTS） |
| CPU / 内存 | 4 核 / 8 GB 可完成（实测）；建议 8 核 / 16 GB，8 GB 时建议启用 swap |
| 磁盘 | ≥ 100 GB 空闲（源码、Docker 镜像、Buildroot 输出、下载/ccache 缓存） |
| Docker | **rootful** Docker ≥ 20.10（实测 20.10.21），支持 `--privileged` 与 loop 设备 |
| 用户 | 普通非 root 用户，且在 `docker` 组（`scripts/enter.sh` 会拒绝 root） |
| 网络 | GitHub、ghcr.io、`version.home-assistant.io`、`ftp.denx.de`、Buildroot 镜像、Docker Hub/ECR |

构建在官方 `Dockerfile` 生成的 `hassos:local` 容器内进行（Debian trixie +
交叉工具链 + `dockerd`），宿主机只需要 Docker 和少量工具。

### 2.2 安装依赖

```bash
sudo apt-get update
sudo apt-get install -y git curl xz-utils mtools gdisk

# Docker（Ubuntu 20.04 仓库版本即 20.10.x）
sudo apt-get install -y docker.io
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
# 重新登录，或 newgrp docker 后验证：
docker info

# 构建容器需要 loop 设备
sudo modprobe loop
ls -l /dev/loop-control
```

> 若使用 Docker Desktop、rootless Docker、Podman 或远程 Docker，构建会因
> 无法使用 loop 设备/privileged 而失败。请使用本机 rootful Docker。

### 2.3 缓存目录

所有下载、ccache 和 dind 镜像都放在同一个缓存目录。本项目把缓存放在
**项目文件夹内**、与源码目录同级（相对 `operating-system/` 即 `../cache`），
而不是上游默认的 `$HOME/hassos-cache`，这样源码、缓存和编译输出可以一起移动、
备份或删除：

```bash
HAOS_ROOT="$HOME/haos-r69max"          # 内含 operating-system/ 和 cache/
export CACHE_DIR="$HAOS_ROOT/cache"    # 可选：export 的值就是默认位置
mkdir -p "$CACHE_DIR/dl/uboot"
```

目录结构：

```text
~/haos-r69max/
├── operating-system/   # 源码 + output_rk3528_r69max
└── cache/              # 下载、ccache、dind tar
```

`cache/` 与源码目录同级，不在 git 仓库内，不会被误提交。
`build-r69-rk3528.sh` 会解析这个目录（设置了 `CACHE_DIR` 就用它，否则用
`../cache`）并导出给 `scripts/enter.sh`，由后者把它挂到容器的 `/cache`；
`build-emmc-image.sh` 使用同一套回退规则，因此**编译和生成 eMMC 包始终共用
同一个缓存**。只有在缓存必须放在项目文件夹之外时，才需要设置 `CACHE_DIR`。

### 2.4 全新机器首次构建：缓存中的 2 个文件

在**全新机器**或**空的缓存目录**上，下面 2 个文件不会由 `git clone`、
`git am` 或 Buildroot 自动生成，必须在第一次编译前准备好。它们都**不在本仓库中**，
构建脚本会检查它们。

| 路径（相对 `$CACHE_DIR`） | 大小 | 来源 | 用途 |
| --- | --- | --- | --- |
| `dl/uboot/u-boot-2026.04.tar.bz2` | 33 MiB | 官方 U-Boot 源码包 | 编译 `proper` U-Boot |
| `docker-29.8.2-dind.qtrhUO.tar` | 354 MiB | Docker Hub/ECR | 构建预装 Core 的 data 分区时使用 |

开编前建议先做一次预检（两项都应为 `OK`）：

```bash
for f in \
  "$CACHE_DIR/dl/uboot/u-boot-2026.04.tar.bz2" \
  "$CACHE_DIR/docker-29.8.2-dind.qtrhUO.tar"; do
  [[ -r "$f" ]] && echo "OK   $f" || echo "MISS $f"
done
```

失败发生的时机不同：

- **dind tar 缺失**：`build-r69-rk3528.sh` 在进入构建容器前立即退出。
- **U-Boot tar 缺失**：要等内核/rootfs 编译完、生成镜像阶段
  （`haos_pre_image`）才失败，可能已经过去数小时。

如果已有另一台完成过构建的机器，直接拷贝它的 `$CACHE_DIR` 通常比重新下载更快。

#### 2.4.1 U-Boot 2026.04 源码包

```bash
curl -fL -o "$CACHE_DIR/dl/uboot/u-boot-2026.04.tar.bz2" \
  https://ftp.denx.de/pub/u-boot/u-boot-2026.04.tar.bz2

echo "ac7c04b8b7004923b00a4e5d6699c5df4d21233bac9fda690d8cfbc209fff2fd  $CACHE_DIR/dl/uboot/u-boot-2026.04.tar.bz2" \
  | sha256sum -c -
```

`uboot-proper/build.sh` 会再次校验这个 SHA-256，校验失败不会继续编译。
如果官方镜像下载慢，可从任意可信镜像获取同名文件，但校验和必须一致。

#### 2.4.2 dind 镜像

HAOS 生成 data 分区时会在构建容器内启动 `dockerd`，并用
`docker:29.8.2-dind` 导入预装容器镜像。`build-r69-rk3528.sh` 要求缓存中
存在该镜像的 tar 包（脚本内文件名为 `docker-29.8.2-dind.qtrhUO.tar`）：

```bash
docker pull public.ecr.aws/docker/library/docker:29.8.2-dind
docker save -o "$CACHE_DIR/docker-29.8.2-dind.qtrhUO.tar" \
  public.ecr.aws/docker/library/docker:29.8.2-dind
```

tar 包里的镜像必须带有 `public.ecr.aws/docker/library/docker:29.8.2-dind`
这个 tag：容器内会先 `docker load`，再执行

```bash
docker tag public.ecr.aws/docker/library/docker:29.8.2-dind docker:29.8.2-dind
```

如果 tag 不一致，这一步会失败，请先在本机修正 tag 后重新 `docker save`。
若想用别的文件名，需要同步修改 `build-r69-rk3528.sh` 顶部的 `archive=` 变量。

> 该 tar 包只是避免每次构建都从网络重新拉取；它仍然必须存在，因为脚本会先检查。

### 2.5 构建镜像

首次执行编译脚本时，`scripts/enter.sh` 会自动：

```bash
docker build -t hassos:local .          # 约 1.5 GiB
git submodule update --init             # 若尚未初始化
```

不需要手动执行，但需要能访问 Debian/Docker 软件源。

## 三、编译

### 3.1 一键编译

```bash
cd ~/haos-r69max/operating-system
./build-r69-rk3528.sh
```

脚本以普通用户运行：先按 2.3 解析缓存目录（设置了 `CACHE_DIR` 就用它，否则用
`../cache`）并导出给 `scripts/enter.sh`，再切换到仓库根目录，然后：

1. 检查该缓存目录下 `docker-29.8.2-dind.qtrhUO.tar` 是否存在。
2. 通过 `scripts/enter.sh` 启动 `hassos:local` 容器（`--privileged`，挂载
   仓库到 `/build`、缓存到 `/cache`）。
3. 在容器内启动 `dockerd`，加载并标记 dind 镜像。
4. 执行 `make O=output_rk3528_r69max rk3528_r69max-config`。
5. 若 `output_rk3528_r69max/host/bin/mkimage` 已存在，重建 host U-Boot tools。
6. 内核补丁比 `.stamp_patched` 新时执行 `linux-dirclean`；已构建过内核时
   执行 `linux-rebuild`。
7. 执行 `make O=output_rk3528_r69max rk3528_r69max` 生成完整镜像。

首次完整构建通常需要数小时（取决于 CPU、内存和网络），主要耗时在工具链、
内核、Docker 和预装 Core 镜像的下载/打包。建议保存日志：

```bash
./build-r69-rk3528.sh 2>&1 | tee build-$(date +%Y%m%d).log
```

### 3.2 编译产物

```text
output_rk3528_r69max/images/
├── haos_rk3528-r69max-19.0.dev0.img.xz        # SD 卡/整盘镜像
├── haos_rk3528-r69max-19.0.dev0.raucb         # 本板 OTA 包（仅 kernel + rootfs）
├── r69-kernel/                                # 打包进槽的 Image + DTB
├── boot/                                      # FAT 内容：proper、boot.scr 等
└── R69MAX_AB_VALIDATION.md                    # 从板级文档复制的 A/B 说明
```

版本号来自 `buildroot-external/meta`（`19.0.dev0`）。如果修改该文件，或换用
其他上游基线（其 `meta` 可能不同），产物文件名会随之变化，后文命令中的文件名
请按实际替换。

### 3.3 进入构建容器 / 手动编译

`build-r69-rk3528.sh` 带参数时会把参数当作容器内命令执行，并已完成 dind 加载：

```bash
./build-r69-rk3528.sh bash
# 容器内（工作目录 /build）：
make O=output_rk3528_r69max rk3528_r69max-config
make O=output_rk3528_r69max rk3528_r69max
```

也可以直接调用官方入口，但它会回退到 `$HOME/hassos-cache`；先导出
`CACHE_DIR`，才能和编译脚本挂载同一个缓存：

```bash
export CACHE_DIR=/path/to/cache
./scripts/enter.sh bash
```

### 3.4 增量编译与清理

- 直接重跑 `./build-r69-rk3528.sh` 即可，Buildroot 会跳过已完成的目标。
- 修改内核补丁后重跑脚本，脚本会检测补丁时间戳并 `linux-dirclean`。
- 脚本中内核目录硬编码为 `output_rk3528_r69max/build/linux-6.18.60`，升级内核
  版本时需要同步修改 `build-r69-rk3528.sh`。
- 彻底重建：`rm -rf output_rk3528_r69max`（保留 `$CACHE_DIR/dl` 和 `cc` 可大幅
  缩短下次构建）。
- 不要删除 U-Boot 源码包和 dind tar。

## 四、烧录到 SD 卡

> 建议 16 GB 及以上 SD 卡。写盘会**彻底销毁**目标盘数据，务必先确认设备名。
> 写卡前请卸载目标盘的所有分区。

### 4.1 确认目标设备

```bash
lsblk -o NAME,SIZE,TYPE,MODEL,MOUNTPOINT
```

以 32 GB SD 卡出现在 `/dev/sdd` 为例（不要照抄，按实际输出确认）。

### 4.2 方式 A：使用 `burning_haos_sd.sh`

脚本里有 `archive` 和 `card` 两个变量，先改成实际的镜像名和设备：

```bash
cd output_rk3528_r69max/images
cp ../../burning_haos_sd.sh .
vi burning_haos_sd.sh
#   archive=haos_rk3528-r69max-19.0.dev0.img.xz
#   card=/dev/sdd
./burning_haos_sd.sh
```

脚本会依次：检查块设备、确认无分区挂载、`xz -t` 校验压缩包、解压出 `.img`
（同名文件已存在时会停止，避免误烧旧文件）、检查卡容量、要求手动输入设备名
确认、`dd` 写入并 `cmp` 回读校验。

### 4.3 方式 B：手动写入

```bash
cd output_rk3528_r69max/images
xz -dk haos_rk3528-r69max-19.0.dev0.img.xz

sudo dd if=haos_rk3528-r69max-19.0.dev0.img of=/dev/sdX \
  bs=4M status=progress conv=fsync
sudo blockdev --flushbufs /dev/sdX

# 回读校验
size=$(stat -c %s haos_rk3528-r69max-19.0.dev0.img)
sudo cmp -n "$size" haos_rk3528-r69max-19.0.dev0.img /dev/sdX && echo OK
```

### 4.4 调整 SD 卡 GPT 条目数

```bash
card=/dev/sdd  # 按本次 lsblk 的实际结果修改
sudo sgdisk -S 32 -e "$card" &&
sudo sgdisk -v "$card" &&
sudo sgdisk -p "$card" &&
sync
```


写入完成后拔出 SD 卡，插入 R69MAX，上电。首次启动会自动把 GPT 备份头移动到
卡末尾，并把 `hassos-data`（p8）扩展到整张卡，写入过程中请勿断电。

## 五、安装到 eMMC

eMMC 安装不是把 SD 镜像直接 `dd` 到 eMMC：它需要保留 eMMC 前 32768 扇区
（GPT 单独从镜像复制），并且要使用 `mmc 0:1` 版本的引导脚本。
`build-emmc-image.sh` 会生成包含安装器的完整 bundle。

### 5.1 生成 eMMC 安装包

在已成功编译的仓库根目录执行：

```bash
./build-emmc-image.sh \
  output_rk3528_r69max/images/haos_rk3528-r69max-19.0.dev0.img.xz \
  emmc-bundle-$(date +%Y%m%d)
```

它默认使用与编译相同的缓存目录（设置了 `CACHE_DIR` 就用它，否则用 `../cache`）。

参数：第一个是 SD 整盘镜像 `.img.xz`，第二个是**尚不存在**的输出目录
（脚本用 `[[ ! -e $bundle ]]` 检查，同名目录已存在时会直接退出，请换名或先删除）。
宿主机需要 `xz`、`sgdisk`、`mtools`、Docker，以及已构建的 `hassos:local`。

脚本会：

1. 解压镜像，确认第一分区起始扇区为 32768。
2. 检查 FAT 中的 `r69-ab-layout.txt` 是否为 `r69-ab-v1`（要求内核/DTB 已按
   A/B 配对），否则拒绝把旧的固定 A 槽镜像做成安装包。
3. 以 `emmc` 模式重新编译 `proper` U-Boot（引导脚本使用 `mmc 0:1`）。
4. 替换 FAT 中的 `boot.scr`、`boot-vendor.scr`、`haos-boot.scr`、
   `u-boot-r69max-auto.img`。
5. 把 GPT 调整为 32 项并移动备份头、校验 GPT。
6. 复制 `install-emmc-image.sh`，生成 `SHA256SUMS`。

产物：

```text
emmc-bundle-YYYYMMDD/
├── haos-r69max-emmc.img     # 约 2.2 GiB，p1–p8 的完整镜像
├── install-emmc-image.sh
└── SHA256SUMS
```

### 5.2 把 bundle 传到设备

如果下载的是 release 产物，先解压 `haos-r69max-emmc.img.xz`。推荐通过 SSH
直接传到设备的 data 分区（需要先按第六节从 SD 启动并确认 SSH 可登录；
若 SCP/SFTP 不可用，改用下面的 U 盘方式）：

```bash
scp -r emmc-bundle-20261126 root@192.168.3.168:/mnt/data/
```

也可以放到 FAT32 U 盘，插入设备后手动挂载（先确认 `/dev/sda1` 是 U 盘）：

```bash
mkdir -p /mnt/usb
mount -o ro /dev/sda1 /mnt/usb
cd /mnt/usb/emmc-bundle-20261126
```

### 5.3 运行安装器

安装器必须以 root 在 HAOS 主机 shell（SSH 或串口）运行，并且系统必须
**从 SD 卡启动**。如果用的是 release 产物，先在 bundle 目录执行
`xz -dk haos-r69max-emmc.img.xz`：

```bash
cd /mnt/data/emmc-bundle-20261126
sha256sum -c SHA256SUMS
sh install-emmc-image.sh --confirm
```

若使用 U 盘，把第一行换成 `cd /mnt/usb/emmc-bundle-20261126`。

安装器会：

- 在 `/sys/class/block` 中查找唯一的 eMMC（`device/type=MMC`）。
- 要求根文件系统、`/mnt/boot`、`/mnt/data`、`/mnt/overlay` 全部位于 SD。
- 要求目标 eMMC 没有挂载点、没有 holder（先卸载、关闭 swap）。
- 校验 `SHA256SUMS`、512 字节逻辑扇区、目标容量、分区边界。
- 只写 p1 起始（扇区 32768）到 p8 结束的范围，**保留前 32768 扇区**。
- 写入后回读比较，复制 GPT 并随机化分区 GUID，最后校验保留区未变化。

看到 `Installation verified.` 即成功。若中途断电或写失败，重新运行不带
`--resume` 的命令完整重写；`--resume` 只用于“写入已完成、后续校验步骤被中断”
的场景，它会跳过 `dd` 直接校验现有内容。

完成后：

```bash
poweroff
```

拔掉 SD 卡和 U 盘，再上电，系统从 eMMC 启动。首次启动同样会自动扩展 data 分区。

## 六、首次启动与登录

### 6.1 串口

调试串口参数：**1500000 8N1**，TTL 电平（通常为 3.3V，以板子丝印/原理图为准），
信号为 `ttyS0`（UART0 M0）。
U-Boot 和内核都使用该波特率，上电即可看到 U-Boot 和内核日志。

### 6.2 网络与 Web

设备通过 DHCP 获取地址，主机名 `homeassistant`。首次启动完成后访问：

```text
http://homeassistant.local:8123
# 或 http://<设备IP>:8123
```

按向导创建 HA 账号。

### 6.3 SSH

镜像内置主机原生 OpenSSH（端口 22），出厂默认：

```text
用户名：root
密码：  1234
```


密码保存在 overlay（`/mnt/overlay/etc/haos-auth/`），重启和 A/B OTA 都不会
重置；只有整盘重装才会恢复出厂值。SSH 主机密钥在首次启动时生成并保存在
overlay，重刷系统后指纹变化属正常现象。

如需公钥登录，可在 U 盘 `CONFIG` 卷或 boot 分区 `CONFIG` 目录放置
`authorized_keys`，开机时由 `haos-config` 导入；空的 `authorized_keys`
只会撤销公钥，不会关闭密码登录。

> 若同时保留装有 HAOS 的 SD 卡和 eMMC，Supervisor 会通过 GPT 分区名发现
> 两份系统并报 `duplicate_os_installation`。装好 eMMC 后请拔掉 SD 卡。

## 七、A/B OTA 更新

### 7.1 签名密钥（重要）

首次编译时，`scripts/rauc.sh` 会在仓库根目录自动生成开发用自签名证书：

```text
key.pem    # 私钥，*.pem 已被 .gitignore 忽略
cert.pem   # 证书
```

该证书会被加入镜像的 `/etc/rauc/keyring.pem`。**请备份这两个文件**：换构建机
或删除后重新生成会得到不同的密钥，新构建的 OTA 包将无法被旧系统接受，
旧包也无法被新系统接受。同一批设备请始终使用同一对密钥签名。

### 7.2 安装 OTA 包

把与设备同源（同一签名密钥）的 `.raucb` 放到 data 分区，然后在 HAOS 主机执行：

```bash
rauc info /mnt/data/haos_rk3528-r69max-19.0.dev0.raucb
rauc install /mnt/data/haos_rk3528-r69max-19.0.dev0.raucb
reboot
```

RAUC 只写非当前槽（kernel + rootfs），不会改共享 FAT、proper、GPT、前 32768 扇区、overlay 和 data。重启后由 `haos-boot.scr` 按 `BOOT_ORDER` 选槽；
系统健康后 Supervisor 会自动 mark-good 并恢复该槽的尝试次数。

检查：

```bash
rauc status
cat /proc/cmdline
fw_printenv BOOT_ORDER BOOT_A_LEFT BOOT_B_LEFT
```

失败回退：当前槽内核/DTB 无法加载时会尝试另一槽；所有尝试耗尽后停在引导
环境，不会无限补满计数。

> 普通 OTA 包不包含引导程序。升级 proper U-Boot 需要走维护流程重新生成安装介质。
> **不要**安装官方其他机型的 HAOS OTA，也不要混用不同密钥签名的包。

## 八、已知问题与限制

1. **开发版**：版本号 `19.0.dev0`，使用自签名 OTA 证书和公开默认密码，
   不适合直接作为生产设备或暴露到公网。
2. **AV 模拟音频未通过**：HDMI 音频已实机确认；AV 通路软件层正常（PCM
   RUNNING、时钟/增益正确），但实机无声，疑似 AV 转接线针序不匹配，尚未定论。
3. **OpenVFD 关机慢**：停止服务约需 90 秒；验证时仅在 `/run` 临时设置 5 秒
   停止超时，未改持久配置。
4. **双介质告警**：SD 与 eMMC 都装 HAOS 时，Supervisor 报
   `duplicate_os_installation` / `multiple_data_disks`，属 UDisks 识别两份
   安装，不影响单介质启动；使用 eMMC 时请拔掉 SD。
5. **SSH 验收**：原生 sshd、密码/主机密钥持久化已通过配置和单元测试，
   但完整登录验收（错误密码、SFTP、重启/OTA 后指纹）在开发记录中仍列为待补测。
6. **故障恢复边界**：已验证内核/DTB 加载失败回退；内核 panic、用户态挂死、
   写盘过程掉电、watchdog 自动复位尚未完整验证。
7. **全新介质冷启动**：最新 SD 镜像的“首次烧录 + 冷启动”和最新 eMMC 包的
   “整盘覆盖安装 + 冷启动”仍需复测。
8. **GPT 条目数**：构建出的 SD 镜像默认是 128 项分区表；按 4.4 调整为
   32 项后更适配引导程序的内存限制，`sgdisk -v` 可能给出条目表大小警告。
9. **构建依赖本机文件**：U-Boot 源码包、dind 镜像 tar 不在仓库中，
   缺失会导致构建中止（见 2.4）。
10. **上游漂移**：补丁只保证在基线 `c7acf719b` 上干净应用；上游后续改动可能
    造成冲突。


## 九、参考与许可

- Home Assistant Operating System：<https://github.com/home-assistant/operating-system>
- HAOS 开发者文档：<https://contributors.home-assistant.io/os/operating-system/>
- Buildroot：<https://buildroot.org/>
- RAUC：<https://rauc.io/>
- U-Boot：<https://www.denx.de/wiki/U-Boot>
- OpenVFD：<https://github.com/Arthur-Liberman/linux_openvfd>
- AIC8800 驱动：<https://github.com/friendlyarm/aic8800>

本仓库的补丁基于 Home Assistant OS（Apache License 2.0）修改，补丁本身沿用
上游许可。U-Boot 源码包和硬件资料不在本仓库分发，
其版权归各自权利人所有。本项目与 Home Assistant / Open Home Foundation、
Rockchip 及设备厂商均无隶属关系。
