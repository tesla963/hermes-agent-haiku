# 03 · Las tres dependencias nativas

Hermes Agent declara 22 dependencias Python puras y tres que traen código compilado:

| Paquete | Por qué no hay wheel | Cómo se resolvió |
|---|---|---|
| `pydantic` → `pydantic-core` | Rust (`maturin`); PyPI no publica wheels para Haiku | Compilado en el equipo |
| `psutil` | C++ con `setup.py` que **rechaza Haiku** | psutil **6.0.0** + patchset de HaikuPorts |
| `cryptography` | Rust + OpenSSL; exige headers de OpenSSL 3 | `openssl3_devel` + prefijo falso |

Ninguna de las tres tiene receta oficial para Haiku en PyPI. Este documento es la receta.

> **Orden importa.** Instala estas tres **antes** de `hermes-agent`. Si intentas
> `pip install hermes-agent` de una vez, pip descubre `psutil` y muere con
> `platform haiku is not supported`, dejando la instalación a medias.

---

## 3.1 `pydantic` (Rust, con maturin)

Es el más sencillo de los tres: el build funciona, solo tarda.

```sh
cd /boot/home
nohup pip3 install --root-user-action=ignore pydantic > /boot/home/pydantic.log 2>&1 &
echo PID=$!
```

Sin `nohup ... &`, un SSH que se corta mata la compilación y pierdes 10 minutos. Sigue el
progreso con:

```sh
tail -5 /boot/home/pydantic.log
```

Cuando termine debes ver un wheel con la etiqueta de Haiku:

```
Building wheel for pydantic-core (pyproject.toml): finished with status 'done'
Created wheel for pydantic-core:
  filename=pydantic_core-2.50.5-cp314-cp314-haiku_r1~beta6_x86_64.whl
Successfully installed pydantic-2.14.4 pydantic_core-2.50.5 typing-inspection-0.4.5
```

Ese `haiku_r1~beta6_x86_64` es la prueba de que se compiló aquí y no se bajó de PyPI.

**Verificación real** (no basta con `EXIT=0`):

```sh
python3 -c "from pydantic import BaseModel; \
class M(BaseModel):\
 n: int; \
print(M(n=5))"
```

Debe imprimir `n=5`. Prueba también el rechazo, porque un modelo que acepta todo no está
validando:

```sh
python3 -c "from pydantic import BaseModel; \
class M(BaseModel):\
 n: int; \
M(n='no-numero')"
```

Debe lanzar `ValidationError`.

> **Detalle de shells.** En Haiku, `python3 -c` con una `class` en varias líneas da
> `SyntaxError` si la indentación no viaja intacta. Usa `;` y `\` como arriba, o escribe un
> `.py` y ejecútalo. Si ves `SyntaxError: invalid syntax` en la línea de `class`, no es
> pydantic: es tu shell comiéndose los espacios.

---

## 3.2 `psutil` 6.0.0 con el patchset de HaikuPorts

El `setup.py` de psutil tiene una lista blanca de plataformas y Haiku no está:

```
error: subprocess-exited-with-error
  platform haiku is not supported
