#!/usr/bin/env bash
# Model answer to Laboratory 5.3. Run it in the folder that holds "answers.txt".
set -euo pipefail
cd portal
# 1. Find the commit that broke the script, and undo it with a new commit
git bisect start main "$(git rev-list --max-parents=0 main)" >/dev/null
git bisect run ./test.sh >/dev/null
bad=$(git rev-parse refs/bisect/bad)
git bisect reset >/dev/null 2>&1
echo "first_bad=$bad" > ../answers.txt
git revert --no-edit "$bad" >/dev/null
# 2. Bring the deleted branch back
lost=$(git reflog -1 --format=%h --grep-reflog='Add the signature')
git branch report "$lost"
# 3. One commit from the old release
git cherry-pick "$(git log --format=%h --grep='time limit' old-release)" >/dev/null
# 4. The stashed work
git stash pop -q
git commit -q -m "Add the new opening hours"
# 5. Three untidy commits become one, on top of main
git switch -q fees-page
git reset -q --soft "$(git merge-base main fees-page)"
git commit -q -m "Add the page that explains the fees"
git rebase -q main
git switch -q main
