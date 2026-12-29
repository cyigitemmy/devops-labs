#!/usr/bin/env bash
# Laboratory 7.2: creates two repositories, two roles and two users in Nexus.
# It may be run again: what exists already is left as it is.
# Usage: source nexus.env && ./configure.sh
set -euo pipefail
api=${NEXUS_URL:?Type: source nexus.env}/service/rest/v1

send() {  # send <what> <path> <JSON>
  local status
  status=$(curl -s -o /tmp/nexus-answer.$$ -w '%{http_code}' \
    -u "admin:$ADMIN_PASSWORD" -H 'Content-Type: application/json' \
    -X POST -d "$3" "$api/$2")
  case $status in
    20?) echo "created: $1" ;;
    400) if grep -qiE 'already|must be unique|exists' /tmp/nexus-answer.$$
         then echo "exists:  $1"
         else cat /tmp/nexus-answer.$$; exit 1; fi ;;
    *) echo "$1: status $status" >&2; cat /tmp/nexus-answer.$$ >&2; exit 1 ;;
  esac
}
trap 'rm -f /tmp/nexus-answer.$$' EXIT

storage='"storage": {"blobStoreName": "default", "writePolicy": "allow_once",
          "strictContentTypeValidation": true}'
send "repository fees-maven" repositories/maven/hosted "{
  \"name\": \"fees-maven\", \"online\": true, $storage,
  \"maven\": {\"versionPolicy\": \"RELEASE\", \"layoutPolicy\": \"STRICT\"}}"
send "repository fees-npm" repositories/npm/hosted "{
  \"name\": \"fees-npm\", \"online\": true, $storage}"

rights() {  # rights <action...>: a JSON list for both repositories
  local list="" action
  for action in "$@"; do
    list+="\"nx-repository-view-maven2-fees-maven-$action\","
    list+="\"nx-repository-view-npm-fees-npm-$action\","
  done
  echo "[${list%,}]"
}
send "role fees-reader" security/roles "{\"id\": \"fees-reader\",
  \"name\": \"fees-reader\", \"description\": \"May download packages\",
  \"privileges\": $(rights browse read), \"roles\": []}"
send "role fees-publisher" security/roles "{\"id\": \"fees-publisher\",
  \"name\": \"fees-publisher\", \"description\": \"May also add packages\",
  \"privileges\": $(rights browse read add edit), \"roles\": []}"

user() {  # user <name> <password> <role>
  send "user $1" security/users "{\"userId\": \"$1\", \"firstName\": \"$1\",
    \"lastName\": \"Laboratory\", \"emailAddress\": \"$1@example.com\",
    \"password\": \"$2\", \"status\": \"active\", \"roles\": [\"$3\"]}"
}
user reader "$READER_PASSWORD" fees-reader
user publisher "$PUBLISHER_PASSWORD" fees-publisher
