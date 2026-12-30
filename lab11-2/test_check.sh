#!/usr/bin/env bash
# Author's test of Laboratory 11.2: the real pipeline of Chapter 9, then the
# deployments. It needs what lab09-1/test_check.sh needs, and the free port 8090.
here=$(cd "$(dirname "$0")" && pwd)
THEN=$here/after.sh exec "$here/../lab09-1/test_check.sh"
