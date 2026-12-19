# Optional Core Audio guard

The LaunchDaemon checks once a minute. **It only observes by default.**
It needs this version of `fix-coreaudio.sh`. The job runs as root so it can
verify both logins. Only install code you have reviewed. Keep the executable
in a root-owned directory, separate from the writable checkout.

## Install

From the repository root, on macOS, with no previous installation:

```sh
name=local.imac.coreaudio-guard
plist=/Library/LaunchDaemons/$name.plist
helper=/Library/PrivilegedHelperTools/$name
bash scripts/test-coreaudio-guard.sh &&
  plutil -lint "scripts/$name.plist" &&
  sudo install -o root -g wheel -m 755 scripts/fix-coreaudio.sh "$helper" &&
  sudo install -o root -g wheel -m 644 "scripts/$name.plist" "$plist" &&
  sudo launchctl bootstrap system "$plist"
```

Check `sudo launchctl print "system/$name"` for the run count and exit code.
Idle checks exit quietly. To see diagnostics and recovery results, use
`log show --last 1h --predicate 'process == "logger" AND eventMessage CONTAINS "coreaudio-guard"'`.

## Optional automatic recovery

Use the same shell for these commands. Replace `ACCOUNT` with **one** local
short name. `force:UID` permits SIGKILL only for that account's background
audioaccessoryd after the live checks pass. It can interrupt Bluetooth
audio, including in a remote session. macOS may relaunch the agent.
The job never requests a Core Audio restart.

```sh
target=$(id -u ACCOUNT) &&
  sudo launchctl bootout "system/$name" &&
  sudo /usr/libexec/PlistBuddy -c "Set :ProgramArguments:4 force:$target" "$plist" &&
  sudo launchctl bootstrap system "$plist"
```

To revert, repeat the last three commands using `observe` instead of
`force:$target`. Recheck the UID if accounts change.

The job reserves ten minutes between attempts using the modification time of
`/var/db/local.imac.coreaudio-guard.last-attempt`. Diagnostics continue during
the cooldown, including after a reload. A failed signal or last-second login
switch can consume the reservation. A clock rollback delays recovery.

## Remove

```sh
sudo launchctl bootout "system/$name" &&
  sudo rm "$plist" "$helper" &&
  sudo rm -f /var/db/local.imac.coreaudio-guard.last-attempt
```
