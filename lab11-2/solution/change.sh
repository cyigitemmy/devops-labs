#!/usr/bin/env bash
# Author's model answers for Part 4 and Part 6. Run it inside the folder fees-desk.
# Usage: change.sh search | repair
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
case $1 in
  search)
    sed -i "/^const page = /{
s/(school, payments)/(school, payments, family)/
}
s/\${payments.map(row)/\${find(payments, family).map(row)/" web/page.js
    sed -i "$(($(grep -n '^const page = ' web/page.js | cut -d: -f1) - 2))r $here/family.js" web/page.js
    cat "$here/family.test.js" >> web/page.test.js ;;
  repair)
    sed -i "s/p.student.split(' ')\[1\].startsWith(family)/p.student.split(' ').includes(family)/" web/page.js
    cat "$here/zainab.test.js" >> web/page.test.js ;;
esac
