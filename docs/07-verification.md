# 07 · Verification

An installation is not ready because `pip` said `Successfully installed`. It is ready when you run
something and it answers.

## Automated check

```sh
bash /boot/home/verify.sh
```

The script (`scripts/verify.sh`) walks through system, toolchain, the three native dependencies, the
Hermes package and the gateway, and prints `OK`/`FAIL` per line. Its exit code is 0 only if
everything passes.

## Manual check, in order

### 1. The system is what you think it is

```sh
uname -a
# Haiku shredder R1~beta6 hrev59866+101 ... x86_64 x86_64 Haiku
python3 -V
# Python 3.14.7
```

### 2. The compiler compiles **and runs**

```sh
printf 'int main(){return 7;}\n' > /tmp/t.c
gcc /tmp/t.c -o /tmp/t && /tmp/t; echo $?
# 7
```

### 3. The three native packages are really there

```sh
python3 -c "import pydantic; print('pydantic', pydantic.VERSION)"
python3 -c "import psutil, psutil._psutil_haiku as m; print('psutil', psutil.__version__, m.__file__)"
python3 -c "import cryptography; print('cryptography', cryptography.__version__)"
```

What you should see:

```
pydantic 2.14.4
psutil 6.0.0
cryptography 51.0.1
```

And that the compiled modules are Haiku ones:

```sh
ls /boot/system/non-packaged/lib/python3.14/site-packages/psutil/*.so
# _psutil_haiku.cpython-314.so

python3 -m pip show cryptography | grep -i location
```

### 4. A pydantic model validates (accepts and rejects)

```sh
printf 'from pydantic import BaseModel, ValidationError\n\
class M(BaseModel):\n    n: int\n\
print("accepts:", M(n=5))\n\
try:\n    M(n="junk")\nexcept ValidationError:\n    print("rejects: OK")\n' > /tmp/pv.py
python3 /tmp/pv.py
```

It must print `accepts: n=5` and `rejects: OK`. If it accepts the junk, the `pydantic_core` you
installed is not the one built here.

### 5. Hermes exists and identifies itself

```sh
which hermes
/boot/system/non-packaged/bin/hermes --version
```

### 6. Hermes talks to a model (the test that really matters)

```sh
hermes -z "reply only: hello from Haiku"
```

If it answers, there is network, a key and a provider. If it fails here, the problem is no longer
Haiku: it is configuration (`~/.hermes/.env`, `model.default`, `model.provider`).

### 7. The gateway survives

```sh
hermes gateway status
# ✓ Gateway is running (PID: N)

shutdown -r -q     # and when it comes back, WITHOUT touching anything:
hermes gateway status
# ✓ Gateway is running (PID: N+1)   ← a different PID
```

### 8. The launcher retries

```sh
grep launcher ~/.hermes/gateway.log | tail -3
```

There must be at least one `network ready after N attempt(s)`. If you kill the gateway and wait a
minute, `gateway exited (status=...); retrying in 60s` and a new PID must appear.

## Quick reference table

| Check | Command | Expected |
|---|---|---|
| System | `uname -a` | `Haiku ... x86_64` |
| Python | `python3 -V` | 3.14.x |
| gcc | `gcc --version` | 15.3.0 |
| Rust | `rustc --version` | 1.94.x |
| pip | `python3 -m pip -V` | 26.x |
| pydantic | `python3 -c "import pydantic;print(pydantic.VERSION)"` | 2.14.4 |
| psutil | `python3 -c "import psutil;print(psutil.__version__)"` | 6.0.0 |
| cryptography | `python3 -c "import cryptography;print(cryptography.__version__)"` | 51.0.1 |
| Hermes | `hermes --version` | v0.15.2 |
| Gateway | `hermes gateway status` | running |
| Launcher | `ps \| grep launch_gateway.py` | one PID |

## What is still missing (open work)

This repository documents a working installation, not a finished installer. Pending:

1. **A single-pass installer.** Today it is ~8 manual blocks with decisions (psutil patch, OpenSSL
   prefix). An idempotent `install.sh` is entirely feasible: the commands are already tested in
   order.
2. **Prebuilt wheels.** Publishing the three `.whl` files (`haiku_r1~beta6_x86_64`) would save the
   ~15 minutes of compilation and the Rust toolchain.
3. **A HaikuPorts recipe.** The canonical route: a `hermes_agent` package with its dependencies, so
   that `pkgman install hermes_agent` does the job.
4. **Testing new Hermes versions.** The port is tied to 0.15.2; every release may move pins or
   dependencies.
5. **`psutil` 7.x.** Port the 6.0.0 patchset to the new layout and submit it to HaikuPorts.

If you make progress on any of those, an *issue* with the real output from your machine is welcome.
