# A container that behaves like a small server: systemd, SSH, sudo, Python.
# It is for practice only. A normal container has one program (Section 8.2).
FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends \
      systemd systemd-sysv dbus openssh-server sudo python3 python3-apt curl \
 && rm -f /etc/ssh/ssh_host_* \
 && useradd -m -s /bin/bash deploy \
 && echo 'deploy ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/deploy \
 && systemctl mask systemd-udevd systemd-resolved console-getty systemd-logind
STOPSIGNAL SIGRTMIN+3
# systemd hands secrets to a service through a mount, so mounts must be shared.
CMD ["/bin/sh", "-c", "mount --make-rshared / && exec /sbin/init"]
