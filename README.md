# zteplus-plugin-modem-portal

ZTEPlus 插件：在面板里增加「光猫管理」入口，并临时让局域网设备可以直接访问**桥接光猫的管理后台**（默认 `192.168.10.1`），不用换网线或改电脑网卡。

> **状态：已归档（不再维护）。** 最终版本为 **v1.2.1**。由于 HG6145D 固件/管理服务本身的局限性，本仓库不再更新，也不再处理 issue/PR。建议改用直连方案：[`fyhbauyg/modem-superpass-panel`](https://github.com/fyhbauyg/modem-superpass-panel)。完整说明见 [`LIMITATIONS.md`](LIMITATIONS.md)。

## 功能

- ZTEPlus 侧栏新增「光猫管理」页面；
- 页面提供「打开光猫后台」按钮，跳转到 `http://192.168.10.1/`；
- 局域网里的电脑、手机可以直接访问 `http://192.168.10.1/`；
- 插件卡片「更多操作」新增「读取光猫超管密码」动作，适用于烽火 HG6145D / HG6145D1 移动版；
- 停止或卸载插件时自动撤销本次添加的地址、路由规则、邻居、SNAT 和防火墙放行，并恢复转发参数。

## 局限与归档

- 本插件只负责打通主路由到桥接光猫的临时网络通道，**不能修复光猫管理服务本身停止响应的问题**；
- v1.3.0 曾尝试加入 watchdog，但复核后确认会把光猫管理服务无响应误判为插件故障，已回退/删除，最终保留 v1.2.1；
- 兼容范围、平台依赖、清理风险和推荐替代方案见 [`LIMITATIONS.md`](LIMITATIONS.md)。

## 适用场景

- 光猫处于桥接模式，PPPoE 由主路由拨号；
- 光猫管理地址是 `192.168.10.1`，主路由 LAN 是另一个网段（例如 `192.168.0.0/24`）；
- 运行 ZTEPlus 2.4.x（RPKG v1）并支持自定义网络钩子的完整版主机；
- 已在 **ZTEPlus 2.4.0 + 问天 BE7200 Max（ZXSLC SR7420）** 上验证。

## 工作原理

1. 从 `/proc/net/pppoe` 找到真正承载 PPPoE 的 WAN 物理接口（测试机上是 `nbif0`，不是 `eth0`），也可用 `WAN_IF` 手动指定；
2. 在该接口临时添加 `LOCAL_IP/24`；
3. 为光猫管理地址添加永久邻居（不少光猫不回复广播 ARP，必须提供正确 MAC）；
4. 添加一条优先级更高的 `ip rule`：发往 `192.168.10.1` 的流量查主路由表；
5. 新建 `nat` 表 `ZTEPLUS_MODEM` 链做 SNAT，并对 `192.168.10.1/32` 添加 INPUT/FORWARD 放行；
6. 插件运行期间临时开启 IPv4 转发（`ip_forward`、`all.forwarding`、WAN 物理口 `forwarding`），停止时恢复原值。

> 关键点：部分中兴原厂固件只有 `br0/forwarding=1`，而 `ip_forward`、`all/forwarding`、WAN 物理口 `forwarding` 都是 0；不放行这三项时，路由器自身访问光猫可以成功（通过本地 output 路径），但局域网转发会被丢弃。FORWARD 放行规则也不应限定 `-i br0 -o <WAN>`，否则在桥接下可能匹配不到。

## 超管密码读取（可选动作）

适用于**烽火 HG6145D / HG6145D1 中国移动版**，流程：

1. GET `http://192.168.10.1/cgi-bin/telnetenable.cgi?telnetenable=1&key=<MAC12>` 开启临时 Telnet（`MAC12` 为 `MODEM_MAC` 去掉分隔符后的大写 12 位）；
2. Telnet 登录：用户名 `admin`，密码 `Fh@` + `MAC12` 后 6 位；
3. `load_cli factory` → `show admin_name` → `show admin_pwd`；
4. 读取完成后尝试用 `telnetenable=0&key=<MAC12>` 关闭临时 Telnet。

使用方式：ZTEPlus 插件中心 → `光猫管理入口` 卡片 →「更多操作」→「读取光猫超管密码」，执行结果会显示在卡片下方。

注意：

- 该流程专用于烽火 HG6145D / HG6145D1 移动版；**不适用于中兴 ZXHN F7610M** 等其他型号。
- 必须先正确填写 `MODEM_MAC`（它同时是 telnet 开启 key 与默认 telnet 口令的来源）。
- 动作输出会显示账号和当前超管密码；请勿截图或公开分享。插件不把密码写入磁盘或上传。
- 插件包带一个仅 `arm64` 的助手 `bin/modem-superpass`（Go 源码在 `helper/main.go`），用于实现 HTTP + Telnet 交互；因此插件 `arch` 为 `arm64`。

## 配置

首次安装后，ZTEPlus 会在插件配置目录生成 `modem.env`（也可在插件「配置」页面里编辑），字段如下：

| 变量 | 默认值 | 说明 |
|---|---|---|
| `MODEM_MAC` | 空（**必填**） | 光猫管理口的 MAC，例如 `aa:bb:cc:dd:ee:ff`；不填插件会拒绝启动 |
| `LOCAL_IP` | `192.168.10.2` | 临时加在主路由 WAN 接口上的地址（需与光猫 `192.168.10.1` 同网段） |
| `LAN_CIDR` | 空（自动） | 主路由 LAN 网段；留空时从 `br0` 的路由自动识别 |
| `WAN_IF` | 空（自动） | WAN 物理接口；留空时从 `/proc/net/pppoe` 的 Device 列读取 |

`MODEM_MAC` 获取方式：光猫底部标签、光猫管理页，或在和光猫直连的电脑上用 `arp -a` 查到管理地址对应的 MAC。

> 该插件固定针对光猫管理地址 `192.168.10.1`（`scripts/net_up.sh` 中的 `MODEM_IP` 及 `web/index.html` 的跳转链接）。如果你的光猫管理地址不同，请同步修改这两处。

## 构建

需要 Go 1.21+（用于编译 `helper/main.go` 的 linux/arm64 助手）：

```bash
./build.sh
# 等价于：
# (cd helper && GOOS=linux GOARCH=arm64 CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o ../bin/modem-superpass .)
# tar -czf modem-portal.rpkg manifest.json bin scripts web defaults
```

## 安装与使用

1. ZTEPlus 插件中心 →「导入本地插件」→ 选择 `.rpkg`；
2. 未签名本地包需要确认；插件声明了 `privileged: true`（要动接口、iptables 和 sysctl），需允许高权限；
3. 启动后按 README 配置 `MODEM_MAC` 并重启插件；
4. 打开 ZTEPlus 侧栏「光猫管理」即可看到入口页面，或直接访问 `http://192.168.10.1/`。

## 日志与排错

- 插件日志中的 `HTTP 192.168.10.1 OK` 是判断通道可用的直接依据；ICMP ping 可能被过滤，即使 `ping` 失败只要 HTTP 200 就正常；
- 如果日志出现 `MODEM_MAC is empty`，到插件配置里填写光猫 MAC 后重启插件；
- 如果日志出现 `HTTP ... FAILED`，重新查看 `ip rule`、`iptables -t nat -S`、`/proc/sys/net/ipv4/ip_forward` 与 WAN 物理口 `forwarding`；
- 停止插件后网络配置会自动还原，不需要手动清理。

## 安全说明

- 插件只在局域网内临时打通一个地址（`192.168.10.1/32`）的访问，没有外网监听、没有云端请求、不保存账号口令；
- 仓库中的 `defaults/modem.env` 默认 `MODEM_MAC` 为空，不包含真实设备 MAC；用户自己的配置只保存在路由器插件配置目录中；
- 插件以 root 运行并声明高权限，安装前请确认来源可信；停止或卸载即撤销所有改动。

## 许可

MIT License。详见 [`LICENSE`](LICENSE)。
