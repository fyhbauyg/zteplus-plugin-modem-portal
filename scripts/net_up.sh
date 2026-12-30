#!/bin/sh
# Temporarily connect the LAN to the bridged optical modem's management interface.
# Everything created here is removed again by net_down.sh.
echo "[modem-portal] net_up begin (v1.1.0)"

CFG="${RPKG_CONFIG_DIR:-/tmp}/modem.env"
[ -f "$CFG" ] && . "$CFG"

MODEM_IP=192.168.10.1
LOCAL_IP="${LOCAL_IP:-192.168.10.2}"
WAN="${WAN_IF:-}"
[ -n "$WAN" ] || WAN="$(awk 'NR==2{print $3}' /proc/net/pppoe 2>/dev/null | /bin/busybox tr -d '\r')"
[ -n "$WAN" ] || WAN=nbif0
LAN="${LAN_CIDR:-}"
[ -n "$LAN" ] || LAN="$(ip -4 route show dev br0 2>/dev/null | awk '{print $1; exit}')"
[ -n "$LAN" ] || LAN=192.168.0.0/24
R="${RPKG_RUNTIME_DIR:-/tmp}"

if [ -z "${MODEM_MAC:-}" ]; then
  echo "[modem-portal] MODEM_MAC is empty. Edit modem.env in the plugin configuration and restart."
  exit 0
fi

printf 'MODEM_IP=%s\nLOCAL_IP=%s\nWAN=%s\nLAN=%s\n' "$MODEM_IP" "$LOCAL_IP" "$WAN" "$LAN" > "$R/mp.state" 2>/dev/null || true
echo "[modem-portal] modem=$MODEM_IP local=$LOCAL_IP wan=$WAN lan=$LAN"

# Enable IPv4 forwarding for this path, remembering the original values.
[ -f "$R/mp.ip_forward" ] || cat /proc/sys/net/ipv4/ip_forward > "$R/mp.ip_forward" 2>/dev/null || true
[ -f "$R/mp.all_forwarding" ] || cat /proc/sys/net/ipv4/conf/all/forwarding > "$R/mp.all_forwarding" 2>/dev/null || true
[ -f "$R/mp.wan_forwarding" ] || cat /proc/sys/net/ipv4/conf/$WAN/forwarding > "$R/mp.wan_forwarding" 2>/dev/null || true
echo 1 > /proc/sys/net/ipv4/ip_forward 2>/dev/null || true
echo 1 > /proc/sys/net/ipv4/conf/all/forwarding 2>/dev/null || true
echo 1 > /proc/sys/net/ipv4/conf/$WAN/forwarding 2>/dev/null || true

# 1. Alias the WAN interface into the modem's management subnet.
ip -4 addr show dev "$WAN" | grep -Fq "$LOCAL_IP/24" || ip addr add "$LOCAL_IP/24" dev "$WAN"
# 2. Modems often ignore broadcast ARP; install a permanent neighbor entry.
ip neigh replace "$MODEM_IP" lladdr "$MODEM_MAC" nud permanent dev "$WAN"

# 3. SNAT LAN traffic to the modem so replies return through this router.
iptables -t nat -N ZTEPLUS_MODEM 2>/dev/null || true
iptables -t nat -F ZTEPLUS_MODEM 2>/dev/null || true
iptables -t nat -A ZTEPLUS_MODEM -s "$LAN" -d "$MODEM_IP/32" -o "$WAN" -j SNAT --to-source "$LOCAL_IP"
iptables -t nat -C POSTROUTING -j ZTEPLUS_MODEM 2>/dev/null || iptables -t nat -I POSTROUTING -j ZTEPLUS_MODEM

# 4. Force this destination to use the main routing table instead of the stock LAN table.
ip rule del to "$MODEM_IP/32" lookup main pref 0 2>/dev/null || true
ip rule add to "$MODEM_IP/32" lookup main pref 0

# 5. Allow the modem-management path through the stock firewall.
iptables -C INPUT -i "$WAN" -s "$MODEM_IP/32" -j ACCEPT 2>/dev/null || iptables -I INPUT -i "$WAN" -s "$MODEM_IP/32" -j ACCEPT
iptables -C FORWARD -s "$MODEM_IP/32" -j ACCEPT 2>/dev/null || iptables -I FORWARD -s "$MODEM_IP/32" -j ACCEPT
iptables -C FORWARD -d "$MODEM_IP/32" -j ACCEPT 2>/dev/null || iptables -I FORWARD -d "$MODEM_IP/32" -j ACCEPT

# 6. Report HTTP reachability in the plugin log.
if /bin/busybox wget -q -T 3 -O /dev/null "http://$MODEM_IP/" >/dev/null 2>&1; then
  echo "[modem-portal] HTTP $MODEM_IP OK"
else
  echo "[modem-portal] HTTP $MODEM_IP FAILED"
fi
echo "[modem-portal] net_up done (v1.1.0)"
