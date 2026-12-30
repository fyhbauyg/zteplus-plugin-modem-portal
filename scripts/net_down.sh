#!/bin/sh
# Remove everything net_up.sh created. Safe to run multiple times.
echo "[modem-portal] net_down begin"
R="${RPKG_RUNTIME_DIR:-/tmp}"
# Nothing was applied (for example net_up stopped because MODEM_MAC was empty).
if [ ! -f "$R/mp.state" ]; then
  echo "[modem-portal] no state; nothing to clean"
  exit 0
fi
# Use the state saved at net_up time, so cleanup still works even if the config changed.
. "$R/mp.state"
MODEM_IP="${MODEM_IP:-192.168.10.1}"
LOCAL_IP="${LOCAL_IP:-192.168.10.2}"
WAN="${WAN:-nbif0}"
LAN="${LAN:-192.168.0.0/24}"

iptables -D FORWARD -s "$MODEM_IP/32" -j ACCEPT 2>/dev/null || true
iptables -D FORWARD -d "$MODEM_IP/32" -j ACCEPT 2>/dev/null || true
iptables -D INPUT -i "$WAN" -s "$MODEM_IP/32" -j ACCEPT 2>/dev/null || true
ip rule del to "$MODEM_IP/32" lookup main pref 0 2>/dev/null || true
iptables -t nat -D POSTROUTING -j ZTEPLUS_MODEM 2>/dev/null || true
iptables -t nat -F ZTEPLUS_MODEM 2>/dev/null || true
iptables -t nat -X ZTEPLUS_MODEM 2>/dev/null || true
ip neigh del "$MODEM_IP" dev "$WAN" 2>/dev/null || true
ip addr del "$LOCAL_IP/24" dev "$WAN" 2>/dev/null || true

[ -f "$R/mp.ip_forward" ] && cat "$R/mp.ip_forward" > /proc/sys/net/ipv4/ip_forward 2>/dev/null || true
[ -f "$R/mp.all_forwarding" ] && cat "$R/mp.all_forwarding" > /proc/sys/net/ipv4/conf/all/forwarding 2>/dev/null || true
[ -f "$R/mp.wan_forwarding" ] && cat "$R/mp.wan_forwarding" > /proc/sys/net/ipv4/conf/$WAN/forwarding 2>/dev/null || true
rm -f "$R/mp.state" "$R/mp.ip_forward" "$R/mp.all_forwarding" "$R/mp.wan_forwarding" 2>/dev/null || true
echo "[modem-portal] net_down done"
