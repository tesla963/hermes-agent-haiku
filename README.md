# Hermes Agent on Haiku OS

A real, verified, step-by-step guide to installing **Hermes Agent** (Nous Research) on **Haiku OS**
without official support: what compiles, what breaks, what had to be patched, and how it ends up
running on its own when the machine boots.

> **Status: it works.** Verified on 2026-12-05 on native hardware (ThinkPad T480s), not inside a
> virtual machine. `hermes --version` answers, `hermes chat` runs real turns, and the Telegram
> gateway starts by itself on every boot.

---

## Measured result

| Item | Value |
|---|---|
| System | Haiku R1/beta6 `hrev59866+101`, `x86_64`, November 2026 |
| Machine | ThinkPad T480s (i7-8650U, 16 GB RAM), 238.5 GiB SSD with BFS |
| Hermes Agent | **v0.15.2** (`2026.5.29.2`) |
| Python | 3.14.7 (the HaikuPorts build, no pyenv, no venv) |
| Location | `/boot/system/non-packaged/bin/hermes` |
| Compiler | `gcc 15.3.0`, `make 4.4.1`, `binutils 2.46.1` |
| Rust | `rustc` / `cargo 1.94.1` |
| OpenSSL | `openssl3 3.5.9` + `openssl3_devel 3.5.9` |
| Dependencies | 22 pure Python packages + **3 native builds** |
| Gateway | running as its own process, started from `UserBootscript` |

---

## What is in this repository

| File | Contents |
|---|---|
| [`docs/00-history.md`](docs/00-history.md) | Timeline: from the VM to the T480s, with dates and results |
| [`docs/01-preparation.md`](docs/01-preparation.md) | Requirements, network, SSH and pre-flight checks |
| [`docs/02-toolchain.md`](docs/02-toolchain.md) | Native toolchain: `pkgman`, gcc, Rust, `haiku_devel` |
| [`docs/03-native-dependencies.md`](docs/03-native-dependencies.md) | `pydantic-core`, `psutil` and `cryptography` built on Haiku |
| [`docs/04-installing-hermes.md`](docs/04-installing-hermes.md) | Installing `hermes-agent` and its pure dependencies |
| [`docs/05-gateway-at-boot.md`](docs/05-gateway-at-boot.md) | Gateway without systemd or launchd: double fork + `UserBootscript` |
| [`docs/06-pitfalls.md`](docs/06-pitfalls.md) | The 18 traps that cost time, with symptom and fix |
| [`docs/07-verification.md`](docs/07-verification.md) | How to prove it really works |
| [`scripts/launch_gateway.py`](scripts/launch_gateway.py) | Launcher with double fork, network wait and restart loop |
| [`scripts/verify.sh`](scripts/verify.sh) | One-shot installation check |

---

## Quick path

If you already have Haiku with network and SSH, the whole sequence is below. Every block is
explained under `docs/`; **do not run it blind**: the details matter (especially the OpenSSL
ordering and the `psutil` pin).

```sh
# 1. Native toolchain
pkgman install -y rust_bin gcc make setuptools_python3.14 haiku_devel
shutdown -r -q          # haiku_devel updates the base package: a reboot is required

# 2. pip (HaikuPorts does not ship it)
python3 -m ensurepip

# 3. The three native dependencies (see docs/03)
pip3 install --root-user-action=ignore pydantic       # builds pydantic-core with maturin
# psutil 6.0.0 + HaikuPorts patchset (git apply)
# cryptography with OPENSSL_DIR pointing at a private prefix

# 4. Hermes and its pure dependencies
pip3 install --root-user-action=ignore --no-deps hermes-agent
pip3 install --root-user-action=ignore openai==2.24.0 python-dotenv==1.2.2 fire==0.7.1 \
  "httpx[socks]==0.28.1" rich==14.3.3 tenacity==9.1.4 pyyaml==6.0.3 ruamel.yaml==0.18.17 \
  requests==2.33.0 jinja2==3.1.6 prompt_toolkit==3.0.52 croniter==6.0.0 "PyJWT[crypto]==2.12.1"

# 5. The minimal configuration Hermes needs on Haiku
#    ~/.hermes/config.yaml
#    security:
#      allow_lazy_installs: false

# 6. Verify
hermes --version
```

---

## The four walls (summary)

1. **`pydantic` does not exist for Haiku.** You build it: `pydantic-core` is Rust and drags in
   `maturin`. It takes about 10 minutes on 8 threads. It works.
2. **`psutil` refuses Haiku by design.** Its `setup.py` aborts with
   `platform haiku is not supported`. Version 7.x also moved `_psutil_posix.c`, so the HaikuPorts
   patchset no longer applies. The path that works is **6.0.0 + the patchset applied with
   `git apply`** (Haiku has no `patch`).
3. **`cryptography` needs OpenSSL 3.** HaikuPorts installs **1.1.1w** headers by default, and the
   `pkgconfig` package ships **empty** (no `pkg-config` binary), so `openssl-sys` finds nothing.
   Solved with `openssl3_devel` and a fake prefix built from symlinks.
4. **There is no service supervisor.** `hermes gateway install` dies with
   `unsupported_supervisor_platform`. There is also no `setsid` or `daemon`, and `nohup ... &`
   over SSH dies when `sshd` closes the session. Solved with a small Python launcher that does a
   double fork + `os.setsid()`, called from `UserBootscript`.

---

## Honest warnings

- **This is not a platform supported by Nous Research.** It is field work: if a future Hermes
  release changes its pins or imports, something may break.
- **Two package pins were ignored on purpose.** `hermes-agent` asks for `pydantic==2.13.4` and
  `psutil==7.2.2`; this installation runs `pydantic 2.14.4` and `psutil 6.0.0` because the pinned
  versions do not build on Haiku. It works, but it is a deliberate deviation from the official
  `requirements`, and it is documented as such.
- **No GPU.** Haiku runs on `llvmpipe` (Mesa 22, OpenGL 4.5 in software). Hermes is a text agent,
  so it does not care, but anything graphical will be slow.
- **System-wide installation.** `pip` writes to
  `/boot/system/non-packaged/lib/python3.14/site-packages`. There is no venv in this recipe: a
  Python upgrade from HaikuPorts can leave the packages orphaned.
- **Secrets never belong in the repository.** The bot token and API keys live in
  `/boot/home/.hermes/.env` with `chmod 600`.

---

## How this was done

The process was not linear. The first installation was done inside a Haiku VM under QEMU on Apple
Silicon (slow, roughly 31×), and once it was clear that things compiled, the work moved to the
ThinkPad with native Haiku. The details, including the exact errors and their messages, are in
[`docs/00-history.md`](docs/00-history.md) and [`docs/06-pitfalls.md`](docs/06-pitfalls.md).

The documentation was written **after** everything worked, checking every claim against the
running system (`uname -a`, `pip list`, `hermes --version`, `gateway status`), not against what we
believed we had done.

---

## Credits and license

- [Hermes Agent](https://github.com/NousResearch/hermes-agent) is by **Nous Research**.
- [Haiku OS](https://www.haiku-os.org/) is a free operating system, compatible with BeOS.
- The text and scripts in this repository are released under **MIT** (see [`LICENSE`](LICENSE)).
- The `psutil` patches belong to the **HaikuPorts** project and keep their license. Ownership and
  attribution details are in [`NOTICE.md`](NOTICE.md).

If this helped and you want to contribute a correction, open an *issue* with the real output from
your machine.
