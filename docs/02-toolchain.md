# 02 · Native toolchain

Haiku R1/beta6 ships Python 3.14 and OpenSSH, but it does **not** ship `pip`, `gcc`, Rust, or a
working `pkg-config`. Hermes needs to build three native modules, so the toolchain is mandatory.

```sh
pkgman install -y rust_bin gcc make setuptools_python3.14 haiku_devel
```

That pulls in everything else as a dependency: `binutils 2.46.1`, `gmp`, `mpfr`, `mpc`,
`gcc_syslibs`, `makefile_engine`.

## Trap #1: `pkgman` hangs at `Applying changes`

**Symptom.** The command prints:

```
[system]  Applying changes ...
```

and stays there forever. No error, no timeout, the package is never activated.

**Cause.** The directory where the `package_daemon` keeps user volume state is missing:

```
Failed to open packages activation file
```

**Fix.**

```sh
mkdir -p /boot/home/config/packages/administrative
```

Then run the `pkgman install` again.

## Trap #2: the `.hpkg` is there but deactivated

**Symptom.** `pkgman install X` answers:

```
The to be activated package 'X.hpkg' does already exist
```

or hangs again at `Applying changes`.

**Diagnosis.** The file exists in `/boot/system/packages`, but it is **not** listed among the
activated packages:

```sh
ls /boot/system/packages | grep X
grep X /boot/system/packages/administrative/activated-packages
```

**Fix.** That `.hpkg` has to be removed from `/boot/system/packages` and the package reinstalled.
And there is a second rule learned the hard way: **install one at a time**. Installing several
packages in a single transaction hangs again.

```sh
pkgman install -y binutils
pkgman install -y mpc
pkgman install -y gcc
```

## Trap #3: `haiku_devel` requires a reboot

`haiku_devel` provides the startup objects gcc needs in order to link (`crti.o`, `start_dyn.o`,
`init_term_dyn.o`). Without them, any build ends with:

```
cannot find crti.o
```

When you install it, `pkgman` warns: **`A reboot is necessary`**. It is not optional. There is also
a detail: `haiku_devel` pulls the base `haiku` package from `hrev59866+79` up to `+101`, so after
the reboot `uname -a` changes.

The correct reboot command is:

```sh
shutdown -r -q
```

`shutdown -r now` prints the usage message and **does not reboot**. It is easy to sit waiting for
a reboot that never happens.

## pip: there is no package, you generate it

HaikuPorts does not package `pip` for Python 3.14. `ensurepip` creates it, since it carries pip and
setuptools embedded:

```sh
python3 -m ensurepip
# → pip 26.2.1 on Python 3.14.7
```

Verify:

```sh
python3 -m pip -V
```

## Mandatory compiler verification

Do not trust that `pkgman` said yes. Compile and **run** something:

```sh
printf 'int main(){return 7;}\n' > /boot/home/t.c
gcc /boot/home/t.c -o /boot/home/t && /boot/home/t; echo $?
```

It must print **7**. If it prints `cannot find crti.o`, you are missing `haiku_devel` or the
reboot.

## Toolchain left available

| Tool | Verified version |
|---|---|
| `gcc` | 15.3.0 (2026_10_11) |
| `make` | GNU Make 4.4.1 |
| `binutils` | 2.46.1 |
| `rustc` / `cargo` | 1.94.1 |
| `cmake` | 4.5.0 (if you need it: `pkgman install cmake`) |
| `ninja` | 1.13.2 (`pkgman install ninja`) |
| `python3` | 3.14.7 |
| `pip` | 26.2.1 |

With that you can compile Rust and C. That is what makes the rest of this guide possible.
