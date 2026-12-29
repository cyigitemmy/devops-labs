#!/usr/bin/env bash
# Laboratory 5.1: reads your PUBLIC repository from GitHub, as anybody could.
# It needs no password and changes nothing.
# Usage: ./check.sh <username> <github-name> [repository]
set -uo pipefail
user=${1:?Usage: ./check.sh <username> <github-name> [repository]}
owner=${2:?Usage: ./check.sh <username> <github-name> [repository]}
repo=${3:-devops-portfolio}
web=${GITHUB_WEB:-https://github.com}; api=${GITHUB_API:-https://api.github.com}
number=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
code=$(printf 'PF-%04d' $((number % 10000)))
token=pf_$(printf '%s' "token $user" | sha256sum | cut -c1-24)
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT; score=0

check() {  # check <points> <description> <command...>
  local points=$1 text=$2; shift 2
  if "$@"; then score=$((score + points)); echo "PASS  [$points]  $text"
  else echo "FAIL  [0/$points]  $text"; fi
}
g() { git -C "$t/r" "$@" 2>/dev/null; }
echo "Reading $web/$owner/$repo ..."
GIT_TERMINAL_PROMPT=0 git clone -q --mirror "$web/$owner/$repo" "$t/r" 2>/dev/null || {
  echo "It cannot be read. Is it public, and is the name right?"; exit 2; }

mine() { g show main:README.md | grep -q "Learner code: $code"; }
mine || { echo "README.md on main does not hold your learner code, $code."
  echo "Score 0/10   $user   $(date +%F)"; exit 1; }
protected() {  # by a branch protection rule, or by a ruleset
  curl -fsS -m 10 "$api/repos/$owner/$repo/branches/main" 2>/dev/null |
    grep -qE '"protected": *true' && return 0
  curl -fsS -m 10 "$api/repos/$owner/$repo/rules/branches/main" 2>/dev/null |
    grep -qE '"type": *"pull_request"'; }
pulled() {  # a merge on main whose second parent is the head of a pull request
  local head parent
  while read -r head; do
    while read -r _ _ parent; do
      [ "$parent" = "$head" ] && { merged=$head; return 0; }
    done < <(g rev-list --first-parent --merges --parents main)
  done < <(g for-each-ref --format='%(objectname)' 'refs/pull/*/head')
  return 1; }
messages() {  # at least two commits in it, each with a useful first line
  local subject lines=0 base
  [ -n "$merged" ] || return 1
  base=$(g rev-list --first-parent --merges --parents main |
    awk -v h="$merged" '$3 == h {print $2; exit}')
  while IFS= read -r subject; do
    lines=$((lines + 1))
    [ "${#subject}" -ge 12 ] && [ "${#subject}" -le 72 ] || return 1
  done < <(g log --format=%s "$base..$merged")
  [ "$lines" -ge 2 ]; }
ignored() {
  g show main:.gitignore > "$t/ignore" || return 1
  git init -q "$t/i" && cp "$t/ignore" "$t/i/.gitignore" &&
  git -C "$t/i" check-ignore -q .env && git -C "$t/i" check-ignore -q monitor.log; }
no_secret() {  # in no version of any file, on any branch or pull request
  [ -z "$(g log --all --format=%h -S "$token")" ] &&
  [ -z "$(g log --all --format=%h -- .env monitor.log)" ]; }
tagged()   { [ "$(g cat-file -t refs/tags/v1.0.0)" = tag ] &&
  g merge-base --is-ancestor v1.0.0 main; }

merged=""
check 1 "the repository is public, and is yours ($code)"    mine
check 2 "main is protected"                                   protected
check 2 "a change reached main through a pull request"        pulled
check 1 "that pull request has two or more well-named commits" messages
check 1 ".gitignore keeps out .env and log files"             ignored
check 2 "the pretend password is in no commit at all"         no_secret
check 1 "main carries the annotated tag v1.0.0"               tagged

echo "Score $score/10   $user   $(date +%F)"
[ "$score" -eq 10 ]
