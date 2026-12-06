#!/bin/bash
# verify.sh - Installation check for Hermes Agent on Haiku OS.
#
# READ-ONLY: it does not install, modify or reboot anything.
# Usage:  bash /boot/home/verify.sh
# Output: OK / FAIL lines, and exit code 1 if anything fails.

ok=0
fail=0

pass() { printf 'OK     %s\n' "$1"; ok=$((ok + 1)); }
fail_msg() { printf 'FAIL   %s\n' "$1"; fail=$((fail + 1)); }

# chk "description" command [args...]
chk() {
    desc="$1"; shift
    if "$@" >/dev/null 2>&1; then pass "$desc"; else fail_msg "$desc"; fi
}

# chkout "description" command [args...]   (shows the output)
chkout() {
    desc="$1"; shift
    if out=$("$@" 2>&1); then
        pass "$desc"
        printf '       %s\n' "$(printf '%s' "$out" | head -1)"
    else
        fail_msg "$desc"
        [ -n "$out" ] && printf '       %s\n' "$(printf '%s' "$out" | head -1)"
    fi
}

echo "=== System ==="
chkout "Haiku detected" uname -s
chkout "x86_64 architecture" uname -m
chkout "Python 3" python3 -V

echo
echo "=== Toolchain ==="
chkout "gcc" gcc --version
chkout "make" make --version
chkout "pip" python3 -m pip -V
chkout "rustc (needed by cryptography/pydantic-core)" rustc --version

# The compiler must compile AND run: a --version does not prove the startup objects.
tmpbin=/tmp/verify_$$.bin
printf 'int main(void){return 7;}\n' > /tmp/verify_$$.c
if gcc /tmp/verify_$$.c -o "$tmpbin" >/dev/null 2>&1; then
    "$tmpbin" >/dev/null 2>&1
    if [ $? -eq 7 ]; then
        pass "gcc compiles and runs (missing haiku_devel if this fails)"
    else
        fail_msg "gcc compiles but the binary does not run correctly"
    fi
else
    fail_msg "gcc does not link (check haiku_devel and the reboot)"
fi

echo
echo "=== Native dependencies ==="
chkout "pydantic imports" python3 -c "import pydantic; print('pydantic ' + pydantic.VERSION)"
chkout "pydantic_core imports" python3 -c "import pydantic_core; print('pydantic_core OK')"
chkout "psutil imports" python3 -c "import psutil; print('psutil ' + psutil.__version__)"
chkout "psutil is the Haiku build (_psutil_haiku)" python3 -c "import psutil._psutil_haiku as m; print(m.__file__)"
chkout "cryptography imports" python3 -c "import cryptography; print('cryptography ' + cryptography.__version__)"
chkout "cryptography signs (real crypto test)" python3 -c "from cryptography.hazmat.primitives import hashes; from cryptography.hazmat.primitives.asymmetric import ec; k=ec.generate_private_key(ec.SECP256R1()); s=k.sign(b'hello', ec.ECDSA(hashes.SHA256())); print('signature of %d bytes' % len(s))"

# pydantic must reject invalid data: accepting everything is not validating.
if python3 -c "from pydantic import BaseModel, ValidationError
class M(BaseModel):
    n: int
M(n='junk')" >/dev/null 2>&1; then
    fail_msg "pydantic accepts invalid data (not validating)"
else
    pass "pydantic validates (rejects invalid data)"
fi

echo
echo "=== Hermes Agent ==="
if command -v hermes >/dev/null 2>&1; then
    pass "hermes binary in PATH"
    chkout "hermes --version" hermes --version
else
    fail_msg "hermes binary not found in PATH"
fi

echo
echo "=== Gateway ==="
if hermes gateway status 2>&1 | grep -qi "running"; then
    pass "gateway running"
    hermes gateway status 2>&1 | head -2 | sed 's/^/       /'
else
    fail_msg "gateway is not running"
fi

# Accepts both the current name and the older Spanish one (lanzar_gateway.py), so the
# check also works on installations made before the repository was translated.
if ps 2>/dev/null | grep -v grep | grep -q -E "launch_gateway\.py|lanzar_gateway\.py"; then
    pass "launcher (launch_gateway.py) present"
else
    fail_msg "launcher missing: the gateway will not survive the next reboot"
fi

if grep -q -E "launch_gateway\.py|lanzar_gateway\.py" "$HOME/config/settings/boot/UserBootscript" 2>/dev/null; then
    pass "UserBootscript hooks the launcher"
else
    fail_msg "UserBootscript does not mention launch_gateway.py"
fi

echo
echo "=== Summary ==="
printf '%d OK, %d FAIL\n' "$ok" "$fail"

# remove our own temporary files only
[ -f /tmp/verify_$$.c ] && rm -f /tmp/verify_$$.c
[ -f "$tmpbin" ] && rm -f "$tmpbin"

[ "$fail" -eq 0 ] || exit 1
exit 0
