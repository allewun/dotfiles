#!/bin/bash
# Diagnose and fix the coreaudiod <-> audioaccessoryd XPC livelock.
#
# Cause: each logged-in console session runs its own audioaccessoryd, but
# com.apple.BTAudioHALPluginAccessories is a singleton slot in coreaudiod.
# With fast user switching, two instances fight over it forever -- each
# registration kicks the other out, and the loser retries in ~18ms despite
# logging "wait to re-try activation for 3 min". coreaudiod re-enumerates USB
# audio routes every cycle, burning a full core and leaking memory.
#
# Fix: ask the background login's audioaccessoryd to exit once. macOS
# may relaunch it, in which case the conflict can return.
#
# Usage: fix-coreaudio [-n] [-f] [-a]
#   -n  diagnose only, change nothing
#   -f  send SIGKILL instead of SIGTERM to the background agent only
#       (may interrupt Bluetooth audio; macOS can relaunch the agent)
#   --guard observe | --guard force:UID  launchd only (see coreaudio-guard.md)
#   -a  also restart coreaudiod to reclaim leaked memory (brief audio glitch)

set -uo pipefail
export LC_ALL=C

DRY_RUN=0
RESTART_CA=0
SIGNAL=TERM
GUARD=
if [[ ${1-} == --guard ]]; then
  [[ $EUID == 0 && $# == 2 && $2 =~ ^(observe|force:[1-9][0-9]*)$ ]] ||
    { echo "Expected --guard observe or --guard force:UID as root." >&2; exit 2; }
  GUARD=$2
  SIGNAL=KILL
  shift 2
fi
while getopts "nfah" opt; do
  case $opt in
    n) DRY_RUN=1 ;;
    f) SIGNAL=KILL ;;
    a) RESTART_CA=1 ;;
    h) sed -n '2,/^$/p' "$0"; exit 0 ;;
    *) echo "usage: $(basename "$0") [-n] [-f] [-a]" >&2; exit 2 ;;
  esac
