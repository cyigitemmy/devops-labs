# Used by deploy.sh and rollback.sh.
# shellcheck shell=bash disable=SC1091,SC2034
export PROD=${PROD:-/srv/fees-desk} COMPOSE_PROGRESS=quiet
cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1
[ -r "$PROD/.env" ] || { echo "There is no production in $PROD."; exit 1; }
set -a; . "$PROD/.env"; set +a      # the passwords stay on the server

exec 9>"$PROD/lock"                 # only one deployment at a time
flock -n 9 || { echo "Another deployment is running."; exit 1; }

umask 007                           # you and Jenkins share these files
live=$(cat "$PROD/live" 2>/dev/null || true)    # blue, green or nothing
[ "$live" = blue ] && other=green || other=blue

base() { docker compose -f base.yaml "$@"; }
note() { echo "$(date '+%F %T')  $*" | tee -a "$PROD/history.txt"; }

share() {  # share <percent>: this much of the traffic goes to the other colour
  local rule="* $live;"
  [ "$1" = 0 ]   || rule="$1% $other; * $live;"
  [ "$1" = 100 ] && rule="* $other;"
  cat > "$PROD/balancer/new" <<CONF
log_format deploy '\$colour \$status';
split_clients \$request_id \$colour { $rule }
server {
  listen 80;
  access_log /var/log/nginx/access.log deploy;
  location / {
    resolver 127.0.0.11 valid=5s;
    proxy_pass http://web-\$colour:8080;
  }
}
CONF
  mv "$PROD/balancer/new" "$PROD/balancer/default.conf"
  base exec -T balancer sh -c 'nginx -tq && kill -HUP 1'   # test it, then use it
  sleep 1                           # the last requests of the old rule
}
