#!/usr/bin/env bash
# Author's test of Laboratory 13.2, after the real work of Laboratory 13.1.
# It needs what lab13-1/test_check.sh needs.
here=$(cd "$(dirname "$0")" && pwd)
THEN=$here/after.sh exec "$here/../lab13-1/test_check.sh"
