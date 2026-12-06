#!/bin/bash
# verificar.sh - Comprobacion de una instalacion de Hermes Agent en Haiku OS.
#
# Solo LEE el sistema: no instala, no modifica, no reinicia nada.
# Uso:   bash /boot/home/verificar.sh
# Salida: lineas OK / FALLA, y codigo de salida 1 si algo falla.

ok=0
fail=0

pass() { printf 'OK     %s\n' "$1"; ok=$((ok + 1)); }
bad()  { printf 'FALLA  %s\n' "$1"; fail=$((fail + 1)); }

# chk "descripcion" comando [args...]
chk() {
    desc="$1"; shift
    if "$@" >/dev/null 2>&1; then pass "$desc"; else bad "$desc"; fi
}

# chkout "descripcion" comando [args...]   (muestra la salida)
chkout() {
    desc="$1"; shift
    if out=$("$@" 2>&1); then
        pass "$desc"
        printf '       %s\n' "$(printf '%s' "$out" | head -1)"
    else
        bad "$desc"
        [ -n "$out" ] && printf '       %s\n' "$(printf '%s' "$out" | head -1)"
    fi
}

echo "=== Sistema ==="
chkout "Haiku detectado" uname -s
chkout "Arquitectura x86_64" uname -m
chkout "Python 3" python3 -V

echo
echo "=== Toolchain ==="
chkout "gcc" gcc --version
chkout "make" make --version
chkout "pip" python3 -m pip -V
chkout "rustc (necesario para cryptography/pydantic-core)" rustc --version

# El compilador tiene que compilar Y ejecutar: un --version no prueba los objetos de arranque.
tmpbin=/tmp/verificar_$$.bin
printf 'int main(void){return 7;}\n' > /tmp/verificar_$$.c
if gcc /tmp/verificar_$$.c -o "$tmpbin" >/dev/null 2>&1; then
    "$tmpbin" >/dev/null 2>&1
    if [ $? -eq 7 ]; then
        pass "gcc compila y ejecuta (falta haiku_devel si falla)"
    else
        bad "gcc compila pero el binario no corre bien"
    fi
else
    bad "gcc no enlaza (revisa haiku_devel y el reinicio)"
fi

echo
echo "=== Dependencias nativas ==="
chkout "pydantic importa" python3 -c "import pydantic; print('pydantic ' + pydantic.VERSION)"
chkout "pydantic_core importa" python3 -c "import pydantic_core; print('pydantic_core OK')"
chkout "psutil importa" python3 -c "import psutil; print('psutil ' + psutil.__version__)"
chkout "psutil nativo de Haiku (_psutil_haiku)" python3 -c "import psutil._psutil_haiku as m; print(m.__file__)"
chkout "cryptography importa" python3 -c "import cryptography; print('cryptography ' + cryptography.__version__)"
chkout "cryptography firma (prueba criptografica real)" python3 -c "from cryptography.hazmat.primitives import hashes; from cryptography.hazmat.primitives.asymmetric import ec; k=ec.generate_private_key(ec.SECP256R1()); s=k.sign(b'hola', ec.ECDSA(hashes.SHA256())); print('firma de %d bytes' % len(s))"

# pydantic debe rechazar lo invalido: aceptar todo no es validar.
if python3 -c "from pydantic import BaseModel, ValidationError
class M(BaseModel):
    n: int
M(n='basura')" >/dev/null 2>&1; then
    bad "pydantic acepta datos invalidos (no valida)"
else
    pass "pydantic valida (rechaza datos invalidos)"
fi

echo
echo "=== Hermes Agent ==="
if command -v hermes >/dev/null 2>&1; then
    pass "binario hermes en PATH"
    chkout "hermes --version" hermes --version
else
    bad "binario hermes no encontrado en PATH"
fi

echo
echo "=== Gateway ==="
if hermes gateway status 2>&1 | grep -qi "running"; then
    pass "gateway corriendo"
    hermes gateway status 2>&1 | head -2 | sed 's/^/       /'
else
    bad "gateway no esta corriendo"
fi

if ps 2>/dev/null | grep -v grep | grep -q "lanzar_gateway.py"; then
    pass "lanzador (lanzar_gateway.py) presente"
else
    bad "lanzador ausente: el gateway no sobrevivira al proximo reinicio"
fi

if grep -q "lanzar_gateway.py" "$HOME/config/settings/boot/UserBootscript" 2>/dev/null; then
    pass "UserBootscript engancha el lanzador"
else
    bad "UserBootscript no menciona lanzar_gateway.py"
fi

echo
echo "=== Resumen ==="
printf '%d OK, %d FALLA\n' "$ok" "$fail"

# limpieza de temporales (solo los de este script)
[ -f /tmp/verificar_$$.c ] && rm -f /tmp/verificar_$$.c
[ -f "$tmpbin" ] && rm -f "$tmpbin"

[ "$fail" -eq 0 ] || exit 1
exit 0
