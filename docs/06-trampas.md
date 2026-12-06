# 06 · Las trampas, una por una

Todo lo de aquí se encontró a golpes. Cada trampa trae **síntoma real**, **causa** y
**arreglo**. Si algo te falla, busca tu mensaje de error en esta página antes de improvisar.

---

## 1. `pkgman` se queda colgado en `Applying changes`

**Síntoma**
```
[system]  Applying changes ...
```
…y no termina nunca. Sin error, sin timeout.

**Causa.** Falta el directorio de estado del `package_daemon`; el log del sistema dice
`Failed to open packages activation file`.

**Arreglo**
```sh
mkdir -p /boot/home/config/packages/administrative
```

---

## 2. El `.hpkg` existe pero está desactivado

**Síntoma**
```
The to be activated package 'gcc-15.3.0.hpkg' does already exist
```
o vuelve a colgarse en `Applying changes`.

**Causa.** El archivo está en `/boot/system/packages` pero no figura en
`administrative/activated-packages`.

**Arreglo.** Reinstala, y hazlo **de uno en uno**. Instalar varios paquetes en una sola
transacción dispara otra vez el cuelgue.
```sh
pkgman install -y binutils
pkgman install -y mpc
pkgman install -y gcc
```

---

## 3. `cannot find crti.o`

**Síntoma.** Cualquier compilación muere al enlazar:
```
/boot/system/develop/lib/crti.o: no such file
```

**Causa.** Falta `haiku_devel` (o se instaló y no se reinició).

**Arreglo**
```sh
pkgman install -y haiku_devel
shutdown -r -q
```

`haiku_devel` además actualiza el paquete base `haiku` (de `hrev59866+79` a `+101`), así que
el reinicio no es opcional.

---

## 4. `shutdown -r now` no reinicia

**Síntoma.** Imprime el *usage* de `shutdown` y se queda como si nada.

**Causa.** La sintaxis de Haiku no acepta `now`.

**Arreglo**
```sh
shutdown -r -q
```

---

## 5. No hay `pip`

**Síntoma**
```
python3: No module named pip
```

**Causa.** HaikuPorts no empaqueta pip para 3.14.

**Arreglo**
```sh
python3 -m ensurepip
```

---

## 6. No hay `patch`, no hay `untar`, no hay `pgrep` ni `pkill`

**Síntoma**
```
/bin/sh: patch: command not found
/bin/sh: pgrep: command not found
```

**Causa.** Haiku no incluye `patch(1)`, `untar(1)`, `pgrep(1)` ni `pkill(1)`.

**Arreglo.** Usa `git apply` para parches, `tar xzf` para tarballs, y para procesos `ps` o
`pidof`. Comprobado en el equipo:
```
tar      /boot/system/bin/tar
curl     /boot/system/bin/curl
git      /boot/system/bin/git
pidof    /boot/system/bin/pidof
patch    NO
untar    NO
pgrep    NO
pkill    NO
```

Para matar por nombre, `pidof <programa>` (busca el binario, no la línea de comandos) o
`ps | grep patron` y toma la segunda columna.

---

## 7. `pkg-config` no existe (aunque el paquete esté instalado)

**Síntoma.** Un build de Rust o C dice `pkg-config command could not be found`, pero
`pkgman search pkgconfig` muestra que está instalado.

**Causa.** El paquete `pkgconfig` de HaikuPorts se instala **vacío**: no trae el binario.

**Arreglo.** No pelees con `pkg-config`: pasa las rutas a mano (`OPENSSL_DIR`, `CFLAGS`,
`LDFLAGS`). Es lo que se hizo con `cryptography`.

---

## 8. `platform haiku is not supported` (psutil)

**Síntoma**
```
error: subprocess-exited-with-error
  platform haiku is not supported
ERROR: Failed to build 'psutil' when getting requirements to build wheel
```

**Causa.** El `setup.py` de psutil 7.x tiene lista blanca de plataformas.

**Arreglo.** No es un problema de flags: hay que usar **6.0.0 con el patchset de HaikuPorts**.
Ver `docs/03`, sección 3.2.

> Ojo: en Haiku tampoco hay `pgrep`. Para saber qué está corriendo, `ps | grep patron`.

---

## 9. El patchset de psutil no aplica

**Síntoma.** `git apply --check` falla con hunks rechazados.

**Causa.** Estás usando psutil 7.x. En 7.2, `_psutil_posix.c` se movió y el patchset (escrito
para 6.0.0) ya no coincide.

**Arreglo.** Vuelve a 6.0.0 exacto:
```sh
curl -sL -o psutil-6.0.0.tar.gz \
  https://files.pythonhosted.org/packages/source/p/psutil/psutil-6.0.0.tar.gz
git apply --check -p1 ../psutil.patchset && echo APPLY_OK
```

