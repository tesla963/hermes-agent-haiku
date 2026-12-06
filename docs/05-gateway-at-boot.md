# 05 · A gateway that starts by itself (no systemd, no launchd)

The classic port problem is not installing, it is **staying installed**.

Haiku has no service supervisor:

```sh
hermes gateway install
# Error: unsupported_supervisor_platform
```

`hermes gateway start` works while the session lives, but if you launch it over SSH:

```sh
ssh -p 2225 user@IP 'nohup hermes gateway run --no-supervise > gateway.log 2>&1 &'
```

the gateway shows up, writes its banner… and dies. Haiku's `sshd` sends `SIGTERM` to the process
group when the session closes, and `nohup` does not protect against that. Haiku has neither
`setsid(1)` nor `daemon(8)` either.

The only approach that survived: **double `fork()` + `os.setsid()` from Python**, inside a loop
that waits for the network and restarts the gateway if it dies.

## 5.1 The launcher

The file is [`scripts/launch_gateway.py`](../scripts/launch_gateway.py). What it does:

1. Daemonizes (double fork, `setsid`, `chdir` to `/boot/home`, `stdio` to `/dev/null`).
2. Waits until `api.telegram.org:443` accepts a connection (up to 180 s). At boot, the network
   takes longer than the desktop.
3. Starts `hermes gateway run --no-supervise` in a child and **waits** with `waitpid`.
4. If the gateway exits, it writes the reason to the log and retries after 60 s.

Step 3 is the important part: the `execv` happens in the **child**, not the parent. If the parent
did the `execv`, nobody would be left to retry.

### Installing it

```sh
ssh -p 2225 user@IP 'sed "s/\r$//" > /boot/home/launch_gateway.py' < scripts/launch_gateway.py
ssh -p 2225 user@IP '/boot/system/bin/python3 -m py_compile /boot/home/launch_gateway.py'
```

The `sed "s/\r$//"` strips CRLF. If the file travels with carriage returns, Haiku answers with
absurd syntax errors that look like something else.

### Testing it before the reboot

```sh
ssh -p 2225 user@IP '/boot/system/bin/python3 /boot/home/launch_gateway.py; sleep 5; \
  /boot/system/non-packaged/bin/hermes gateway status'
```

The first line prints the double-fork message and **returns immediately** (the parent dies on
purpose). Five seconds later, `gateway status` must say `running` with a PID.

## 5.2 Hooking it to boot

The user boot file is `~/config/settings/boot/UserBootscript`. Back it up first:

```sh
cp ~/config/settings/boot/UserBootscript ~/config/settings/boot/UserBootscript.bak-$(date +%Y%m%d)
```

Append at the end (absolute paths, because the boot `PATH` is not your shell's):

```sh
# HERMES_AGENT (gateway without a supervisor: Haiku has no systemd or launchd)
export HERMES_HOME=/boot/home/.hermes
sleep 8
/boot/system/bin/python3 /boot/home/launch_gateway.py
```

`sleep 8` is not superstition: Haiku's network stack takes a few seconds to have a route after
login, and the launcher retries anyway, but this way the first attempt already succeeds and the log
stays clean.

> The `sshd` block also hooks into this file. If your `UserBootscript` has the SSH block, leave the
> Hermes one **after** it: the launcher does not need SSH, but if something fails you will want to
> get in and read the log.

## 5.3 Real verification (the two tests that matter)

### Test A: reboot

```sh
shutdown -r -q
```

Wait for the boot and, **without touching anything**, from another machine:

```sh
ssh -p 2225 user@IP '/boot/system/non-packaged/bin/hermes gateway status'
# ✓ Gateway is running (PID: 378)
```

A different PID from the previous one proves it started from scratch. Look at the launcher log:

```sh
grep lanzador ~/.hermes/gateway.log | tail -5
# [launcher 2026-12-06 00:12:31] network ready after 3 attempt(s)
```

### Test B: kill it

```sh
# The PID comes from gateway status (Haiku has no pgrep)
hermes gateway status        # note the PID, for example 378
kill 378
# wait ~60 s
hermes gateway status
```

It must come back with a **new PID**, and the log must contain:

```
[launcher ...] gateway exited (status=...); retrying in 60s
```

If the gateway does not come back, the launcher was not daemonized (check that the parent returns
from the first `fork`).

## 5.4 Operating notes

- **Logs.** `~/.hermes/gateway.log` mixes the Hermes log and the launcher log. Its own messages
  start with `[launcher`.
- **Stopping it for real.** `hermes gateway stop` is not enough: the launcher revives it. You have
  to kill the launcher first and the gateway afterwards. Haiku has **no `pgrep`**: filter with
  `ps | grep launch_gateway.py` and take the PID from the second column. That is the price of
  self-repair.
- **Restart after changing `.env`.** The gateway reads the keys on startup. Changing the token
  requires restarting the process; with the launcher, `kill` and a 60 s wait is enough.
- **One gateway per machine.** Do not launch the launcher twice: you would have two processes
  fighting over the same Telegram `getUpdates` and the bot would answer intermittently.
