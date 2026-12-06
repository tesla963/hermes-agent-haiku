# 03 · The three native dependencies

Hermes Agent declares 22 pure Python dependencies and three that carry compiled code:

| Package | Why there is no wheel | How it was solved |
|---|---|---|
| `pydantic` → `pydantic-core` | Rust (`maturin`); PyPI publishes no Haiku wheels | Built on the machine |
| `psutil` | C++ with a `setup.py` that **rejects Haiku** | psutil **6.0.0** + HaikuPorts patchset |
| `cryptography` | Rust + OpenSSL; requires OpenSSL 3 headers | `openssl3_devel` + a fake prefix |

None of the three has an official Haiku recipe on PyPI. This document is the recipe.

> **Order matters.** Install these three **before** `hermes-agent`. If you run
> `pip install hermes-agent` in one go, pip discovers `psutil` and dies with
> `platform haiku is not supported`, leaving the installation half-done.

---

## 3.1 `pydantic` (Rust, with maturin)

It is the simplest of the three: the build works, it just takes a while.

```sh
cd /boot/home
nohup pip3 install --root-user-action=ignore pydantic > /boot/home/pydantic.log 2>&1 &
echo PID=$!
```

Without `nohup ... &`, an SSH session that drops kills the build and you lose 10 minutes. Follow the
progress with:

```sh
tail -5 /boot/home/pydantic.log
```

When it finishes you should see a wheel tagged for Haiku:

```
Building wheel for pydantic-core (pyproject.toml): finished with status 'done'
Created wheel for pydantic-core:
  filename=pydantic_core-2.50.5-cp314-cp314-haiku_r1~beta6_x86_64.whl
Successfully installed pydantic-2.14.4 pydantic_core-2.50.5 typing-inspection-0.4.5
```

That `haiku_r1~beta6_x86_64` is the proof that it was built here and not downloaded from PyPI.

**Real verification** (`EXIT=0` is not enough):

```sh
python3 -c "from pydantic import BaseModel; \
class M(BaseModel):\
 n: int; \
print(M(n=5))"
```

It must print `n=5`. Also test the rejection path, because a model that accepts everything is not
validating:

```sh
python3 -c "from pydantic import BaseModel; \
class M(BaseModel):\
 n: int; \
M(n='not-a-number')"
```

It must raise `ValidationError`.

> **Shell detail.** On Haiku, `python3 -c` with a multi-line `class` raises `SyntaxError` if the
> indentation does not travel intact. Use `;` and `\` as above, or write a `.py` file and run it.
> If you see `SyntaxError: invalid syntax` on the `class` line, it is not pydantic: your shell ate
> the spaces.

---

## 3.2 `psutil` 6.0.0 with the HaikuPorts patchset

psutil's `setup.py` has a platform allowlist and Haiku is not on it:

```
error: subprocess-exited-with-error
  platform haiku is not supported
ERROR: Failed to build 'psutil' when getting requirements to build wheel
```

`psutil` **7.x does not work**: besides rejecting Haiku, 7.2 moved `_psutil_posix.c` and the
HaikuPorts patchset no longer applies. The combination that builds is **6.0.0 + patchset**.

The patchset is by François Revol, titled *"WIP: preliminary Haiku port"*, and it adds
`psutil/_psutil_haiku.cpp` and `psutil/_pshaiku.py`, while touching `setup.py`,
`_psutil_posix.c` and `__init__.py`.

### Exact steps (tested)

```sh
mkdir -p /boot/home/build && cd /boot/home/build

curl -sL -o psutil-6.0.0.tar.gz \
  https://files.pythonhosted.org/packages/source/p/psutil/psutil-6.0.0.tar.gz
tar xzf psutil-6.0.0.tar.gz

curl -sL -o psutil.patchset \
  https://raw.githubusercontent.com/haikuports/haikuports/master/dev-python/psutil/patches/psutil-6.0.0.patchset

