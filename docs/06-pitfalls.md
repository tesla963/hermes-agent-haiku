# 06 · The pitfalls, one by one

Everything here was found the hard way. Each pitfall comes with the **real symptom**, the **cause**
and the **fix**. If something fails, look for your error message on this page before improvising.

---

## 1. `pkgman` hangs at `Applying changes`

**Symptom**
```
[system]  Applying changes ...
```
…and it never finishes. No error, no timeout.

**Cause.** The `package_daemon` state directory is missing; the system log says
`Failed to open packages activation file`.

**Fix**
```sh
mkdir -p /boot/home/config/packages/administrative
```

---

## 2. The `.hpkg` exists but is deactivated

**Symptom**
```
The to be activated package 'gcc-15.3.0.hpkg' does already exist
```
or it hangs again at `Applying changes`.

**Cause.** The file is in `/boot/system/packages` but is not listed in
`administrative/activated-packages`.

**Fix.** Reinstall, and do it **one at a time**. Installing several packages in a single
transaction triggers the hang again.
```sh
pkgman install -y binutils
pkgman install -y mpc
pkgman install -y gcc
```

---

## 3. `cannot find crti.o`

**Symptom.** Any build dies while linking:
```
/boot/system/develop/lib/crti.o: no such file
```

**Cause.** `haiku_devel` is missing (or it was installed and the machine was not rebooted).

**Fix**
```sh
pkgman install -y haiku_devel
shutdown -r -q
```

`haiku_devel` also updates the base `haiku` package (from `hrev59866+79` to `+101`), so the reboot
is not optional.

---

## 4. `shutdown -r now` does not reboot

**Symptom.** It prints the `shutdown` usage message and does nothing.

**Cause.** Haiku's syntax does not accept `now`.

**Fix**
```sh
shutdown -r -q
```

---

## 5. There is no `pip`

**Symptom**
```
python3: No module named pip
```

**Cause.** HaikuPorts does not package pip for 3.14.

**Fix**
```sh
python3 -m ensurepip
```

---

## 6. No `patch`, no `untar`, no `pgrep`, no `pkill`

**Symptom**
```
/bin/sh: patch: command not found
/bin/sh: pgrep: command not found
```

**Cause.** Haiku does not include `patch(1)`, `untar(1)`, `pgrep(1)` or `pkill(1)`.

**Fix.** Use `git apply` for patches, `tar xzf` for tarballs, and `ps` or `pidof` for processes.
Verified on the machine:
```
tar      /boot/system/bin/tar
curl     /boot/system/bin/curl
git      /boot/system/bin/git
pidof    /boot/system/bin/pidof
patch    NO
untar    NO
pgrep    NO
pkill    NO
```

To kill by name, use `pidof <program>` (it looks up the binary, not the command line) or
`ps | grep pattern` and take the second column.

---

## 7. `pkg-config` does not exist (even though the package is installed)

**Symptom.** A Rust or C build says `pkg-config command could not be found`, but
`pkgman search pkgconfig` shows it installed.

**Cause.** HaikuPorts' `pkgconfig` package installs **empty**: it does not carry the binary.

**Fix.** Do not fight `pkg-config`: pass the paths by hand (`OPENSSL_DIR`, `CFLAGS`, `LDFLAGS`).
That is what was done with `cryptography`.

---

## 8. `platform haiku is not supported` (psutil)

**Symptom**
```
error: subprocess-exited-with-error
  platform haiku is not supported
ERROR: Failed to build 'psutil' when getting requirements to build wheel
```

**Cause.** psutil 7.x's `setup.py` has a platform allowlist.

**Fix.** This is not a flags problem: you must use **6.0.0 with the HaikuPorts patchset**. See
`docs/03`, section 3.2.

> Note: Haiku has no `pgrep` either. To see what is running, `ps | grep pattern`.

---

## 9. The psutil patchset does not apply

**Symptom.** `git apply --check` fails with rejected hunks.

**Cause.** You are using psutil 7.x. In 7.2, `_psutil_posix.c` moved and the patchset (written for
6.0.0) no longer matches.

**Fix.** Go back to exactly 6.0.0:
```sh
curl -sL -o psutil-6.0.0.tar.gz \
  https://files.pythonhosted.org/packages/source/p/psutil/psutil-6.0.0.tar.gz
git apply --check -p1 ../psutil.patchset && echo APPLY_OK
```

