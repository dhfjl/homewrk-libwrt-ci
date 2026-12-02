# LibWrt 25.12-nss 自动编译：Linksys HomeWRK

这是一个轻量的“配置仓库”：不把 LibWrt 源码放进仓库，GitHub Actions 在 Linux runner 上按锁定版本拉取源码、feeds 和下载包，然后编译 HomeWRK 固件。

目标：

- 设备：Linksys HomeWRK，`qualcommax/ipq807x`，SoC `ipq8174`；
- NSS：`kmod-qca-nss-drv`、`kmod-qca-nss-ecm`、NSS PPPoE；
- PPPoE：`ppp-mod-pppoe`、`luci-proto-ppp`；
- 服务：OpenClash、mihomo 运行依赖、udpxy；
- 产物：sysupgrade、factory UBI、initramfs 救援镜像以及校验和/构建信息。

## 文件结构

```text
.github/workflows/build-homewrk.yml  GitHub Actions 工作流
configs/homewrk-nss.config           固件配置 seed
configs/libwrt.commit                默认 LibWrt 源码 commit
configs/feeds.lock                   默认 feeds commit 锁
scripts/free-space.sh                runner 磁盘清理与检查
scripts/assert-config.sh             defconfig 后的硬断言
scripts/bundle-mihomo.sh             可选打包 arm64 mihomo core
scripts/collect.sh                   收集镜像、manifest、校验和、构建信息
```

## 怎么使用

### 1. 建 GitHub 仓库

建议建一个 **public repository**，且不要提交订阅地址、节点、密码、私钥或 Token。这个目录中的工作流使用 GitHub 内置的 `${{ secrets.GITHUB_TOKEN }}`；发布 Release 时只在发布 job 临时申请 `contents: write`，不需要个人 PAT。

把本目录中的文件放到仓库根目录。不要把 `.github/workflows/` 改成 `github/workflows/`，前者才会被 Actions 识别。

```sh
git init
git add .
git commit -m 'ci: build LibWrt HomeWRK NSS firmware'
git branch -M main
git remote add origin https://github.com/<账号>/<仓库>.git
git push -u origin main
```

### 2. 启动第一次编译

进入：

```text
Actions → Build LibWrt 25.12-nss for Linksys HomeWRK → Run workflow
```

第一次建议：

| 输入项 | 建议值 | 含义 |
|---|---:|---|
| `upstream_ref` | 留空 | 使用仓库内 `configs/libwrt.commit`，可复现 |
| `bundle_mihomo` | 开启 | 尝试把 arm64-compatible Mihomo 核心放入镜像；下载失败不会阻止固件主体编译 |
| `publish_release` | 关闭 | 先只生成 Actions Artifact，确认镜像后再发布 Release |

编译成功后，从该次 run 的 Artifact 下载并先验证 `SHA256SUMS`。完整首编可能需要较长时间，工作流上限是 350 分钟。

### 3. 三类镜像不要混用

| 文件 | 用途 | 注意 |
|---|---|---|
| `*-linksys_homewrk-squashfs-sysupgrade.bin` | 已运行 OpenWrt/ImmortalWrt 时从系统内升级 | HomeWRK 的常规升级文件；刷前备份配置并核对设备布局 |
| `*-linksys_homewrk-squashfs-factory.ubi` | U-Boot/串口等恢复路径 | 不是 LuCI 的 sysupgrade 文件，不要当 sysupgrade 刷 |
| `*-linksys_homewrk-initramfs-uImage.itb` | 临时内存启动/救援验证 | 不写 NAND；具体启动方式以 HomeWRK 的 bootloader 为准 |

镜像名必须包含 `linksys_homewrk`。不要使用 `linksys_mx`、MX4200/MX4300 的镜像，也不要用 `-F` 绕过校验。

Artifact 还包含：

```text
SHA256SUMS
BUILD-INFO.txt
build.config
*.manifest
*.buildinfo
```

`BUILD-INFO.txt` 会记录 LibWrt commit、每个 feed 的 commit，以及可直接复制回 `configs/feeds.lock` 的锁定片段。

### 4. 版本与自动编译策略

工作流有三种模式：

| 触发方式 | LibWrt | feeds | 目的 |
|---|---|---|---|
| push 到 main | `configs/libwrt.commit` | `configs/feeds.lock` | 配置变更后的可复现构建 |
| 手动运行 | `upstream_ref` 非空时用指定 ref，否则用 `configs/libwrt.commit` | 锁定 feeds | 测试新 commit 或复现旧版本 |
| 每周定时 | `25.12-nss` 分支当前头 | 上游 `feeds.conf.default` | 漂移预警，不直接拿来刷路由器 |

要升级默认版本：

1. 先手动把 `upstream_ref` 填入要测试的 commit/tag；
2. 编译通过并验证 Artifact；
3. 把 `BUILD-INFO.txt` 中的 LibWrt commit 写入 `configs/libwrt.commit`；
4. 把同一文件最后的 `src-git ...^<commit>` 片段更新到 `configs/feeds.lock`；
5. 提交并推送。