ERROR: Failed to build 'psutil' when getting requirements to build wheel
```

`psutil` **7.x no sirve**: además de rechazar Haiku, la 7.2 movió `_psutil_posix.c` y el
patchset de HaikuPorts ya no aplica. La combinación que compila es **6.0.0 + patchset**.

El patchset es de François Revol, se llama *«WIP: preliminary Haiku port»* y añade
`psutil/_psutil_haiku.cpp` y `psutil/_pshaiku.py`, además de tocar `setup.py`,
`_psutil_posix.c` y `__init__.py`.

### Pasos exactos (probados)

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

`APPLY_OK` significa que el parche entra limpio. Si no aparece, **no sigas**: revisa que el
tarball sea 6.0.0 exacto y que el patchset venga del `master` de HaikuPorts.

> **En Haiku no hay `patch`.** `command -v patch` devuelve nada. Tampoco hay `untar`; se usa
> `tar xzf`. Lo que sí existe es `git`, y `git apply` funciona fuera de un repositorio.

### Compilar e instalar

```sh
cd /boot/home/build/psutil-6.0.0
nohup pip3 install --root-user-action=ignore . > /boot/home/psutil-build.log 2>&1 &
```

Compila `_psutil_haiku.cpp`. Al terminar:

```
Successfully installed psutil-6.0.0
```

### Verificación real

```sh
python3 -c "import psutil, psutil._psutil_haiku as m; \
print(psutil.__version__, psutil.cpu_count()); print(m.__file__)"
```

Salida observada:

```
6.0.0 8
/boot/system/non-packaged/lib/python3.14/site-packages/psutil/_psutil_haiku.cpython-314.so
```

Si `_psutil_haiku` no existe, instalaste el psutil equivocado (probablemente el 7.x de PyPI o
un sdist sin parchear).

### El pin que se rompe (a propósito)

`hermes-agent` exige `psutil==7.2.2`. En Haiku **es imposible**. La instalación se hace con
`--no-deps`, así que pip no intenta imponer el pin y se queda el 6.0.0. Todo lo que Hermes usa
de psutil (CPU, memoria, procesos, disco) está en el patchset de 6.0.0.

---

## 3.3 `cryptography` (Rust + OpenSSL 3)

Es el build más frágil. Dos problemas encadenados:

1. `openssl-sys` (crate de Rust) no conoce Haiku y no tiene detector propio.
2. Haiku trae el paquete **`pkgconfig` vacío**: existe el `.hpkg`, pero **no** hay binario
   `pkg-config`. Confirmado: `command -v pkg-config` → nada. Así que `openssl-sys` no puede
   preguntar por las rutas.

Sin headers de OpenSSL 3 (HaikuPorts instala por defecto los de 1.1.1w), el build falla.
Comprueba qué tienes:

```sh
ls /boot/system/develop/headers/openssl/opensslv.h
grep OPENSSL_VERSION_TEXT /boot/system/develop/headers/openssl/opensslv.h
# # define OPENSSL_VERSION_TEXT "OpenSSL 3.5.9 29 Sep 2026"
```

Si eso dice `1.1.1w`, hay que **quitar el devel de la 1.1 e instalar el de la 3**: ambos
paquetes proveen `openssl_devel` y no pueden coexistir.

```sh
pkgman uninstall openssl_devel
pkgman install -y openssl3_devel
grep OPENSSL_VERSION_TEXT /boot/system/develop/headers/openssl/opensslv.h
# # define OPENSSL_VERSION_TEXT "OpenSSL 3.5.9 29 Sep 2026"
```

El paquete **runtime** `openssl-1.1.1w` puede quedarse instalado; el que estorba es el de
desarrollo.

### El prefijo falso

`openssl-sys` busca un prefijo con `include/openssl` y `lib/libssl.so` /
`lib/libcrypto.so`, con el nombre **sin versión**. En Haiku esos enlaces solo viven en
`/boot/system/develop/lib`, y por eso conviene fabricar un prefijo propio:

```sh
mkdir -p /boot/home/ossl/lib /boot/home/ossl/include
ln -s /boot/system/develop/headers/openssl /boot/home/ossl/include/openssl
ln -s /boot/system/lib/libssl.so.3    /boot/home/ossl/lib/libssl.so
ln -s /boot/system/lib/libcrypto.so.3 /boot/home/ossl/lib/libcrypto.so
```

Estado esperado:

```
/boot/home/ossl/lib/libssl.so    -> /boot/system/lib/libssl.so.3
/boot/home/ossl/lib/libcrypto.so -> /boot/system/lib/libcrypto.so.3
```

### Compilar

```sh
cd /boot/home
OPENSSL_DIR=/boot/home/ossl CARGO_PROFILE_RELEASE_LTO=false \
  nohup pip3 install --root-user-action=ignore cryptography > /boot/home/crypto.log 2>&1 &
```

`CARGO_PROFILE_RELEASE_LTO=false` es importante: con LTO activado el enlazador se queda sin
memoria en equipos de 8–16 GB, y en Haiku el error se ve como un enlace que nunca termina.

Cuando termine:

```
Building wheel for cryptography (pyproject.toml): finished with status 'done'
Created wheel for cryptography:
  filename=cryptography-51.0.1-cp314-abi3-haiku_r1~beta6_x86_64.whl
Successfully installed cffi-2.1.1 cryptography-51.0.1 pycparser-3.12
```

`cffi` sí llega como wheel precompilado para Haiku (`cp314-cp314-haiku_r1~beta6_x86_64.whl`),
no hace falta compilarlo.

### Verificación real

```sh
python3 -c "from cryptography.hazmat.primitives import hashes; \
from cryptography.hazmat.primitives.asymmetric import ec; \
k=ec.generate_private_key(ec.SECP256R1()); \
s=k.sign(b'hola', ec.ECDSA(hashes.SHA256())); print(len(s))"
```

Debe imprimir una longitud (≈70–72). Si falla al cargar `_cffi_backend`, el problema es
`cffi`; si falla con `libssl.so.3 not found`, el prefijo está mal armado.

---

## Resumen del estado final

```
pydantic      2.14.4    (pydantic_core compilado aquí, wheel haiku_r1~beta6_x86_64)
psutil        6.0.0     (_psutil_haiku.so, patchset de HaikuPorts)
cryptography  51.0.1    (compilado con OpenSSL 3.5.9)
cffi          2.1.1     (wheel precompilado para Haiku)
pycparser     3.12      (puro)
```

Con esas cinco en su lugar, `hermes-agent` sí se puede instalar con `--no-deps`.
