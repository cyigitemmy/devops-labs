#!/usr/bin/env bash
# Writes a kubeconfig for an account of the namespace fees. It is valid for 8 hours.
# Usage: ./account.sh support|deployer        (then: export KUBECONFIG=$PWD/support.config)
set -euo pipefail
name=${1:?Usage: ./account.sh support|deployer}
umask 077; new=$PWD/$name.config
token=$(kubectl --context kind-devops -n fees create token "$name" --duration=8h)
kubectl --context kind-devops config view --raw --minify --flatten > "$new"
user=$(kubectl --kubeconfig "$new" config view -o jsonpath='{.users[0].name}')
kubectl --kubeconfig "$new" config unset "users.$user" >/dev/null     # not the administrator
kubectl --kubeconfig "$new" config set-credentials "$name" --token="$token" >/dev/null
kubectl --kubeconfig "$new" config set-context --current --user="$name" --namespace=fees >/dev/null
echo "Written: $new"