cd psutil-6.0.0
git apply --check -p1 ../psutil.patchset && echo APPLY_OK
git apply -p1 ../psutil.patchset
```

`APPLY_OK` means the patch applies cleanly. If it does not appear, **do not continue**: check that
the tarball is exactly 6.0.0 and that the patchset comes from HaikuPorts `master`.

> **Haiku has no `patch`.** `command -v patch` returns nothing. There is no `untar` either; you use
> `tar xzf`. What does exist is `git`, and `git apply` works outside a repository.

### Build and install

```sh
cd /boot/home/build/psutil-6.0.0
nohup pip3 install --root-user-action=ignore . > /boot/home/psutil-build.log 2>&1 &
```

It compiles `_psutil_haiku.cpp`. When it finishes:

```
Successfully installed psutil-6.0.0
```

### Real verification

```sh
python3 -c "import psutil, psutil._psutil_haiku as m; \
print(psutil.__version__, psutil.cpu_count()); print(m.__file__)"
```

Observed output:

```
6.0.0 8
/boot/system/non-packaged/lib/python3.14/site-packages/psutil/_psutil_haiku.cpython-314.so
```

If `_psutil_haiku` does not exist, you installed the wrong psutil (probably the 7.x from PyPI or an
unpatched sdist).

### The pin that breaks (on purpose)

`hermes-agent` requires `psutil==7.2.2`. On Haiku that is **impossible**. The installation is done
with `--no-deps`, so pip does not try to enforce the pin and keeps version 6.0.0. Everything Hermes
uses from psutil (CPU, memory, processes, disk) is present in the 6.0.0 patchset.

---

## 3.3 `cryptography` (Rust + OpenSSL 3)

This is the most fragile build. Two chained problems:

1. `openssl-sys` (Rust crate) does not know Haiku and has no detector for it.
2. Haiku ships the **`pkgconfig` package empty**: the `.hpkg` exists, but there is **no**
   `pkg-config` binary. Confirmed: `command -v pkg-config` → nothing. So `openssl-sys` cannot ask
   for the paths.

Without OpenSSL 3 headers (HaikuPorts installs the 1.1.1w ones by default), the build fails. Check
what you have:

```sh
ls /boot/system/develop/headers/openssl/opensslv.h
grep OPENSSL_VERSION_TEXT /boot/system/develop/headers/openssl/opensslv.h
# # define OPENSSL_VERSION_TEXT "OpenSSL 3.5.9 29 Sep 2026"
```

If that says `1.1.1w`, you must **remove the 1.1 development package and install the 3 one**: both
packages provide `openssl_devel` and cannot coexist.

```sh
pkgman uninstall openssl_devel
pkgman install -y openssl3_devel
grep OPENSSL_VERSION_TEXT /boot/system/develop/headers/openssl/opensslv.h
# # define OPENSSL_VERSION_TEXT "OpenSSL 3.5.9 29 Sep 2026"
```

The **runtime** package `openssl-1.1.1w` can stay installed; the development one is what gets in the
way.

### The fake prefix

`openssl-sys` looks for a prefix containing `include/openssl` and `lib/libssl.so` /
`lib/libcrypto.so`, with the name **unversioned**. On Haiku those links only live in
`/boot/system/develop/lib`, which is why it is worth building a prefix of your own:

```sh
mkdir -p /boot/home/ossl/lib /boot/home/ossl/include
ln -s /boot/system/develop/headers/openssl /boot/home/ossl/include/openssl
ln -s /boot/system/lib/libssl.so.3    /boot/home/ossl/lib/libssl.so
ln -s /boot/system/lib/libcrypto.so.3 /boot/home/ossl/lib/libcrypto.so
```

Expected state:

```
/boot/home/ossl/lib/libssl.so    -> /boot/system/lib/libssl.so.3
/boot/home/ossl/lib/libcrypto.so -> /boot/system/lib/libcrypto.so.3
```

### Build

```sh
cd /boot/home
OPENSSL_DIR=/boot/home/ossl CARGO_PROFILE_RELEASE_LTO=false \
  nohup pip3 install --root-user-action=ignore cryptography > /boot/home/crypto.log 2>&1 &
```

`CARGO_PROFILE_RELEASE_LTO=false` matters: with LTO enabled the linker runs out of memory on 8–16
GB machines, and on Haiku the error shows up as a link step that never finishes.

When it finishes:

```
Building wheel for cryptography (pyproject.toml): finished with status 'done'
Created wheel for cryptography:
  filename=cryptography-51.0.1-cp314-abi3-haiku_r1~beta6_x86_64.whl
Successfully installed cffi-2.1.1 cryptography-51.0.1 pycparser-3.12
```

`cffi` does arrive as a prebuilt Haiku wheel (`cp314-cp314-haiku_r1~beta6_x86_64.whl`), so it does
not need compiling.

### Real verification

```sh
python3 -c "from cryptography.hazmat.primitives import hashes; \
from cryptography.hazmat.primitives.asymmetric import ec; \
k=ec.generate_private_key(ec.SECP256R1()); \
s=k.sign(b'hello', ec.ECDSA(hashes.SHA256())); print(len(s))"
```

It must print a length (≈70–72). If it fails while loading `_cffi_backend`, the problem is `cffi`;
if it fails with `libssl.so.3 not found`, the prefix is wrong.

---

## Summary of the final state

```
pydantic      2.14.4    (pydantic_core built here, wheel haiku_r1~beta6_x86_64)
psutil        6.0.0     (_psutil_haiku.so, HaikuPorts patchset)
cryptography  51.0.1    (built against OpenSSL 3.5.9)
cffi          2.1.1     (prebuilt wheel for Haiku)
pycparser     3.12      (pure)
```

With those five in place, `hermes-agent` can be installed with `--no-deps`.
