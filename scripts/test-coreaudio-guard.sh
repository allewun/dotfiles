#!/bin/bash
# Run as a normal user. Simulate two competing logins without touching services.
set -eu
[[ $EUID != 0 ]] || exit 2
cd "$(dirname "$0")"
code=$(<fix-coreaudio.sh)
code=${code//EUID/mock_uid}
code=${code//\/var\/db\/local.imac.coreaudio-guard.last-attempt/\$file}
mock_uid=0
pgrep() { echo 23; }
stat() {
  if [[ $2 == %m ]]; then echo 1000
  elif [[ $scenario == switch && $reserved == 1 ]]; then echo 503
  else echo 502; fi
}
date() { echo "$now"; }
ps() {
  case "$*" in
    *pcpu*) echo "$cpu 102400 Wed Dec 16 10:11:12 2026 /usr/sbin/coreaudiod" ;;
    *-axww*) for id in 502 503; do
      echo "1$id $id 1 Wed Dec 16 10:11:12 2026 /System/Library/CoreServices/audioaccessoryd"
    done ;;
    *) return 1 ;;
  esac
}
function /usr/bin/log {
  for ((i=0; i<60; i++)); do
    echo "date 10:00:$((10+i/20)).12 Df coreaudiod[23:1] from $((1502+i%2))"
  done
  [[ $scenario != broken ]]
}
function /bin/launchctl { echo "pid = 1503"; echo "program = /System/Library/CoreServices/audioaccessoryd"; }
function /usr/bin/logger { echo "LOG $*"; }
function /usr/bin/touch {
  [[ $1 == "$file" && $scenario != unwritable ]] || return 1
  [[ $scenario != expired ]] || SECONDS=$((SECONDS + 20))
  reserved=1
  echo RESERVED
}
sudo() {
  echo "SIGNAL $*"
  [[ $scenario != denied ]] || return 1
  cpu=0
}
function /bin/kill { echo "SIGNAL unexpected"; return 1; }
sleep() { :; }

check() {
  local scenario=$1 now=$2 status=$3 expected=$4 reserved=0 cpu=80 rc=0 output
  local file=fix-coreaudio.sh
  [[ $scenario != first ]] || file=missing-stamp-$$
  shift 4
  output=$(set +e; eval "$code" 2>&1) || rc=$?
  if [[ $scenario == observe ]]; then
    [[ $output == *"LOG "*"80% CPU."*"60 connections, 59 switches"* ]] || exit 1
  fi
  if [[ $rc != "$status" || $(echo "$output" | grep -E '^(RESERVED|SIGNAL)') != "$expected" ]]; then
    echo "$scenario failed ($rc) $output" >&2
    exit 1
  fi
}
attempt=$'RESERVED\nSIGNAL -n -u #503 /bin/kill -KILL 1503'
check observe    1600 0 '' --guard observe
check other      1600 0 '' --guard force:502
check malformed  1600 2 '' --guard force:503 -a
check missing    1600 2 '' --guard
check invalid    1600 2 '' --guard force:0
check cooldown   1599 0 '' --guard force:503
check rollback    999 0 '' --guard force:503
check broken     1600 1 '' --guard force:503
check switch     1600 1 RESERVED --guard force:503
check expired    1600 1 RESERVED --guard force:503
check unwritable 1600 1 '' --guard force:503
check denied     1600 1 "$attempt" --guard force:503
check first      1001 0 "$attempt" --guard force:503
check ready      1600 0 "$attempt" --guard force:503
echo "Core Audio guard checks passed"
