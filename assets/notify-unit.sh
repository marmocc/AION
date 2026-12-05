#!/bin/sh
set -eu
unit="$1"
result=$(systemctl show -p Result --value "$unit")
inv=$(systemctl show -p InvocationID --value "$unit")

journalctl --sync

{
  echo "Unit: $unit"
  echo "Result: $result"
  echo
  if [ -n "$inv" ]; then
    journalctl _SYSTEMD_INVOCATION_ID="$inv" --no-pager -o cat
  else
    journalctl -u "$unit" -n 50 --no-pager -o cat
  fi
} | /etc/aion/notify.sh "[AION] $unit: $result"
