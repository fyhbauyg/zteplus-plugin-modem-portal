#!/bin/sh
# Read the super-admin account from a FiberHome HG6145D/HG6145D1 (China Mobile) modem.
# The heavy lifting (HTTP telnetenable.cgi + telnet session) is done by the bundled helper.
echo "===== 光猫超管密码 ====="
CFG="${RPKG_CONFIG_DIR:-/tmp}/modem.env"
[ -f "$CFG" ] && . "$CFG"

if [ -z "${MODEM_MAC:-}" ]; then
  echo "MODEM_MAC 未配置：请先在插件「配置」的 modem.env 中填写光猫 MAC。"
  exit 2
fi

HELPER="${RPKG_PKG_DIR:-}/bin/modem-superpass"
[ -f "$HELPER" ] && chmod 755 "$HELPER" 2>/dev/null || true
if [ ! -x "$HELPER" ]; then
  echo "未找到 $HELPER（需要 arm64 构建的插件包）。"
  exit 3
fi

"$HELPER" -ip 192.168.10.1 -mac "$MODEM_MAC"
