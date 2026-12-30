#!/usr/bin/env bash
# Author's test of Laboratory 15.2, after the real work of Laboratory 15.1, with the
# real Jenkins and Gitea of Chapter 9. It needs what lab09-1/test_check.sh needs.
here=$(cd "$(dirname "$0")" && pwd)
THEN=$here/after.sh exec "$here/../lab15-1/test_check.sh"