不要只写 `25.12-nss` 就认为可复现；分支头会变化。

### 5. 发布 GitHub Release

确认 Artifact 可下载、三类镜像存在、SHA-256 校验通过后，再从 `main` 手动运行并开启 `publish_release`。发布 job 会重新下载并校验 Artifact，然后发布三类镜像、`SHA256SUMS` 和 `BUILD-INFO.txt`。如果 build job 没有成功，release job 不会运行。

## 已编入的配置

`configs/homewrk-nss.config` 不是最终 `.config`，而是 seed；工作流会先安装 feeds，再运行 `make defconfig`，随后用 `scripts/assert-config.sh` 硬断言实际生效配置。断言覆盖：

- HomeWRK target/device；
- NSS driver、ECM、PPPoE 和 PPPoE kernel module；
- `CONFIG_NSS_MEM_PROFILE_HIGH`、`CONFIG_NSS_DRV_PPPOE_ENABLE`；
- OpenClash、tun、nft tproxy、inet-diag；
- udpxy 与 LuCI udpxy。

`udpxy` 只负责本机“组播源接口 → LAN HTTP”的中继，因此默认没有加入 `igmpproxy`。只有确实需要客户端原生跨网段组播时，才另加 `CONFIG_PACKAGE_igmpproxy=y` 并做 IPTV 端到端测试。

镜像还包含简体中文界面（base、firewall、udpxy、ttyd；OpenClash 自带中文词条）和 `nano`、`ttyd` 这两项排障工具。25.12 使用 apk 包管理器，因此安装额外软件包时用 `apk add`，不要再照抄 opkg 命令。OpenClash 的订阅、规则、节点和凭据不会由这个仓库迁移，也不要提交到公开仓库。

三个可选增强，已全部打开：

| 项 | 作用 | 关掉的后果 |
|---|---|---|
| `luci-app-ttyd`（含 `ttyd`） | LuCI 里的网页终端，排障不用另开 SSH | 只能 SSH 进路由器 |
| `iptables-nft` | 在 nftables 上提供 `iptables` 命令，OpenClash 的 REDIRECT/旧脚本模式要用 | TProxy 和 TUN 不受影响，只有 REDIRECT 模式会失败 |
| `bundle_mihomo`（工作流输入） | 构建时把 arm64 版 Mihomo 核心放进 `files/etc/openclash/core/clash_meta` | 首次开机要在 OpenClash 里联网下载核心 |

## 磁盘与失败排查

标准 GitHub runner 的磁盘空间对 OpenWrt 全量交叉编译偏紧。`free-space.sh` 会删除 runner 上的可重建大目录、清理 apt/Docker，并在空间极低时停止；空间只是“偏紧”时会发出警告，真正的 `ENOSPC` 仍会使构建失败。工作流缓存 `openwrt/dl`，后续重跑通常会比首编快。

| 现象 | 处理 |
|---|---|
| `Configuration assertion failed` | 检查 feeds commit、包名和 `.config`；不要删除断言后继续编译 |
| `No space left on device` | 保存 `BUILD-INFO.txt` 和 build log；换更大 runner/自托管 runner，或减少配置；不要只重复刷同一 job |
| `No HomeWRK images` | 检查 `target/linux/qualcommax/image/ipq807x.mk` 是否仍有 `Device/linksys_homewrk` |
| OpenClash 页面有但没有 core | 查看 `.bundled-source`；若未打包，首次启动后从 LuCI 下载 mihomo core |
| 构建超时 | 先保留 commit/feeds 锁定信息；重跑利用 `dl` cache，仍超时则降低配置或使用更大 runner |
| Release 没生成 | 只有从 `main` 手动运行且开启 `publish_release` 才会发布；build job 也必须成功 |

## 验证边界

已在本机 Linux 虚拟机中完成实际预检：安装构建依赖、拉取 LibWrt 锁定 commit、更新/安装 7 个 feeds、执行 `make defconfig`，并通过目标/NSS/OpenClash/udpxy 断言；还测试了三种镜像的收集与 SHA-256 生成。

尚未在真实 GitHub Actions runner 上完成全量交叉编译，也没有刷写你的 HomeWRK。Actions 绿灯只证明该源码/feeds 快照生成了对应产物；PPPoE、OpenClash、udpxy、IPTV 和刷写安全仍需在设备上单独验收。

## 参考

- [LibWrt](https://github.com/LiBwrt/LibWrt)
- [GitHub Actions workflow syntax](https://docs.github.com/en/actions/using-workflows/workflow-syntax-for-github-actions)
- [actions/checkout](https://github.com/actions/checkout)
- [actions/upload-artifact](https://github.com/actions/upload-artifact)
- [actions/download-artifact](https://github.com/actions/download-artifact)
- [OpenClash](https://github.com/vernesong/OpenClash)
