#!/bin/sh
# The service only keeps the plugin alive; network setup is done in network.net_up / net_down hooks.
echo "[modem-portal] service started (uid=$(id -u))"
trap 'echo "[modem-portal] service stopping"; exit 0' TERM INT
while :; do
  sleep 3600
done