---

## 10. `SyntaxError` when testing pydantic with `python3 -c`

**Symptom**
```
  File "<string>", line 1
    class M(BaseModel):
         ^
SyntaxError: invalid syntax
```

**Cause.** It is not pydantic: the shell ate the indentation of a multi-line block.

**Fix.** One line with `;` and `\`, or better, write a `.py` file:
```sh
printf 'from pydantic import BaseModel\nclass M(BaseModel):\n    n: int\nprint(M(n=5))\n' > /tmp/t.py
python3 /tmp/t.py
```

---

## 11. `cryptography` cannot find OpenSSL

**Symptom**
```
error: failed to run custom build command for `openssl-sys`
Could not find directory of OpenSSL installation
```

**Cause.** `openssl-sys` does not know Haiku and there is no `pkg-config`; on top of that, the
headers HaikuPorts installs by default are the 1.1.1w ones.

**Fix.** `pkgman install -y openssl3_devel` + a private prefix with `include/openssl`,
`lib/libssl.so` and `lib/libcrypto.so` unversioned, exported as `OPENSSL_DIR`. See `docs/03`,
section 3.3.

---

## 12. The Rust link step never finishes (LTO)

**Symptom.** The `cryptography` build goes from compiling to linking and stays there for minutes
and minutes, sometimes the process dies with no clear message.

**Cause.** LTO in release mode with little RAM.

**Fix**
```sh
CARGO_PROFILE_RELEASE_LTO=false pip3 install --root-user-action=ignore cryptography
```

---

## 13. The gateway dies when the SSH session closes

**Symptom.** You launch `nohup hermes gateway run --no-supervise &`, the banner appears, you close
the session and the gateway is gone.

**Cause.** Haiku's `sshd` sends `SIGTERM` to the session's process group. `nohup` ignores `SIGHUP`,
not `SIGTERM`. There is no `setsid` or `daemon` on Haiku.

**Fix.** Double `fork()` + `os.setsid()` from Python
([`scripts/launch_gateway.py`](../scripts/launch_gateway.py)).

---

## 14. `hermes gateway install` fails

**Symptom**
```
Error: unsupported_supervisor_platform
```

**Cause.** Hermes looks for systemd or launchd. Haiku has neither.

**Fix.** Do not use it. Run `hermes gateway run --no-supervise` from the launcher and use
`UserBootscript` for boot (`docs/05`).

---

## 15. Hermes tries to install things and hangs

**Symptom.** A tool is missing, Hermes announces it is going to install dependencies, and the turn
hangs until the timeout.

**Cause.** `security.allow_lazy_installs` is enabled and uses `uv`; on Haiku there is no `uv` and
no wheels, so it tries to build and never finishes.

**Fix.** In `~/.hermes/config.yaml`:
```yaml
security:
  allow_lazy_installs: false
```

---

## 16. The Telegram bot answers intermittently

**Symptom.** Lost messages, double replies, erratic behaviour.

**Cause.** Two gateways running, both doing `getUpdates` with the same token.

**Fix**
```sh
ps | grep launch_gateway.py     # there should be at most one
ps | grep "hermes gateway"      # same
```
Kill the extra one with `kill <PID>` (the second column of `ps`). If you launched the launcher from
`UserBootscript` and also by hand, this is it.

---

## 17. `scp` does not work

**Symptom**
```
subsystem request failed on channel 0
lost connection
```

**Cause.** Haiku's `sshd` does not expose the `sftp` subsystem.

**Fix.** Pipes:
```sh
ssh -p 2225 user@IP 'cat > /boot/home/f.txt' < ./f.txt
ssh -p 2225 user@IP 'cat /boot/home/f.txt' > ./f.txt
```
And strip CRLF if the file went through Windows:
```sh
ssh -p 2225 user@IP 'sed "s/\r$//" > /boot/home/f.py' < ./f.py
```

---

## 18. A Python `--upgrade` breaks everything

**Symptom.** After updating `python3.14` with `pkgman`, `hermes` stops importing things.

**Cause.** The packages live in `/boot/system/non-packaged/lib/python3.14/site-packages`, sharing a
prefix with the system. An ABI or minor-version change leaves incompatible compiled modules (`.so`
files tagged `cpython-314`).

**Fix.** Do not upgrade Python without a plan. If you do, rebuild the three native packages
(`docs/03`) before trusting anything.
