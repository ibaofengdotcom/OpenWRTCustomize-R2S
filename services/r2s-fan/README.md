# NanoPi R2S 温控风扇

定制脚本将本目录复制到 OpenWrt 源码树的 `package/local/r2s-fan/`。标准 R2S 编译配置已选中此包，镜像打包时会自动启用服务。

在现有固件中手动部署时，将此目录下的三个运行文件按相同路径放到路由器，给 `/etc/init.d/r2s-fan` 和 `/usr/sbin/r2s-fan` 设置执行权限，然后运行：

```sh
/etc/init.d/r2s-fan enable
/etc/init.d/r2s-fan start
```

在 `/etc/config/r2s-fan` 里设置启动温度 `start_c` 和停转温度 `stop_c`。温度超过启动值时按 `duty_percent` 驱动风扇，低于停转值时将占空比设为零。两值之间维持当前状态。温度无法读取时使用 100% 占空比。修改配置后用 `/etc/init.d/r2s-fan restart` 重启服务。

服务按硬件地址查找已启用的 Rockchip PWM2 控制器。未导出通道时，会将通道 0 写入该控制器的 `export`，随后通过 `period`、`duty_cycle` 和 `polarity` 配置输出。默认极性为 `normal`，周期为 40000 ns。可用 `logread -e r2s-fan` 查看启停记录。