---

## 10. `SyntaxError` al probar pydantic con `python3 -c`

**Síntoma**
```
  File "<string>", line 1
    class M(BaseModel):
         ^
SyntaxError: invalid syntax
```

**Causa.** No es pydantic: la shell se comió la indentación de un bloque multilínea.

**Arreglo.** Una línea con `;` y `\`, o mejor escribe un `.py`:
```sh
printf 'from pydantic import BaseModel\nclass M(BaseModel):\n    n: int\nprint(M(n=5))\n' > /tmp/t.py
python3 /tmp/t.py
```

---

## 11. `cryptography` no encuentra OpenSSL

**Síntoma**
```
error: failed to run custom build command for `openssl-sys`
Could not find directory of OpenSSL installation
```

**Causa.** `openssl-sys` no conoce Haiku y no hay `pkg-config`; además los headers que instala
HaikuPorts por defecto son de la 1.1.1w.

**Arreglo.** `pkgman install -y openssl3_devel` + un prefijo propio con `include/openssl`,
`lib/libssl.so` y `lib/libcrypto.so` sin versión, exportado como `OPENSSL_DIR`. Ver `docs/03`,
sección 3.3.

---

## 12. El enlace de Rust nunca termina (LTO)

**Síntoma.** El build de `cryptography` pasa de la compilación al enlace y ahí se queda
minutos y minutos, a veces muere el proceso sin mensaje claro.

**Causa.** LTO en release con poca RAM.

**Arreglo**
```sh
CARGO_PROFILE_RELEASE_LTO=false pip3 install --root-user-action=ignore cryptography
```

---

## 13. El gateway muere al cerrar el SSH

**Síntoma.** Lanzas `nohup hermes gateway run --no-supervise &`, aparece el banner, cierras la
sesión y el gateway desaparece.

**Causa.** El `sshd` de Haiku manda `SIGTERM` al grupo de procesos de la sesión. `nohup` ignora
`SIGHUP`, no `SIGTERM`. No hay `setsid` ni `daemon` en Haiku.

**Arreglo.** Doble `fork()` + `os.setsid()` desde Python
([`scripts/lanzar_gateway.py`](../scripts/lanzar_gateway.py)).

---

## 14. `hermes gateway install` falla

**Síntoma**
```
Error: unsupported_supervisor_platform
```

**Causa.** Hermes busca systemd o launchd. Haiku no tiene ninguno.

**Arreglo.** No lo uses. `hermes gateway run --no-supervise` desde el lanzador y
`UserBootscript` para el arranque (`docs/05`).

---

## 15. Hermes intenta instalar cosas y se queda esperando

**Síntoma.** Una herramienta falta, Hermes anuncia que va a instalar dependencias y el turno se
queda colgado hasta el timeout.

**Causa.** `security.allow_lazy_installs` está activo y usa `uv`; en Haiku no hay `uv` ni
wheels, así que intenta compilar y no termina.

**Arreglo.** En `~/.hermes/config.yaml`:
```yaml
security:
  allow_lazy_installs: false
```

---

## 16. El bot de Telegram responde a ratos

**Síntoma.** Mensajes que se pierden, respuestas dobles, comportamiento errático.

**Causa.** Dos gateways corriendo, ambos haciendo `getUpdates` con el mismo token.

**Arreglo**
```sh
ps | grep lanzar_gateway.py     # debe haber como máximo uno
ps | grep "hermes gateway"      # idem
```
Mata el sobrante con `kill <PID>` (la segunda columna de `ps`). Si lanzaste el lanzador desde
`UserBootscript` y además a mano, es esto.

---

## 17. `scp` no funciona

**Síntoma**
```
subsystem request failed on channel 0
lost connection
```

**Causa.** El `sshd` de Haiku no expone el subsistema `sftp`.

**Arreglo.** Tuberías:
```sh
ssh -p 2225 user@IP 'cat > /boot/home/f.txt' < ./f.txt
ssh -p 2225 user@IP 'cat /boot/home/f.txt' > ./f.txt
```
Y limpia CRLF si el archivo pasó por Windows:
```sh
ssh -p 2225 user@IP 'sed "s/\r$//" > /boot/home/f.py' < ./f.py
```

---

## 18. Un `--upgrade` de Python deja todo roto

**Síntoma.** Después de actualizar `python3.14` con `pkgman`, `hermes` deja de importar cosas.

**Causa.** Los paquetes viven en
`/boot/system/non-packaged/lib/python3.14/site-packages`, compartiendo prefijo con el sistema.
Un cambio de ABI o de versión menor deja módulos compilados incompatibles (`.so` con
`cpython-314`).

**Arreglo.** No actualices Python sin plan. Si lo haces, reconstruye las tres nativas
(`docs/03`) antes de dar nada por bueno.
