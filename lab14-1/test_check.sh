#!/usr/bin/env bash
# Author's test of Laboratory 14.1. Needs Docker, the internet and the free ports 5000, 8101 and 8102.
# OUT=<folder> keeps what the learner would see.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); labs=$here/..; u=ada-dev; bad=0; t=$(mktemp -d)
export CHECKPOINT_DISABLE=1 TF_CLI_ARGS=-no-color TF_IN_AUTOMATION=1 no_proxy=127.0.0.1,localhost
export GIT_AUTHOR_NAME=ada GIT_AUTHOR_EMAIL=ada@example.com GIT_COMMITTER_NAME=ada GIT_COMMITTER_EMAIL=ada@example.com
if [ -n "${GITHUB_ACTIONS:-}" ]; then "$here/tools.sh" || exit 1; fi
wipe() { local n; for n in grammar girls; do
  docker rm -f $n-{web,worker,api,queue,db}; docker network rm $n-front $n-back; docker volume rm $n-data; done >/dev/null 2>&1; }
finish() { wipe; docker rm -fv registry >/dev/null 2>&1; rm -rf "$t"; exit "$bad"; }
stop() { echo "WRONG $1"; tail -40 "$t/log"; bad=1; finish; }
keep() { [ -z "${OUT:-}" ] || cp "$1" "$OUT/$2"; }
expect() {  # expect <score> <description> [username]
  local out got; out=$("$here/check.sh" "${3:-$u}"); got=$(grep -oE 'Score [0-9]+' <<<"$out" | cut -d' ' -f2)
  if [ "${got:-none}" = "$1" ]; then echo "ok    $2: $got/10"; [ -z "${OUT:-}" ] || echo "$out" > "$OUT/check-$1.txt"
  else echo "WRONG $2: ${got:-none}, expected $1"; echo "$out"; bad=1; fi; }
plans() {  # plans <text> <description> [options]: the plan must contain the text
  terraform plan -input=false "${@:3}" > "$t/plan" 2>&1
  if grep -qF -- "$1" "$t/plan"; then echo "ok    $2: $1"; keep "$t/plan" "plan-${2// /-}.txt"
  else echo "WRONG $2: no '$1'"; tail -15 "$t/plan"; bad=1; fi; }
apply() { terraform apply -auto-approve -input=false >"$t/log" 2>&1 || stop "apply"; }
pay() { local p; for p in 8101 8102; do for _ in $(seq 20); do
  curl -s -o /dev/null -d "student=Amina Bello&amount=45000" http://127.0.0.1:$p/payments; sleep 3
  curl -s http://127.0.0.1:$p/ | grep -q RCT- && break; done; done; }

wipe; "$labs/lab12-1/images.sh" $u >"$t/log" 2>&1 || stop "images.sh"; cd "$t" || exit 1
"$here/start.sh" $u || stop "start.sh"; cd infra || exit 1; expect 0 "nothing made"
cp -r "$here"/solution/. .; terraform init -input=false >"$t/log" 2>&1 || stop "init"
terraform fmt -check -recursive >/dev/null || { echo "WRONG fmt"; bad=1; }; terraform validate >"$t/log" || stop "validate"
terraform test > "$t/test" 2>&1 || { cat "$t/test"; bad=1; }; keep "$t/test" test.txt; tail -n 1 "$t/test"
plans "Plan: 22 to add, 0 to change, 0 to destroy." "first plan"
apply; keep "$t/log" apply.txt; plans "No changes." "second plan"
pay; expect 8 "no new container, no Git"
git init -q .; git add .; git commit -qm "Two schools"; expect 9 "the database has never been tried"
docker rm -f grammar-db >/dev/null; plans "Plan: 1 to add, 0 to change, 0 to destroy." "a container is missing"
expect 3 "a container is missing"
sleep 15; apply; sleep 5; for _ in $(seq 20); do curl -s http://127.0.0.1:8101/ | grep -q RCT- && break; sleep 3; done
expect 10 "correct answer"; expect 0 "another learner's work" someone-else
# somebody works by hand
docker stop girls-worker >/dev/null; plans "must_run" "stopped by hand"; expect 3 "stopped by hand"; apply
# plans that must be read
sed 's/8102/8103/' terraform.tfvars > "$t/x.tfvars"; plans "forces replacement" "another port" -var-file="$t/x.tfvars"
sed '/girls/d' terraform.tfvars > "$t/y.tfvars"; plans "Instance cannot be destroyed" "one school less" -var-file="$t/y.tfvars"
sed -i 's/^module "school"/module "client"/; s/in module.school/in module.client/' main.tf; terraform init >/dev/null
sed -i 's/prevent_destroy = true/prevent_destroy = false/' school/main.tf
plans "Plan: 22 to add, 0 to change, 22 to destroy." "a new name"; expect 7 "no protection, another name"
printf 'moved {\n  from = module.school\n  to   = module.client\n}\n' >> main.tf
plans "Plan: 0 to add, 0 to change, 0 to destroy." "a new name with moved"
git checkout -q .; terraform init >/dev/null; expect 10 "everything back"
# the planted fault
mv terraform.tfstate old-computer; plans "Plan: 22 to add, 0 to change, 0 to destroy." "the state is lost"; expect 0 "the state is lost"
cat > found.tf <<'I'
import {
  to = module.school["grammar"].docker_volume.data
  id = "grammar-data"
}
I
plans "Plan: 1 to import, 21 to add, 0 to change, 0 to destroy." "import"; rm found.tf
mv old-computer terraform.tfstate; expect 10 "the state is back"
# weaker answers
weak() { sed -i "$3" "$4"; expect "$1" "$2"; git checkout -q .; }
weak 9 "the data may be destroyed" 's/prevent_destroy = true/prevent_destroy = false/' school/main.tf
git add -f terraform.tfstate; expect 9 "the state is in Git"; git reset -q
docker network connect girls-front girls-db; plans "No changes." "a change that Terraform does not see"
expect 9 "the database stands in front"; docker network disconnect girls-front girls-db; expect 10 "repaired"
# the Practice Set
cp -r "$here/practice/list" "$t/list"; cd "$t/list" || exit 1; terraform init >/dev/null; terraform apply -auto-approve >/dev/null
plans "Plan: 2 to add, 0 to change, 4 to destroy." "practice" -var 'schools=["girls","technical"]'
cd "$t/infra" || exit 1; sed -i 's/prevent_destroy = true/prevent_destroy = false/' school/main.tf
terraform destroy -auto-approve >"$t/log" 2>&1 || stop "destroy"; tail -n 1 "$t/log"
if { docker ps -a --format '{{.Names}}'; docker volume ls -q; } | grep -E '^(girls|grammar)-'; then echo "WRONG something is left"; bad=1; fi
finish
