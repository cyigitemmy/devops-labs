#!/usr/bin/env bash
# Laboratory 20.2: breaks one thing in your platform, by chance, and does not say what.
# Do not read this file before you have repaired at least three.
# Run it in the folder master. Usage: ./surprise.sh start | done
set -uo pipefail
labs=$(cd "$(dirname "$0")/.." && pwd); keys=${GITOPS_KEYS:-$HOME/.gitops-lab}
k() { kubectl --context kind-devops -n fees "$@"; }
sql() { k exec db-0 -- env PGOPTIONS="-c statement_timeout=5s" psql -U fees -d fees -Atc "$1" 2>/dev/null; }
web() { curl --noproxy '*' -s -m 8 "$@"; }
[ -d surprises ] || { echo "Run this in the folder master."; exit 1; }
open=$(grep -L '^end' surprises/*.toml 2>/dev/null | head -1)
user=$(git -C company/gitops config user.name) || exit 1

break_it() {
  case $1 in
    a) k exec db-0 -- sh -c "nohup psql -U fees -d fees -c 'BEGIN; LOCK TABLE payments; SELECT pg_sleep(86400)' >/dev/null 2>&1 &" ;;
    b) docker stop "$(k get pod db-0 -o jsonpath='{.spec.nodeName}')" ;;
    c) (t=$(mktemp -d); git -c credential.helper="store --file $keys/git" clone -q "http://gitea:3000/$user/fees-prod.git" "$t/x"; cd "$t/x" || exit
        sed -i 's/API_HOST: api/API_HOST: fees-api/' values/web.yaml; git add -A
        git -c user.name=bayo -c user.email=bayo@example.com commit -qm "Clearer names"
        git -c credential.helper="store --file $keys/git" push -q origin HEAD:main; rm -rf "$t") ;;
    d) sql "DROP TABLE payments" ;;
    e) k create secret generic fees-db --from-literal=DB_PASSWORD="$(openssl rand -hex 12)" --dry-run=client -o yaml | k apply -f -
       k delete pod -l 'app in (api, worker, db-pool)' --wait=false ;;
    f) k create quota housekeeping --hard=pods=1; k delete pod -l app=web --wait=false ;;
  esac >/dev/null 2>&1; }

healthy() {  # what a user and an operator would look at. It says only what is wrong
  local n; ok=yes; no() { echo "Not yet: $1"; ok=no; }
  kubectl --context kind-devops get nodes --no-headers | grep -v " Ready " >/dev/null && no "a node is not ready"
  [ "$(web -o /dev/null -w '%{http_code}' http://127.0.0.1:8000/)" = 200 ] || no "the page does not open"
  n=$(web -o /dev/null -w '%{http_code}' -d "student=Surprise Test&amount=1000" http://127.0.0.1:8000/payments)
  [[ $n == [23]* ]] || no "nobody can pay (HTTP $n)"
  for _ in {1..20}; do n=$(sql 'SELECT count(*) FROM payments WHERE receipt IS NULL'); [[ ${n:-0} == 0 ]] && break; sleep 3; done
  [ "${n:-none}" = 0 ] || no "there are payments without a receipt, or nobody can count them"
  n=$(sql 'SELECT count(*) FROM payments'); [ "${n:-0}" -ge "$1" ] || no "there were $1 payments, and now ${n:-nobody can count them}"
  kubectl --context kind-devops -n argocd get applications --no-headers | grep -v "Synced *Healthy" | awk '{print $1}' | xargs | grep . | sed 's/^/Not yet: Argo CD is not content with /' && ok=no
  [ $ok = yes ]; }

case ${1:-} in
  start)
    [ -z "$open" ] || { echo "One surprise is still open. When all is well: surprise.sh done"; exit 1; }
    healthy 0 || { echo "First the platform must be well."; exit 1; }
    newest=$(cd company/gitops && "$labs/lab19-2/store.sh" list 2>/dev/null | grep -c "fees.dump")
    [ "$newest" -ge 1 ] || { echo "There is no backup yet. Wait for the first one."; exit 1; }
    used=$(sed -n 's/^kind = "\(.*\)"/\1/p' surprises/*.toml 2>/dev/null | xargs -rn1 sh -c 'echo "$0" | base64 -d | cut -c1')
    kind=${KIND:-$(for x in a b c d e f; do grep -qx $x <<<"$used" || echo $x; done | shuf -n1)}
    [ -n "$kind" ] || { echo "You have repaired all of them. There is nothing left to break."; exit; }
    if [ "$kind" = d ]; then   # nothing may be lost that you cannot bring back
      k create job "before-$(date +%s)" --from=cronjob/backup >/dev/null; k wait --for=condition=Complete job -l batch.kubernetes.io/job-name --timeout=120s >/dev/null 2>&1; sleep 5; fi
    file=surprises/$(date +%m%d-%H%M%S).toml
    printf 'begin = %s\nkind = "%s"\npayments = %s\n' "$(date +%s)" "$(printf '%s%s' "$kind" "$RANDOM" | base64)" "$(sql 'SELECT count(*) FROM payments')" > "$file"
    break_it "$kind"; echo "$(date +%T)  Something is wrong. The clock is running. Good luck." ;;
  done)
    [ -n "$open" ] || { echo "There is no open surprise."; exit 1; }
    healthy "$(sed -n 's/^payments = //p' "$open")" || exit 1
    begin=$(sed -n 's/^begin = //p' "$open"); end=$(date +%s); echo "end = $end" >> "$open"
    echo "$(date +%T)  All is well again, after $(((end - begin) / 60)) min $(((end - begin) % 60)) s. Now write docs/review.md." ;;
  *) echo "Usage: ./surprise.sh start | done"; exit 1 ;;
esac
