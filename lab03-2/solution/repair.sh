#!/usr/bin/env bash
# Model answer to Laboratory 3.2.
set -euo pipefail
# reception: refused, because nothing was running
sudo systemctl enable --now clinic-reception
# pharmacy: refused, because it listened on 8120
sudo sed -i 's/^PORT=.*/PORT=8102/' /etc/clinic/pharmacy.env
sudo systemctl restart clinic-pharmacy
# results: listened only on 127.0.0.1
sudo sed -i 's/^ADDRESS=.*/ADDRESS=0.0.0.0/' /etc/clinic/results.env
sudo systemctl restart clinic-results
# billing: timed out, because its name led to the wrong address
sed 's/^192\.0\.2\.10 billing/127.0.0.1 billing/' /etc/hosts > /tmp/hosts.new
sudo cp /tmp/hosts.new /etc/hosts
# records: timed out, because a firewall rule dropped the packets
sudo nft delete table inet clinic
# xray: answered with an error, because of a wrong file name
sudo sed -i 's/date\.txt/data.txt/' /etc/clinic/xray.env
sudo systemctl restart clinic-xray
