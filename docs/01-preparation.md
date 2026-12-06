# 01 · Preparing the system

## Requirements

| Requirement | Minimum | Notes |
|---|---|---|
| Architecture | `x86_64` | The wheels produced here are `haiku_r1~beta6_x86_64` |
| Haiku | R1/beta6 `hrev59866+101` | The version used here; older builds may not ship Python 3.14 |
| RAM | 2 GB | Building `pydantic-core` with Rust is hungry; 8 GB is comfortable |
| Free disk | ~2 GB | `psutil` sources, cargo cache, wheels |
| Network | Internet access | `pkgman` (HaikuPorts), PyPI, crates.io |
| Access | Local keyboard or SSH | This takes a while: SSH from another machine is better |

Start by checking where you stand:

```sh
uname -a
# Haiku shredder R1~beta6 hrev59866+101 Nov 13 2026 16:49 x86_64 x86_64 Haiku

python3 -V
# Python 3.14.7

free -h
df -h /boot
```

## Enable SSH (recommended)

Haiku ships `sshd` by default. Working over SSH is more comfortable with no GUI in the way: you can
start long builds in the background and reconnect.

Create your own configuration so you do not touch the system one:

```sh
mkdir -p ~/.ssh
cat > ~/.ssh/sshd_config <<'EOF'
Port 2225
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
AuthorizedKeysFile /boot/home/.ssh/authorized_keys
EOF
chmod 700 ~/.ssh
chmod 600 ~/.ssh/authorized_keys
```

Start it by hand the first time:

```sh
/boot/system/bin/sshd -f /boot/home/.ssh/sshd_config -E /boot/home/.ssh/sshd-boot.log
```

And to survive reboots, at the end of `~/config/settings/boot/UserBootscript`:

```sh
# SSH
sleep 3
/boot/system/bin/sshd -f /boot/home/.ssh/sshd_config -E /boot/home/.ssh/sshd-boot.log &
```

> **Always back up that file before editing it.** It is a boot script: if you leave it invalid, the
> system boots but your services do not.
> ```sh
> cp ~/config/settings/boot/UserBootscript ~/config/settings/boot/UserBootscript.bak-$(date +%Y%m%d)
> ```

## The account and the paths

On Haiku your home directory is `/boot/home` (not `/home/user`). All the work here was done as the
normal `user` account, without `sudo` at any point:

- System packages: `pkgman install` (no root required, it is transactional).
- Python packages: `pip` installs into
  `/boot/system/non-packaged/lib/python3.14/site-packages`.
- Hermes configuration: `/boot/home/.hermes/` (`HERMES_HOME`).

## Moving files: `scp` does not work

Haiku's `sshd` does not enable the `sftp` subsystem, so `scp` dies with:

```
subsystem request failed on channel 0
```

Everything is transferred over an SSH pipe:

```sh
# Mac/Linux → Haiku
ssh -p 2225 user@IP 'cat > /boot/home/file.py' < ./file.py

# Haiku → Mac/Linux
ssh -p 2225 user@IP 'cat /boot/home/file.log' > ./file.log
```

If the file came from Windows or passed through an editor that uses CRLF, strip the carriage
returns on the destination, or the remote shell chokes on it:

```sh
ssh -p 2225 user@IP 'sed "s/\r$//" > /boot/home/file.py' < ./file.py
```

## Final check before you start

```sh
gcc --version        # if this fails, the toolchain is missing → docs/02
python3 -m pip -V    # if this fails, pip is missing        → docs/02
ping -c 2 pypi.org   # if this fails, nothing can be downloaded
```

With those three green, move on to the toolchain.
