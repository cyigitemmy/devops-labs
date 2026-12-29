# Used by the author's tests of Chapters 2 to 4. It starts a disposable Ubuntu machine
# in which systemd, sudo and SSH really run. Needs Docker.
# machine <image>: starts it.   as <commands>: runs them as the learner, "ada".
labs=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd); vm=lab-machine; bad=0
machine() {
  docker rm -f "$vm" >/dev/null 2>&1
  # shellcheck disable=SC2086
  docker build -q -t "lab-test:${1#*:}" ${DOCKER_BUILD_ARGS:-} - >/dev/null <<D || exit 1
FROM $1
RUN apt-get update -q && apt-get install -y -q systemd systemd-sysv dbus sudo \
      curl python3 openssh-server procps nftables iproute2 file && ssh-keygen -A && \
    useradd -m -s /bin/bash -G sudo ada && \
    echo 'ada ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/ada
CMD ["/bin/bash", "-c", "mount --make-rshared /; exec /sbin/init"]
D
  # shellcheck disable=SC2086
  docker run -d --privileged --stop-signal SIGRTMIN+3 --name "$vm" \
    ${SYSTEMD_RUN_ARGS:-} -v "$labs:/labs:ro" "lab-test:${1#*:}" >/dev/null || exit 1
  ready; }
ready() { for _ in {1..30}; do
    docker exec "$vm" systemctl is-active -q multi-user.target 2>/dev/null && return 0
    sleep 1; done
  echo "WRONG the test machine did not start"; docker logs "$vm" | tail; exit 1; }
as() { docker exec "$vm" bash -c 'umask 022; exec su - ada -c "$1"' _ "$1"; }
root() { docker exec "$vm" bash -c "$1"; }
say() {  # say <expected> <got> <case> [details]
  if [ "$1" = "$2" ]; then echo "ok    $3: $2"
  else echo "WRONG $3: $2, expected $1"; echo "${4:-}"
       root 'systemctl --failed --no-pager; journalctl -n 15 --no-pager | cut -c1-160'
       bad=1; fi; }
score() { grep -oE 'Score [0-9]+' <<<"$1" | cut -d' ' -f2; }
