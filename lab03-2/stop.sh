#!/usr/bin/env bash
# Laboratory 3.2: removes everything that start.sh installed.
set -uo pipefail
for name in reception pharmacy results billing records xray; do
  sudo systemctl disable --now --quiet "clinic-$name" 2>/dev/null
  sudo rm -f "/etc/systemd/system/clinic-$name.service" "/etc/clinic/$name.env"
done
sudo systemctl daemon-reload
sudo nft delete table inet clinic 2>/dev/null
sudo rm -f /opt/clinic/clinic.py /etc/clinic/data.txt
sudo rmdir /opt/clinic /etc/clinic
# Remove our lines by copying, so that the file keeps its owner and permissions
grep -v '# clinic$' /etc/hosts | sudo tee /etc/hosts.clinic >/dev/null
sudo cp /etc/hosts.clinic /etc/hosts && sudo rm -f /etc/hosts.clinic
echo "The clinic is removed."
