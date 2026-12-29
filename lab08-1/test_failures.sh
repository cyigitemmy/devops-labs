#!/usr/bin/env bash
# Author's test: stops parts of Fees Desk and proves that no payment is lost,
# repeated or left without a receipt. Needs Docker and a free port 8080.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); bad=0; t=$(mktemp -d); cd "$t"; url=http://127.0.0.1:8080
"$here/start.sh" ada-dev >/dev/null; cp -r "$here"/solution/* fees-desk/; cd fees-desk
dc() { docker compose "$@" >"$t/compose.log" 2>&1; }
details() { tail -n 25 "$t/compose.log"; docker compose ps -a --format '{{.Service}}: {{.Status}}'; docker compose logs --no-color --tail 8; }
pay() { curl -s -m 20 -o /dev/null -w '%{http_code}' --data-urlencode "student=$1" --data-urlencode "amount=$2" "$url/payments"; }
is() {  # is <expected> <actual> <case>
  if [ "$1" = "$2" ]; then echo "ok    $3"; else echo "WRONG $3: got $2, expected $1"; details 2>&1; bad=1; fi; }
receipts() { curl -s "$url" | grep -cE "<td>$1</td><td>[0-9]+</td><td>RCT-[0-9]{6}</td>"; }
until_one() { local i; for i in $(seq 40); do [ "$(receipts "$1")" = 1 ] && break; sleep 1; done; receipts "$1"; }
dc up -d --build || { echo "WRONG Fees Desk did not start"; details 2>&1; docker compose down -v >/dev/null 2>&1; exit 1; }
for i in $(seq 30); do curl -sf -o /dev/null "$url" && break; sleep 1; done
is 303 "$(pay "Adébáyọ̀ Ọláolúwa" 5000)" "a name with tone marks is accepted"
is 400 "$(pay "Test" -5)" "a negative amount is refused with a clear message"
is 400 "$(pay "<b>" 5)" "a name with markup is refused"
dc stop queue
is 303 "$(pay "Queue Down" 7000)" "a payment is accepted while the queue is down"
sleep 4; dc start queue
is 1 "$(until_one "Queue Down")" "it gets exactly one receipt when the queue returns"
dc stop worker; pay "Message Lost" 100 >/dev/null; dc exec -T queue redis-cli del receipts; dc start worker
is 1 "$(until_one "Message Lost")" "a payment whose message was lost still gets a receipt"
docker compose down -v >/dev/null 2>&1
exit $bad
