#!/usr/bin/env bash
# Laboratory 5.2: checks the improved images, the registry and the running
# application. It changes nothing.
# Usage: ./check.sh <username> [folder]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> [folder]}
dir=${2:-fees-desk}
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf 'SCH-%04d' $((number % 10000)))
score=0
cd "$dir" 2>/dev/null || { echo "No folder called $dir"; exit 2; }
docker compose config -q 2>/dev/null || {
  echo "No valid compose.yaml in $dir. Run: docker compose config"; exit 2; }

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
each() {  # each <function>: the function must succeed for all three services
  local s; for s in web api worker; do "$1" "$s" || return 1; done; }
image()       { echo "localhost:5000/fees-$1:1.1.0"; }
from_registry() {  # the right name, and not an older image of that name
  local id want name; id=$(docker compose ps -q "$1") && [ -n "$id" ] &&
  [ "$(docker inspect -f '{{.Config.Image}}' "$id")" = "$(image "$1")" ] &&
  want=$(docker image inspect -f '{{.Id}}' "$(image "$1")" 2>/dev/null) &&
  { [ "$(docker inspect -f '{{.Image}}' "$id")" = "$want" ] ||
    { # An ID can differ when the content does not, so ask Compose:
      # would "up -d" replace this container? A dry run changes nothing.
      name=$(docker inspect -f '{{.Name}}' "$id")
      ! grep -Eq "${name#/} +Recreate" <<<"$plan"; }; }; }
in_registry() {
  curl -s -m 5 "http://127.0.0.1:5000/v2/fees-$1/tags/list" |
    grep -q '"1.1.0"'; }
not_root() {
  local id; id=$(docker compose exec -T "$1" id -u 2>/dev/null) &&
  [ "$id" -gt 0 ]; }
runtime_only() {
  from_registry api && ! docker compose exec -T api sh -c \
    'command -v mvn || command -v javac' >/dev/null 2>&1; }
labelled() {
  [ "$(docker image inspect -f '{{index .Config.Labels "school.code"}}' \
    "$(image "$1")" 2>/dev/null)" = "$code" ]; }
no_password() {
  local secret text; secret=$(sed -n 's/^DB_PASSWORD=//p' .env)
  text=$(docker image inspect "$(image "$1")" 2>/dev/null &&
         docker history --no-trunc "$(image "$1")") || return 1
  [ -n "$secret" ] && [[ $text != *"$secret"* ]]; }

plan=$(docker compose up -d --dry-run 2>&1)
check 2 "the running services use version 1.1.0 images" each from_registry
check 2 "all three images are stored in your registry"  each in_registry
check 2 "web, api and worker do not run as root"        each not_root
check 2 "the api container has no build tools inside"   runtime_only
check 1 "the images carry your own label, $code"     each labelled
check 1 "the database password is not in any image"     each no_password

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
