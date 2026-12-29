#!/usr/bin/env bash
# Model answer to Laboratory 7.2, Part 1: installs Nexus as a service.
# Run it in an empty folder, with an Internet connection.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
version=3.99.3-02
file=nexus-$version-linux-x86_64.tar.gz
curl -fsSLO "https://download.sonatype.com/nexus/3/$file"
curl -fsSLO "https://download.sonatype.com/nexus/3/$file.sha256"
echo "$(tr -d ' \r\n' < "$file.sha256" | cut -c1-64)  $file" | sha256sum -c

sudo useradd --system --create-home --home-dir /var/lib/nexus --shell /bin/bash nexus
sudo mkdir -p /opt/sonatype
sudo tar xzf "$file" -C /opt/sonatype
sudo ln -s "/opt/sonatype/nexus-$version" /opt/sonatype/nexus
sudo sed -i -E -e 's/^-Xm([sx]).*/-Xm\11200m/' \
  -e 's/^-XX:MaxDirectMemorySize=.*/-XX:MaxDirectMemorySize=1g/' \
  /opt/sonatype/nexus/bin/nexus.vmoptions
sudo mkdir -p /opt/sonatype/sonatype-work/nexus3/etc
printf 'application-host=127.0.0.1\napplication-port=8081\n' |
  sudo tee /opt/sonatype/sonatype-work/nexus3/etc/nexus.properties > /dev/null
sudo chown -R nexus:nexus /opt/sonatype/sonatype-work
sudo cp "$here/nexus.service" /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now nexus
