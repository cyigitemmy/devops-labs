#!/usr/bin/env bash
# Laboratory 19.1: many families pay at the same moment (reliability/rush.js), and the
# result goes to reliability/reports. Run it in the folder prod.
# Usage: ./rush.sh <families> [seconds]
set -uo pipefail
families=${1:?Usage: ./rush.sh <families> [seconds]}; seconds=${2:-60}
[ -f reliability/rush.js ] || { echo "First run start.sh, in the folder prod."; exit 1; }
now=$(date +%s); file=reports/$(date +%H%M%S)-$families.json
docker run --rm --network host --user "$(id -u):$(id -g)" --volume "$PWD/reliability:/work" \
  --workdir /work --env FAMILIES="$families" --env SECONDS="$seconds" --env REPORT="$file" \
  --env PAGE="${PAGE:-http://127.0.0.1:8000}" grafana/k6:2.4.0 \
  run --quiet --no-usage-report rush.js 2>/tmp/rush.log
ended=$?
[ -s "reliability/$file" ] || { tail -5 /tmp/rush.log; echo "The test did not run."; exit 1; }
python3 - "reliability/$file" "$now" "$ended" <<'P'
import json, sys, time
name, began, ended = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
r = json.load(open(name)); r.update(began=began, ended=int(time.time()))
json.dump(r, open(name, "w"), indent=1)
part = 100 * r["failed"] / max(r["requests"], 1)
print(f"{r['families']} families: {r['requests']} payments, {r['failed']} failed ({part:.2f} %), "
      f"95 % within {r['p95']} s")
print("No targets are set in rush.js." if not r["targets"] else
      "The targets were met." if ended == 0 else "A TARGET WAS MISSED.")
P
exit $ended
