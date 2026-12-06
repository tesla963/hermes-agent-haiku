# 00 · History: how we got here

It was not a `pip install`. It was three days of work with several dead ends. This is the real
timeline, so whoever comes next does not repeat the long road.

## Background

The goal was to have a Hermes agent living **inside** Haiku: not driven from the Mac over SSH, but
running on the operating system itself, with its gateway, its tools and its memory. Haiku is
attractive for that because it is small, it boots in seconds, and it keeps the extended-attribute
model (BFS `xattr`) that no commercial system offers.

The problem is that Haiku is not on Hermes' platform list, and its Python ecosystem is small:
there is no packaged `pip`, there are no binary wheels for its native packages, and several Unix
build tools simply do not exist.

## Timeline

### 2026-12-01 · The VM first

Before touching hardware, Haiku R1/beta6 was set up in **QEMU** on the Mac (`x86_64` emulated on
ARM). The goal: find out whether the code compiled, without risking the ThinkPad.

Result: it does compile, but it is slow. A build that takes minutes natively cost tens of minutes
there. The VM was useful to discover the correct order of the dependencies, not to produce the
final installation.

### 2026-12-02 · First working Hermes (in the VM)

With 22 pure dependencies installed in a single pass (0 failures) and 9 native builds completed,
`hermes --help` answered inside the VM. That day it was proven that **the port was possible**; it
still had to become usable.

What remained was the provider: without a `.env` holding an API key, the agent starts but has
nobody to talk to.

### 2026-12-03 · The system moves to disk and to real hardware

Haiku was installed on a 238.5 GiB TOSHIBA SSD (BFS over the whole disk) that ended up in a
**ThinkPad T480s**. The stock `sshd` was enabled, SSH access for the assistant was set up on port
**2225**, and the daemon was started automatically from `UserBootscript`.

That same day `pydantic` was built natively: the wheel
`pydantic_core-2.50.5-cp314-cp314-haiku_r1~beta6_x86_64.whl` was produced in about 10 minutes on
8 threads, and `pydantic 2.14.4` validated correctly (accepts `5`, rejects `"not-a-number"` with
`ValidationError`). The test that accepts **and** rejects is the one that counts: an `EXIT=0`
proves nothing.

### 2026-12-05 · Full installation on native hardware

The real wall was not `pydantic`, it was `psutil`:

```
error: subprocess-exited-with-error
  platform haiku is not supported
ERROR: Failed to build 'psutil' when getting requirements to build wheel
```

`psutil` 7.x refuses to build on Haiku, and the HaikuPorts patchset was written for 6.0.0 (7.2
moved `_psutil_posix.c`). With `6.0.0` and the patchset applied using `git apply`, it compiled
`_psutil_haiku.cpp` and became operational (`cpu_count()`, `pids()`).

Then came `cryptography`: without OpenSSL 3 headers it fails, and `pkg-config` does not exist on
Haiku (the package installs empty). With `openssl3_devel` and a fake prefix (`OPENSSL_DIR`),
`cryptography 51.0.1` was built.

In the end:

```
$ hermes --version
Hermes Agent v0.15.2 (2026.5.29.2)
Python: 3.14.7
OpenAI SDK: 2.24.0
```

### 2026-12-05/06 · A gateway that survives a reboot

Last obstacle: getting the gateway to start by itself and **stay alive**. `hermes gateway start`
and `install` are useless (there is no systemd and no launchd). `nohup ... &` over SSH is not
enough either: `sshd` sends `SIGTERM` to the process group when the session closes, and the
gateway dies right after printing its banner.

The solution was a Python launcher with a double `fork()` + `os.setsid()`, which waits for the
network and restarts the gateway every 60 seconds if it dies. It was tested by rebooting the
machine (a new PID appears without touching anything) and by killing the process by hand (the
launcher revives it on its own).

## What we learned

| Lesson | Practical consequence |
|---|---|
| Testing in a VM first saves hardware | The dependency order was discovered without risking the machine |
| `EXIT=0` is not a verification | You have to import the module and exercise it |
| Official pins can be the enemy | `psutil==7.2.2` is impossible on Haiku; you must deviate |
| Haiku lacks the Unix tools you take for granted | No `patch`, no `setsid`, no working `scp`, no `pkg-config` |
| Boot is the real exam | A gateway that runs until the next reboot is not installed |

## State at the time of publishing this repository

- Hermes Agent 0.15.2 operational on native Haiku.
- Telegram gateway running, started from `UserBootscript`.
- Full toolchain (gcc, Rust, make, cmake, ninja) available for porting more things.
- Next on the team's list: a single-pass installer (see `docs/07-verification.md`, "What is still
  missing").
