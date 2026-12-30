#!/usr/bin/env bash
# Visitors read the page without a pause. One line for every five seconds.
# Usage: visitors.sh [seconds]          (without a number: until Ctrl+C)
page=${PAGE:-http://10.15.0.10/}; end=$((SECONDS + ${1:-86400}))
while [ $SECONDS -lt $end ]; do
  stop=$((SECONDS + 5))
  while [ $SECONDS -lt $stop ]; do
    answer=$(curl --noproxy '*' -s -m 5 -w ' HTTP%{http_code}' "$page")
    case $answer in
      *HTTP200) grep -oE 'Version [0-9.]+' <<<"$answer" ;;
      *) echo failed ;;
    esac; sleep 0.05
  done | sort | uniq -c | awk -v t="$(date +%T)" '{n[++i]=$2 ($3 ? " " $3 : "") ": " $1}
    END {printf "%s ", t; for (j = 1; j <= i; j++) printf "  %-14s", n[j]; print ""}'
done