done
(( OPTIND > $# )) || { echo "Unexpected argument." >&2; exit 2; }

SAMPLE_SECS=5
CPU_THRESHOLD=50   # percent
LOOP_THRESHOLD=50  # registrations during SAMPLE_SECS

guard_log() {
  [[ -z $GUARD ]] || /usr/bin/logger -t local.imac.coreaudio-guard "coreaudio-guard $*"
}

fail() { echo "$*" >&2; guard_log "$*"; exit 1; }

# Read the CPU and process identity together. Refuse a replacement daemon.
read_coreaudio() {
  local identity rss
  read -r ca_cpu rss identity < <(ps -p "$ca_pid" -o pcpu=,rss=,lstart=,comm=) ||
    fail "Cannot read coreaudiod."
  [[ $identity == *" /usr/sbin/coreaudiod" && $identity == "${ca_start:-$identity}" ]] ||
    fail "Core Audio changed during recovery."
  [[ $ca_cpu =~ ^[0-9]+([.][0-9]+)?$ && $rss =~ ^[0-9]+$ ]] || fail "Invalid CPU or RSS."
  ca_start=$identity
  echo "coreaudiod (pid $ca_pid): ${ca_cpu}% CPU, $((rss / 1024)) MB RSS"
}

busy() {
  awk -v c="$1" -v t="$CPU_THRESHOLD" 'BEGIN { exit !(c + 0 > t) }'
}

ca_pid=$(pgrep -x coreaudiod)
[[ $ca_pid =~ ^[0-9]+$ ]] || fail "Cannot identify a single coreaudiod."
read_coreaudio
if ! busy "$ca_cpu"; then
  echo "CPU is at or below ${CPU_THRESHOLD}%. Nothing to do."
  exit 0
fi

# Require one launchd agent at the console and one in another login.
# Include start times so a respawn or PID reuse invalidates the sample.
snapshot() {
  local console
  console=$(stat -f %u /dev/console) || return 1
  ps -axww -o pid=,uid=,ppid=,lstart=,comm= |
    awk -v console="$console" '
      NF == 9 && $9 == "/System/Library/CoreServices/audioaccessoryd" {
        count++
        if ($3 != 1 || $2 < 501) next
        if ($2 == console) { front = $1; a = $0 }
        else { back = $1; uid = $2; b = $0 }
      }
      END {
        if (count != 2 || !front || !back) exit 1
        print front, back, uid, console, a, b
      }'
}

before=$(snapshot) || fail "Cannot verify two competing logins."
read -r front back owner console _ < <(echo "$before")

# Successful registrations may never reach the log store. Watch the receiver
# live. Allow occasional repeats, but reject a burst shorter than a second.
sample() {
  started=$SECONDS
  echo "Sampling Core Audio connections for ${SAMPLE_SECS}s..."
  local summary rc
  summary=$(/usr/bin/log stream --timeout "${SAMPLE_SECS}s" --style compact \
    --predicate "processID == $ca_pid AND subsystem == \"com.apple.bluetooth\" AND category == \"BTAudio\" AND eventMessage BEGINSWITH \"XPC incoming connection from \"" |
    awk -v a="$front" -v b="$back" -v threshold="$LOOP_THRESHOLD" -v seconds="$SAMPLE_SECS" '
      $4 ~ /^coreaudiod\[/ {
        if ($NF != a && $NF != b) exit 1
        if ($2 !~ /^[0-9]{2}:[0-9]{2}:[0-9]{2}[.][0-9]+$/) exit 1
        sec = substr($2, 7) + 0
        if (!n) first = sec
        if (n && last != $NF) changes++
        last = $NF
        n++
      }
      END {
        printf "  %d connections, %d switches between senders\n", n, changes
        span = sec - first
        if (span < 0) span += 60
        if (n < threshold || changes < 0.9 * (n - 1) || span < 1 || span > seconds + 1) exit 1
      }')
  rc=$?
  echo "$summary"
  guard_log "coreaudiod ${ca_cpu}% CPU. $summary"
  return "$rc"
}

# Check the job in the background login. macOS can refuse launchctl kill
# for this service, so signal only the verified process.
job="gui/$owner/com.apple.BTServer.cloudpairing"
job_info() {
  if [[ $owner == "$EUID" || $EUID == 0 ]]; then
    /bin/launchctl print "$job"
  else
    sudo -n /bin/launchctl print "$job"
  fi
}

sample || fail "Could not confirm alternating registrations. Nothing changed."
if [[ -n $GUARD && $GUARD != "force:$owner" ]]; then
  DRY_RUN=1
fi
if [[ $DRY_RUN -eq 0 ]]; then
  if [[ $EUID != 0 && ( $owner != "$EUID" || $RESTART_CA -eq 1 ) ]]; then
    sudo -v || fail "Cannot authorize recovery."
  fi
  # A password prompt may have outlasted the fault.
  if (( SECONDS - started >= SAMPLE_SECS + 5 )); then
    sample || fail "The loop could not be confirmed again."
  fi
  job_info | awk -v pid="$back" '
    $1 == "pid" && $2 == "=" { found = $3 }
    $1 == "program" && $2 == "=" { program = $3 }
    END { exit !(found == pid && program == "/System/Library/CoreServices/audioaccessoryd") }
  ' || fail "Cannot verify the background launchd job."
fi

current=$(snapshot) || fail "Cannot recheck the competing logins."
[[ "$current" == "$before" ]] || fail "Session or process changed. Nothing changed."
read_coreaudio
busy "$ca_cpu" || fail "Cannot confirm CPU is still high. Nothing changed."
if [[ $DRY_RUN -eq 1 ]]; then
  guard_log "Detected loop for background uid $owner. Observation only."
  echo "[dry run] would send SIG$SIGNAL to background audioaccessoryd pid $back (uid $owner)"
  exit 0
fi

# Limit the signal to the background account even if the PID is recycled.
signal=(/bin/kill "-$SIGNAL" "$back")
if [[ $owner != "$EUID" ]]; then
  signal=(sudo -n -u "#$owner" "${signal[@]}")
fi
if [[ -n $GUARD ]]; then
  stamp=/var/db/local.imac.coreaudio-guard.last-attempt
  [[ ! -L $stamp ]] || fail "Unsafe cooldown file."
  if [[ -e $stamp ]]; then
    [[ -f $stamp ]] || fail "Invalid cooldown file."
    last=$(stat -f %m "$stamp") || fail "Cannot read cooldown."
    now=$(date +%s) || fail "Cannot read clock."
    if (( now - last < 600 )); then
      guard_log "Loop detected for uid $owner during cooldown."
      exit 0
    fi
  fi
  /usr/bin/touch "$stamp" || fail "Cannot record signal attempt."
fi
echo "Requesting SIG$SIGNAL for background audioaccessoryd pid $back (uid $owner)..."
[[ $(stat -f %u /dev/console) == "$console" ]] || fail "Console changed."
(( SECONDS >= started && SECONDS - started <= SAMPLE_SECS + 5 )) ||
  fail "Sample expired. Nothing changed."
"${signal[@]}" || fail "Could not terminate the background agent."
guard_log "Sent SIG$SIGNAL to background audioaccessoryd pid $back (uid $owner)."
sleep 5

read_coreaudio
if ps -p "$back" >/dev/null; then
  fail "Background audioaccessoryd pid $back is still present after SIG$SIGNAL."
fi
if busy "$ca_cpu"; then
  fail "Core Audio CPU is still high (${ca_cpu}%). No further action taken."
fi

guard_log "Background pid $back exited. coreaudiod CPU now ${ca_cpu}%."

if [[ $RESTART_CA -eq 1 ]]; then
  echo "Restarting coreaudiod (brief audio glitch)..."
  sudo -n /bin/kill -TERM "$ca_pid" || exit 1
  sleep 3
  np=$(pgrep -x coreaudiod) || fail "Core Audio has not returned."
  [[ $np =~ ^[0-9]+$ && $np != "$ca_pid" ]] || fail "Core Audio did not restart."
  echo "coreaudiod respawned as pid $np"
fi
