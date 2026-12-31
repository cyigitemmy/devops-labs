#!/usr/bin/env bash
# Author's test of Laboratory 17.2, after the real work of Laboratory 17.1.
# It needs what lab17-1/test_check.sh needs.
here=$(cd "$(dirname "$0")" && pwd)
THEN=$here/after.sh exec "$here/../lab17-1/test_check.sh"
