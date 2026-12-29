#!/usr/bin/env bash
# Model answer to Laboratory 2.1. Run it inside the folder "evidence".
set -euo pipefail
requests=$(wc -l < logs/access.log)
busiest=$(awk '{print $1}' logs/access.log | sort | uniq -c | sort -rn |
  awk 'NR == 1 {print $2}')
hour=$(awk '$9 >= 500 {split($4, t, ":"); print t[2]}' logs/access.log |
  sort | uniq -c | sort -rn | awk 'NR == 1 {print $2}')
bytes=$(awk '$9 == 200 {sum += $10} END {print sum}' logs/access.log)
errors=$(zcat -f logs/access.log* | awk '$9 >= 500' | wc -l)
largest=$(find . -type f -printf '%s %P\n' | sort -n | tail -n 1 | cut -d' ' -f2-)
open=$(find . -type f -perm -o=w -printf '%P\n')

cat > answers.txt <<A
requests=$requests
busiest_address=$busiest
worst_hour=$hour
bytes_sent=$bytes
server_errors=$errors
largest_file=$largest
open_file=$open
A
sed -i '/^#/!s/old-db\.school\.test/db1.school.test/' etc/portal.conf
tar czf logs.tar.gz logs
