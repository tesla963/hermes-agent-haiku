# 00 · Historia: cómo se llegó hasta aquí

No fue un `pip install`. Fueron tres días de trabajo con varios callejones sin salida. Esta es
la cronología real, para que quien venga después no repita el camino largo.

## Antecedentes

La meta era tener un agente Hermes viviendo **dentro** de Haiku: no controlado desde la Mac por
SSH, sino corriendo en el propio sistema operativo, con su gateway, sus herramientas y su
memoria. Haiku es atractivo para eso porque es liviano, arranca en segundos y conserva el modelo
de atributos extendidos (BFS `xattr`) que ningún sistema comercial da.

El problema es que Haiku no está en la lista de plataformas de Hermes, y su ecosistema Python es
pequeño: no hay `pip` empaquetado, no hay ruedas binarias (`wheels`) para sus paquetes nativos, y
varias herramientas de build de Unix no existen.

## Línea de tiempo

### 2026-12-01 · Primero la VM

Antes de tocar hardware se montó Haiku R1/beta6 en **QEMU** sobre la Mac (emulación `x86_64`
sobre ARM). Objetivo: comprobar si el código compilaba, sin arriesgar el ThinkPad.

Resultado: sí compila, pero lento. Un build que en nativo tarda minutos allí costaba decenas de
minutos. La VM sirvió para descubrir el orden correcto de las dependencias, no para producir la
instalación definitiva.

### 2026-12-02 · Primer Hermes operativo (en la VM)

Con 22 dependencias puras instaladas de una sola pasada (0 fallos) y 9 compilaciones nativas
hechas, `hermes --help` respondió dentro de la VM. Ese día quedó demostrado que **el port era
posible**; faltaba que fuera usable.

Quedó pendiente lo del proveedor: sin `.env` con una clave de API, el agente arranca pero no
tiene con quién hablar.

### 2026-12-03 · El sistema pasa a disco y a hardware real

Haiku se instaló en un SSD TOSHIBA de 238,5 GiB (BFS sobre el disco entero) que terminó en un
**ThinkPad T480s**. Se habilitó `sshd` de fábrica, entrada SSH de la asistente por el puerto
**2225** y arranque automático del demonio desde `UserBootscript`.

Ese mismo día se compiló `pydantic` en nativo: el wheel
`pydantic_core-2.50.5-cp314-cp314-haiku_r1~beta6_x86_64.whl` se construyó en unos 10 minutos con
8 hilos, y `pydantic 2.14.4` validó correctamente (acepta `5`, rechaza `"no-numero"` con
`ValidationError`). La prueba de aceptar **y** rechazar es la que vale: un `EXIT=0` no prueba
nada.

### 2026-12-05 · Instalación completa en nativo

El muro real no era `pydantic`, era `psutil`:

```
error: subprocess-exited-with-error
  platform haiku is not supported
ERROR: Failed to build 'psutil' when getting requirements to build wheel
```

`psutil` 7.x se niega a construir en Haiku y el patchset de HaikuPorts está escrito para 6.0.0
(la 7.2 movió `_psutil_posix.c`). Con `6.0.0` y el patchset aplicado con `git apply`, compiló
`_psutil_haiku.cpp` y quedó operativo (`cpu_count()`, `pids()`).

Después vino `cryptography`: sin headers de OpenSSL 3 falla, y `pkg-config` no existe en Haiku
(el paquete se instala vacío). Con `openssl3_devel` y un prefijo falso (`OPENSSL_DIR`), se
construyó `cryptography 51.0.1`.

Al final:

```
$ hermes --version
Hermes Agent v0.15.2 (2026.5.29.2)
Python: 3.14.7
OpenAI SDK: 2.24.0
```

### 2026-12-05/06 · Gateway que sobrevive al reinicio

Último obstáculo: que el gateway arrancara solo y **siguiera vivo**. `hermes gateway start` e
`install` no sirven (no hay systemd ni launchd). `nohup ... &` por SSH tampoco: el `sshd` manda
`SIGTERM` al grupo al cerrar la sesión y el gateway muere justo después del banner.

La solución fue un lanzador en Python con doble `fork()` + `os.setsid()`, que espera la red y
relanza el gateway cada 60 segundos si se cae. Se probó reiniciando el equipo (aparece un PID
nuevo sin tocar nada) y matando el proceso a mano (el lanzador lo revive solo).

## Qué se aprendió

| Lección | Consecuencia práctica |
|---|---|
| Probar en VM primero ahorra hardware | El orden de dependencias se descubrió sin arriesgar el equipo |
| Un `EXIT=0` no es una verificación | Hay que importar y ejercitar el módulo |
| Los pins oficiales pueden ser enemigos | `psutil==7.2.2` es imposible en Haiku; hay que desviarse |
| Haiku no tiene las herramientas de Unix que uno asume | No hay `patch`, no hay `setsid`, no hay `scp` funcional, no hay `pkg-config` |
| El arranque es el verdadero examen | Un gateway que corre hasta el próximo reinicio no está instalado |

## Estado al publicar este repositorio

- Hermes Agent 0.15.2 operativo en Haiku nativo.
- Gateway de Telegram corriendo, lanzado desde `UserBootscript`.
- Toolchain completo (gcc, Rust, make, cmake, ninja) disponible para seguir portando cosas.
- Lo siguiente en la lista del equipo: un instalador de una sola pasada (ver
  `docs/07-verificacion.md`, sección «Lo que falta»).
