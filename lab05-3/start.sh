#!/usr/bin/env bash
# Laboratory 5.3: creates a repository with six problems, and a small "server".
# The same username always gives the same repository.
# Usage: ./start.sh <username> [folder]
set -euo pipefail
user=${1:?Usage: ./start.sh <username> [folder]}
dir=${2:-rescue}
[ -e "$dir" ] && { echo "$dir already exists. Move it away first."; exit 1; }
seed=$(printf '%s' "$user" | cksum | cut -d' ' -f1)
broken=$((12 + seed % 17)); extra=$((100 + seed % 900)); clock=0
mkdir -p "$dir"; root=$(cd "$dir" && pwd)

save() {  # save <message> [author]: a commit with a fixed time
  clock=$((clock + 1)); git add -A
  local when="@$((1793602800 + clock * 5400)) +0100"
  GIT_AUTHOR_DATE=$when GIT_COMMITTER_DATE=$when \
  git -c user.name="${2:-Lab Setup}" -c user.email=setup@example.com \
      -c commit.gpgsign=false commit -q -m "$1"; }

git init -q --bare -b main "$root/server.git"
git init -q -b main "$root/portal"; cd "$root/portal"
git remote add origin ../server.git
printf 'tuition,85000\nlibrary,2500\nsports,%s\n' "$extra" > fees.csv
printf '#!/usr/bin/env bash\n# Prints the total of all fees.\n%s\n' \
  "awk -F, '{sum += \$2} END {print sum}' fees.csv" > total.sh
printf '#!/usr/bin/env bash\n# Exit status 0 if total.sh gives the right total.\n%s\n' \
  "[ \"\$(./total.sh)\" = $((87500 + extra)) ]" > test.sh
chmod +x total.sh test.sh
save "Add the fees and a script that adds them up"
for n in $(seq 2 40); do
  if [ "$n" = "$broken" ]; then
    sed -i "s/^awk -F, '{/awk -F, 'NR > 1 {/" total.sh
    save "Tidy the script"
  else
    echo "Note $n of $user" >> notes.txt; save "Update the notes ($n)"
  fi
  if [ "$n" = 5 ]; then
    git switch -q -c fees-page
    echo "<h1>Fees</h1>" > page.html; save "wip"
    echo "<p>Pay before the term begins.</p>" >> page.html; save "wip 2"
    echo "<p>Code: P-$extra</p>" >> page.html; save "fix"
    git switch -q main
  elif [ "$n" = 30 ]; then
    git switch -q -c old-release
    echo "colour=grey" > theme.conf; save "Use the old colours"
    echo "timeout=$((30 + extra))" > limits.conf; save "Raise the time limit for slow networks"
    echo "Old release only" > OLD.txt; save "Mark this branch as old"
    git switch -q main
  fi
done
git push -q origin main 2>/dev/null; git branch -q --set-upstream-to=origin/main

git switch -q -c report
printf 'Report %s\nAll fees were checked by hand.\n' "$extra" > report.txt
save "Write the yearly report"
echo "Signed by the bursar." >> report.txt; save "Add the signature"
git switch -q main; git branch -q -D report

echo "opening=08:$((10 + extra % 50))" > hours.conf; git add hours.conf
GIT_COMMITTER_DATE="@1793900000 +0100" GIT_AUTHOR_DATE="@1793900000 +0100" \
  git -c user.name="Lab Setup" -c user.email=setup@example.com \
      stash push -q -m "new opening hours"
echo "first_bad=" > "$root/answers.txt"
echo "The damaged repository is in $dir/portal."
