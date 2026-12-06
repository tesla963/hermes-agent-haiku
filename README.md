# Hermes Agent en Haiku OS

Guía real, paso a paso, de cómo se instaló **Hermes Agent** (Nous Research) en **Haiku OS**
sin soporte oficial: qué compila, qué rompe, qué se parchó y cómo quedó corriendo solo al
arrancar el sistema.

> **Estado: funciona.** Verificado el 2026-12-05 en hardware nativo (ThinkPad T480s), no en
> una máquina virtual. `hermes --version` responde, `hermes chat` ejecuta turnos reales y el
> gateway de Telegram arranca solo en cada boot.

---

## Resultado medido

| Dato | Valor |
|---|---|
| Sistema | Haiku R1/beta6 `hrev59866+101`, `x86_64`, noviembre 2026 |
| Equipo | ThinkPad T480s (i7-8650U, 16 GB RAM), SSD 238,5 GiB con BFS |
| Hermes Agent | **v0.15.2** (`2026.5.29.2`) |
| Python | 3.14.7 (el de HaikuPorts, sin pyenv ni venv) |
| Ubicación | `/boot/system/non-packaged/bin/hermes` |
| Compilador | `gcc 15.3.0`, `make 4.4.1`, `binutils 2.46.1` |
| Rust | `rustc` / `cargo 1.94.1` |
| OpenSSL | `openssl3 3.5.9` + `openssl3_devel 3.5.9` |
| Dependencias | 22 paquetes Python puros + **3 compilaciones nativas** |
| Gateway | corriendo como proceso propio, lanzado en `UserBootscript` |

---

## Qué hay en este repositorio

| Archivo | Contenido |
|---|---|
| [`docs/00-historia.md`](docs/00-historia.md) | Cronología: de la VM al T480s, con fechas y resultados |
| [`docs/01-preparacion.md`](docs/01-preparacion.md) | Requisitos, red, SSH y comprobaciones previas |
| [`docs/02-toolchain.md`](docs/02-toolchain.md) | Toolchain nativo: `pkgman`, gcc, Rust, `haiku_devel` |
| [`docs/03-dependencias-nativas.md`](docs/03-dependencias-nativas.md) | `pydantic-core`, `psutil` y `cryptography` compilados en Haiku |
| [`docs/04-instalar-hermes.md`](docs/04-instalar-hermes.md) | Instalación de `hermes-agent` y sus dependencias puras |
| [`docs/05-gateway-al-arranque.md`](docs/05-gateway-al-arranque.md) | Gateway sin systemd ni launchd: doble fork + `UserBootscript` |
| [`docs/06-trampas.md`](docs/06-trampas.md) | Las 14 trampas que costaron tiempo, con síntoma y arreglo |
| [`docs/07-verificacion.md`](docs/07-verificacion.md) | Cómo comprobar que quedó bien de verdad |
| [`scripts/lanzar_gateway.py`](scripts/lanzar_gateway.py) | Lanzador con doble fork, espera de red y reintento |
| [`scripts/verificar.sh`](scripts/verificar.sh) | Chequeo de instalación de una pasada |

---

## Camino corto

Si ya tienes Haiku con red y SSH, la secuencia completa es esta. Cada bloque está explicado
en `docs/`; **no lo ejecutes a ciegas**: los detalles importan (sobre todo el orden de
OpenSSL y el pin de `psutil`).

```sh
# 1. Toolchain nativo
pkgman install -y rust_bin gcc make setuptools_python3.14 haiku_devel
shutdown -r -q          # haiku_devel actualiza el paquete base: hace falta reiniciar

# 2. pip (HaikuPorts no lo empaqueta)
python3 -m ensurepip

# 3. Las tres dependencias nativas (ver docs/03)
pip3 install --root-user-action=ignore pydantic       # compila pydantic-core con maturin
# psutil 6.0.0 + patchset de HaikuPorts (git apply)
# cryptography con OPENSSL_DIR apuntando a un prefijo propio

# 4. Hermes y sus dependencias puras
pip3 install --root-user-action=ignore --no-deps hermes-agent
pip3 install --root-user-action=ignore openai==2.24.0 python-dotenv==1.2.2 fire==0.7.1 \
  "httpx[socks]==0.28.1" rich==14.3.3 tenacity==9.1.4 pyyaml==6.0.3 ruamel.yaml==0.18.17 \
  requests==2.33.0 jinja2==3.1.6 prompt_toolkit==3.0.52 croniter==6.0.0 "PyJWT[crypto]==2.12.1"

# 5. Configuración mínima que Hermes exige en Haiku
#    ~/.hermes/config.yaml
#    security:
#      allow_lazy_installs: false

# 6. Verificar
hermes --version
```

