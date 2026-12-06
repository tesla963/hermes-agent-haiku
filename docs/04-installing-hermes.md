# 04 · Installing Hermes Agent

With the toolchain and the three native dependencies resolved (`docs/03`), the rest is
straightforward.

## 4.1 The package, without dependencies

```sh
pip3 install --root-user-action=ignore --no-deps hermes-agent
```

`--no-deps` is deliberate: if you let pip resolve, it will see `psutil==7.2.2` in the package's
`Requires` and try to build it, and it will fail. You already have a working `psutil`; do not touch
it.

`--root-user-action=ignore` silences pip's warning about installing outside a virtual environment.
There is no `venv` in this recipe on Haiku: it installs system-wide, in
`/boot/system/non-packaged`. That is a conscious decision, with the consequence that upgrading
Python through `pkgman` can leave the packages orphaned.

Check that the binary appeared:

```sh
ls /boot/system/non-packaged/bin | grep hermes
# hermes
hermes --version
```

At this point `hermes --version` may fail with `ModuleNotFoundError`. That is normal: half of its
dependencies are missing. Keep going.

## 4.2 The pure dependencies

There are 22 packages; none of them compiles. This command is verified against the machine (a
`pip install --dry-run` with the same list answers *Requirement already satisfied* for everything,
with no pending changes):

```sh
pip3 install --root-user-action=ignore \
  openai==2.24.0 \
  python-dotenv==1.2.2 \
  fire==0.7.1 \
  "httpx[socks]==0.28.1" \
  rich==14.3.3 \
  tenacity==9.1.4 \
  pyyaml==6.0.3 \
  ruamel.yaml==0.18.17 \
  requests==2.33.0 \
  jinja2==3.1.6 \
  prompt_toolkit==3.0.52 \
  croniter==6.0.0 \
  "PyJWT[crypto]==2.12.1" \
  "python-telegram-bot[webhooks]==22.6"
```

`python-telegram-bot` is only needed if you are going to use the Telegram gateway; it pulls in
`tornado`, `httpx` and `websockets`. `PyJWT[crypto]` reuses the `cryptography` you already built: if
pip tries to download another one, your build did not get registered.

Verify the set:

```sh
python3 -c "import openai, pydantic, psutil, cryptography, jwt, telegram, rich, httpx; \
print('imports OK')"

hermes --version
# Hermes Agent v0.15.2 (2026.5.29.2)
# Project: /boot/system/non-packaged/lib/python3.14/site-packages
# Python: 3.14.7
# OpenAI SDK: 2.24.0
```

> If `hermes --version` says `Update available`, do not upgrade blindly on Haiku: a new version may
> change pins or add native dependencies with no recipe. This port is tied to a specific version
> until someone tests it again.

## 4.3 Minimal configuration

Hermes creates `~/.hermes/` (on Haiku, `/boot/home/.hermes/`) on first run. If it does not exist:

```sh
hermes --help > /dev/null
ls -la ~/.hermes
```

### `config.yaml`

The minimum you must change is the model and **disable lazy installs**. That setting
(`security.allow_lazy_installs`) makes Hermes try to install tools with `uv` when something is
missing at runtime: on Haiku there is no `uv` and there are no wheels, so every attempt waits for a
build that never finishes.

```yaml
model:
  default: deepseek-flash
  provider: deepseek

security:
  allow_private_urls: false
  redact_secrets: true
  allow_lazy_installs: false
```

Change `model`/`provider` to the one you are actually going to use. If your provider needs its own
URL (local Ollama, for example), add it under `model`.

**Back it up before saving:**

```sh
cp ~/.hermes/config.yaml ~/.hermes/config.yaml.bak-$(date +%Y%m%d)
```

### `.env`

Credentials go in `~/.hermes/.env`, never in `config.yaml` and never in a repository:

```sh
umask 077
cat > ~/.hermes/.env <<'EOF'
DEEPSEEK_API_KEY=your_key_here
TELEGRAM_BOT_TOKEN=your_token_here
TELEGRAM_ALLOWED_USERS=123456789
EOF
chmod 600 ~/.hermes/.env
```

`TELEGRAM_ALLOWED_USERS` is the list of authorized `chat_id` values, comma-separated. **Without
that list, anyone who finds your bot can talk to your machine.**

## 4.4 First flight

```sh
hermes --version
hermes doctor        # if your version has it: checks python, paths and credentials

# a real turn, without the TUI
hermes -z "reply only: hello from Haiku"
```

`hermes -z` (or `hermes run`) executes one instruction and exits. It is the cleanest way to prove
that model, network and keys are working.

If it answers, the agent is operational. What is missing is surviving a reboot:
`docs/05-gateway-at-boot.md`.

## 4.5 What does not work on Haiku

| Feature | Status | Reason |
|---|---|---|
| `hermes gateway install` | **No** | `unsupported_supervisor_platform`: no systemd, no launchd |
| Supervised `hermes gateway start` | **No** | Same reason; use the launcher in `docs/05` |
| Lazy installs (`uv`) | **No** | No `uv`, no wheels for Haiku |
| Docker / Modal containers | **No** | No Docker on Haiku; the useful terminal backend is `local` |
| Local TTS with large models | With caveats | It works, but with no GPU (llvmpipe) it is slow |
| `scp` | **No** | `sshd` does not expose `sftp`; use SSH pipes |
