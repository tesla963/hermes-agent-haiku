# 07 · Verificación

Una instalación no está lista porque `pip` dijo `Successfully installed`. Está lista cuando
ejecutas y algo responde.

## Chequeo automático

```sh
bash /boot/home/verificar.sh
```

El script (`scripts/verificar.sh`) recorre sistema, toolchain, las tres dependencias nativas,
el paquete de Hermes y el gateway, e imprime `OK`/`FALLA` por línea. Su código de salida es 0
solo si todo pasa.

## Chequeo manual, en orden

### 1. El sistema es el que crees

```sh
uname -a
# Haiku shredder R1~beta6 hrev59866+101 ... x86_64 x86_64 Haiku
python3 -V
# Python 3.14.7
```

### 2. El compilador compila **y ejecuta**

```sh
printf 'int main(){return 7;}\n' > /tmp/t.c
gcc /tmp/t.c -o /tmp/t && /tmp/t; echo $?
# 7
```

### 3. Las tres nativas están de verdad

```sh
python3 -c "import pydantic; print('pydantic', pydantic.VERSION)"
python3 -c "import psutil, psutil._psutil_haiku as m; print('psutil', psutil.__version__, m.__file__)"
python3 -c "import cryptography; print('cryptography', cryptography.__version__)"
```

Lo que hay que ver:

```
pydantic 2.14.4
psutil 6.0.0
cryptography 51.0.1
```

Y que los módulos compilados sean de Haiku:

```sh
ls /boot/system/non-packaged/lib/python3.14/site-packages/psutil/*.so
# _psutil_haiku.cpython-314.so

python3 -m pip show cryptography | grep -i location
```

### 4. Un modelo de pydantic valida (acepta y rechaza)

```sh
printf 'from pydantic import BaseModel, ValidationError\n\
class M(BaseModel):\n    n: int\n\
print("acepta:", M(n=5))\n\
try:\n    M(n="basura")\nexcept ValidationError:\n    print("rechaza: OK")\n' > /tmp/pv.py
python3 /tmp/pv.py
```

Debe imprimir `acepta: n=5` y `rechaza: OK`. Si acepta la basura, el `pydantic_core` que
instalaste no es el compilado aquí.

### 5. Hermes existe y se identifica

```sh
which hermes
/boot/system/non-packaged/bin/hermes --version
```

### 6. Hermes habla con un modelo (la prueba que de verdad importa)

```sh
hermes -z "responde solo: hola desde Haiku"
```

Si responde, hay red, clave y proveedor. Si falla aquí, el problema ya no es Haiku: es
configuración (`~/.hermes/.env`, `model.default`, `model.provider`).

### 7. El gateway sobrevive

```sh
hermes gateway status
# ✓ Gateway is running (PID: N)

shutdown -r -q     # y al volver, SIN tocar nada:
hermes gateway status
# ✓ Gateway is running (PID: N+1)   ← PID distinto
```

### 8. El lanzador reintenta

```sh
grep lanzador ~/.hermes/gateway.log | tail -3
```

Debe aparecer al menos un `red lista tras N intento(s)`. Si matas el gateway y esperas un
minuto, debe aparecer `gateway termino (status=...); reintento en 60s` y un PID nuevo.

## Tabla de referencia rápida

| Comprobación | Comando | Esperado |
|---|---|---|
| Sistema | `uname -a` | `Haiku ... x86_64` |
| Python | `python3 -V` | 3.14.x |
| gcc | `gcc --version` | 15.3.0 |
| Rust | `rustc --version` | 1.94.x |
| pip | `python3 -m pip -V` | 26.x |
| pydantic | `python3 -c "import pydantic;print(pydantic.VERSION)"` | 2.14.4 |
| psutil | `python3 -c "import psutil;print(psutil.__version__)"` | 6.0.0 |
| cryptography | `python3 -c "import cryptography;print(cryptography.__version__)"` | 51.0.1 |
| Hermes | `hermes --version` | v0.15.2 |
| Gateway | `hermes gateway status` | running |
| Lanzador | `ps \| grep lanzar_gateway.py` | un PID |

## Lo que falta (trabajo abierto)

Este repositorio documenta una instalación que funciona, no un instalador terminado. Pendiente:

1. **Un instalador de una pasada.** Hoy son ~8 bloques manuales con decisiones (parche de
   psutil, prefijo de OpenSSL). Un `install.sh` idempotente es perfectamente posible: los
   comandos ya están probados en orden.
2. **Wheels precompilados.** Publicar los tres `.whl`
   (`haiku_r1~beta6_x86_64`) ahorraría los ~15 minutos de compilación y el toolchain de Rust.
3. **Un `recipe` de HaikuPorts.** La vía canónica: paquete `hermes_agent` con sus dependencias,
   para que se instale con `pkgman install hermes_agent`.
4. **Probar versiones nuevas de Hermes.** El port está atado a 0.15.2; cada release puede mover
   pins o dependencias.
5. **`psutil` 7.x.** Portar el patchset de 6.0.0 a la estructura nueva y enviarlo a HaikuPorts.

Si avanzas en cualquiera de esos puntos, un *issue* con la salida real de tu equipo es bienvenido.
