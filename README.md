# OpenWRTCustomize

NanoPi R2S 的本地定制仓库，与 OpenWrt 源码树分开。需要 Ubuntu、Bash、Git 和 Python 3.9+，无额外 Python 依赖。默认预检，不改源码；只有加上 --apply 才会写入目标源码树。

## 使用方式

在 OpenWrt 源码目录完成 feeds update/install 后、下载或编译前，从任意目录调用：

    ~/OpenWRTCustomize/customize.sh
    ~/OpenWRTCustomize/customize.sh --apply

默认目标是 ~/openwrt。也支持指定其他源码树：

    OPENWRT_DIR=/path/to/openwrt ~/OpenWRTCustomize/customize.sh --apply

## 定制内容

| 项目 | 来源及效果 |
|---|---|
| 默认 LAN 回退地址 | 重放原源码中的已核对改动：仅将 fallback 从 192.168.1.1 改为 10.9.52.1；显式指定的 LAN 地址不受影响 |
| OpenVPN | 全新系统创建 `myvpn` 时写入 `duplicate_cn=1`，下发内网路由 `10.9.52.0/24` 和 DNS `10.9.52.1`。保留配置升级时，仅在已有 `myvpn` 缺少 `duplicate_cn` 时补为 `1`，保留显式设置的值及原有路由和 DNS。 |
| UPnP | 防火墙编译选项变化时重编 `luci-app-upnp`，使包依赖跟随原有规则。fw4 使用 `miniupnpd-nftables`，fw3 使用 `miniupnpd-iptables`。 |
| 温控风扇 | 将 `services/r2s-fan` 安装为 R2S 专用软件包。随固件安装时会启用开机启动，温度超过 55°C 时开启，低于 45°C 时停转。 |
| NFT-QoS LuCI | 安装现有本地包至 package/local/luci-app-nft-qos；包沿用标明的 Apache-2.0 许可及原版权信息。若 feeds 已重新提供同名包，预检会停止 |

manifest.json 记录本次核对的源码和 feeds 提交、受控文件的应用前后 SHA-256。如果源码已应用第一版 OpenVPN 补丁，脚本会从该版本接着更新。脚本先预检全部项目，不覆盖不认识的文件和包，不修改 Git 索引。更新 feeds 后如果受控文件发生变化，先审阅差异并更新补丁及摘要，不要强行套用。不要与 feeds 更新或编译同时运行。

## .config 独立维护

脚本不读写 .config，也不会更新 feeds、下载依赖、运行 make 或刷机。由你在 OpenWrt 源码目录单独管理编译选项：

1. 从已有的完整 .config 导出精简配置；下面使用仓库路径作为示例，是否提交该文件由你审核决定：

       ./scripts/diffconfig.sh > ~/OpenWRTCustomize/nanopi-r2s.diffconfig

2. 在新的源码树先安装 feeds、应用定制，再把精简配置放入源码根目录，新工作树没有既有 .config 时：

       cp -n ~/OpenWRTCustomize/nanopi-r2s.diffconfig .config
       make defconfig

   仓库内的 `nanopi-r2s.diffconfig` 已选中 `r2s-fan`。沿用已有 `.config` 时，在 `make menuconfig` 中选中 `Utilities → r2s-fan`，或加入 `CONFIG_PACKAGE_r2s-fan=y` 后运行 `make defconfig`。

   若已经存在 .config，先核对和备份，按需手动替换。根分区 256 MiB、SquashFS、fw3 或 fw4 的选择及功能包选择仍由编译配置决定，本仓库未自动导出配置，也不假定运行脚本就会启用这些选项。

不要提交证书、私钥、VPN 配置、密码或订阅链接。LAN 地址是本机现有构建的指定默认值，向外分享前应自行审阅。

## 验证

从本仓库执行：

    ./tests/smoke.sh
    OPENWRT_DIR=/path/to/matching/checkout ./tests/smoke.sh

测试从指定源码及 LuCI feed 的 Git HEAD 提取受补丁影响的原始文件，在临时目录验证默认路径和环境变量、只预检、实际应用、重复应用、上游和包冲突、.config 不变及 shell 语法。不会编译或修改指定源码树。不包含对固件打包或真实设备启动的验证。

如需验证首次启动和保留配置升级，可用 Ubuntu 上可运行的 UCI 命令执行 `UCI_BIN=/path/to/uci ./tests/smoke.sh`。测试会在临时配置目录中运行打过补丁的初始化脚本。
