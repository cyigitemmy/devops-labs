#!/usr/bin/env bash
# Laboratory 3.2: installs six small services on this machine. Each has one fault.
# It adds files to /opt/clinic, /etc/clinic and /etc/systemd/system, six names to
# /etc/hosts and one firewall table. stop.sh removes all of them.
# Usage: ./start.sh <username>
set -euo pipefail
user=${1:?Usage: ./start.sh <username>}
here=$(cd "$(dirname "$0")" && pwd)
[ -e /etc/clinic ] && { echo "The clinic is already installed. Run stop.sh first."; exit 1; }
command -v nft >/dev/null || sudo apt-get install -y nftables
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf 'CLN-%04d' $((number % 10000)))

sudo install -d /opt/clinic /etc/clinic
sudo install -m 644 "$here/clinic.py" /opt/clinic/
echo "open" | sudo tee /etc/clinic/data.txt >/dev/null

add() {  # add <name> <port> <address> <data file> <address in /etc/hosts>
  printf 'NAME=%s\nCODE=%s\nPORT=%s\nADDRESS=%s\nDATA=%s\n' "$1" "$code" "$2" "$3" "$4" |
    sudo tee "/etc/clinic/$1.env" >/dev/null
  sudo tee "/etc/systemd/system/clinic-$1.service" >/dev/null <<U
[Unit]
Description=Clinic: $1

[Service]
Type=exec
DynamicUser=yes
EnvironmentFile=/etc/clinic/$1.env
ExecStart=/usr/bin/python3 /opt/clinic/clinic.py
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
U
  echo "$5 $1.clinic.test # clinic" | sudo tee -a /etc/hosts >/dev/null
}
data=/etc/clinic/data.txt
add reception 8101 127.0.0.1 "$data" 127.0.0.1
add pharmacy  8120 127.0.0.1 "$data" 127.0.0.1
add results   8103 127.0.0.1 "$data" 127.0.0.1
add billing   8104 127.0.0.1 "$data" 192.0.2.10
add records   8105 127.0.0.1 "$data" 127.0.0.1
add xray      8106 127.0.0.1 /etc/clinic/date.txt 127.0.0.1

sudo systemctl daemon-reload
for name in pharmacy results billing records xray; do
  sudo systemctl enable --now --quiet "clinic-$name"
done
sudo nft add table inet clinic
sudo nft 'add chain inet clinic input { type filter hook input priority 0; }'
sudo nft add rule inet clinic input tcp dport 8105 drop
echo "Six services are installed. None of them works as it should."