---

## Las cuatro murallas (resumen)

1. **`pydantic` no existe para Haiku.** Se compila: `pydantic-core` es Rust y arrastra
   `maturin`. Tarda unos 10 minutos con 8 hilos. Funciona.
2. **`psutil` rechaza Haiku por diseño.** Su `setup.py` aborta con
   `platform haiku is not supported`. La versión 7.x además movió `_psutil_posix.c`, así que el
   patchset de HaikuPorts no aplica. La ruta que funciona es **6.0.0 + patchset aplicado con
   `git apply`** (en Haiku no existe `patch`).
3. **`cryptography` necesita OpenSSL 3.** HaikuPorts instala por defecto headers **1.1.1w**, y
   el paquete `pkgconfig` viene **vacío** (sin binario `pkg-config`), así que `openssl-sys` no
   encuentra nada. Se resuelve con `openssl3_devel` y un prefijo falso con symlinks.
4. **No hay supervisor de servicios.** `hermes gateway install` muere con
   `unsupported_supervisor_platform`. Tampoco hay `setsid` ni `daemon`, y `nohup ... &` por SSH
   muere cuando el `sshd` cierra la sesión. Se resuelve con un lanzador Python que hace
   doble fork + `os.setsid()` y se llama desde `UserBootscript`.

---

## Advertencias honestas

- **No es una plataforma soportada por Nous Research.** Esto es trabajo de campo: si una
  versión futura de Hermes cambia sus pins o sus importaciones, algo puede romperse.
- **Se ignoraron dos pins del paquete.** `hermes-agent` pide `pydantic==2.13.4` y
  `psutil==7.2.2`; se instalaron `pydantic 2.14.4` y `psutil 6.0.0` porque las versiones
  fijadas no compilan en Haiku. Funciona, pero es una desviación consciente del `requirements`
  oficial y así queda documentada.
- **Sin GPU.** Haiku corre con `llvmpipe` (Mesa 22, OpenGL 4.5 por software). Hermes es un
  agente de texto: no le afecta, pero cualquier cosa gráfica irá lenta.
- **Instalación a nivel de sistema.** `pip` escribe en
  `/boot/system/non-packaged/lib/python3.14/site-packages`. No hay venv en esta receta: un
  `--upgrade` de Python de HaikuPorts puede dejarte los paquetes huérfanos.
- **Los secretos nunca van al repositorio.** El token del bot y las API keys viven en
  `/boot/home/.hermes/.env` con `chmod 600`.

---

## Cómo se trabajó

El proceso no fue lineal. La primera instalación se hizo dentro de una VM Haiku en QEMU sobre
Apple Silicon (lenta, ~31×), y al ver que compilaba se movió al ThinkPad con Haiku nativo. Los
detalles, incluidos los errores exactos y sus mensajes, están en
[`docs/00-historia.md`](docs/00-historia.md) y [`docs/06-trampas.md`](docs/06-trampas.md).

La documentación se escribió **después** de que todo funcionara, contrastando cada afirmación
contra el sistema encendido (`uname -a`, `pip list`, `hermes --version`, `gateway status`), no
contra lo que creíamos haber hecho.

---

## Créditos y licencia

- [Hermes Agent](https://github.com/NousResearch/hermes-agent) es de **Nous Research**.
- [Haiku OS](https://www.haiku-os.org/) es un sistema operativo libre, compatible con BeOS.
- El texto y los scripts de este repositorio se publican bajo **MIT** (ver [`LICENSE`](LICENSE)).
- Los parches de `psutil` pertenecen al proyecto **HaikuPorts** y conservan su licencia.
  Los detalles de propiedad y atribución están en [`NOTICE.md`](NOTICE.md).

Si te sirvió y quieres aportar una corrección, abre un *issue* con la salida real de tu equipo.
