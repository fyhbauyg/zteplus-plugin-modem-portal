# 验证记录（去敏）

## 环境

- 路由器：中兴问天 BE7200 Max（ZXSLC SR7420）
- 宿主：ZTEPlus 2.4.0（RPKG v1）
- 接入：光猫桥接，主路由 PPPoE 拨号；CPU 视角下 PPPoE 底层口为 `nbif0`
- 管理地址：光猫 `<MODEM_IP>`，主路由 LAN `<LAN_CIDR>`

## 验证项

1. 插件安装后显示运行中，侧栏「光猫管理」入口可打开；
2. 局域网电脑访问 `http://<MODEM_IP>/` 返回 HTTP 200；
3. 访问 `http://<MODEM_IP>/html/login_CM.html` 返回 HTTP 200；
4. 外网方向仍可访问（UDP 53 连通性测试通过），PPPoE 上网未受影响；
5. 「读取光猫超管密码」动作（同一套 Go 助手代码先在 Windows 上对同一台 HG6145D 实测）：`telnetenable.cgi` 返回 HTTP 200，Telnet 登录并执行 `load_cli factory` / `show admin_name` / `show admin_pwd` 成功读回超管账号与密码（值不在本仓库记录），随后 `telnetenable=0` 请求返回 HTTP 200。

## 关键经验

- 只在 WAN 接口添加地址、静态邻居、SNAT 与放行规则时，路由器自身访问光猫可以成功，但局域网转发仍被丢包；
- 根因是内核转发参数只有 `br0/forwarding=1`，而 `ip_forward`、`all/forwarding`、`nbif0/forwarding` 为 0；插件运行期间需临时全部置 1，并在停止时恢复原值；
- FORWARD 放行规则不能限定 `-i br0 -o <WAN>`，否则在桥接路径下匹配不到；仅按源/目的 `<MODEM_IP>/32` 放行即可。
- 插件日志里的 `ping` 超时不一定代表不可用（ICMP 可能被过滤），以 HTTP 200 与页面可打开为准。

> 本文档不含真实 MAC、账号、密码、设备序列号或本机路径。
