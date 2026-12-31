#!/usr/bin/env bash
# Author's test of Laboratory 18.1: the test of Chapter 9 up to Laboratory 9.2, and then
# after.sh. It needs what that test needs (see ../lab09-1/test_check.sh).
here=$(cd "$(dirname "$0")" && pwd)
THEN="$here/after.sh" exec "$here/../lab09-1/test_check.sh"
