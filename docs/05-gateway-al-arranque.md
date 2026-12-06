# 05 · Gateway que arranca solo (sin systemd ni launchd)

El problema clásico del port no es instalar, es **quedarse instalado**.

En Haiku no hay supervisor de servicios:

```sh
hermes gateway install
# Error: unsupported_supervisor_platform
```

`hermes gateway start` funciona mientras la sesión vive, pero si lo lanzas por SSH:

```sh
ssh -p 2225 user@IP 'nohup hermes gateway run --no-supervise > gateway.log 2>&1 &'
```

el gateway aparece, escribe el banner… y muere. El `sshd` de Haiku manda `SIGTERM` al grupo de
procesos cuando la sesión se cierra, y `nohup` no protege de eso. Haiku tampoco tiene `setsid(1)`
ni `daemon(8)`.

La única forma que sobrevivió: **doble `fork()` + `os.setsid()` desde Python**, dentro de un
bucle que espera la red y relanza el gateway si se cae.

## 5.1 El lanzador

El archivo está en [`scripts/lanzar_gateway.py`](../scripts/lanzar_gateway.py). Qué hace:

1. Se daemoniza (doble fork, `setsid`, `chdir` a `/boot/home`, `stdio` a `/dev/null`).
2. Espera a que `api.telegram.org:443` acepte conexión (hasta 180 s). Al arrancar, la red
   tarda más que el escritorio.
3. Lanza `hermes gateway run --no-supervise` en un hijo y **espera** con `waitpid`.
4. Si el gateway termina, escribe el motivo en el log y reintenta a los 60 s.

El paso 3 es la parte importante: el `execv` va en el **hijo**, no en el padre. Si el padre
hiciera `execv`, no quedaría nadie para reintentar.

### Instalarlo

```sh
ssh -p 2225 user@IP 'sed "s/\r$//" > /boot/home/lanzar_gateway.py' < scripts/lanzar_gateway.py
ssh -p 2225 user@IP '/boot/system/bin/python3 -m py_compile /boot/home/lanzar_gateway.py'
```

El `sed "s/\r$//"` limpia CRLF. Si el archivo viaja con retornos de carro, Haiku responde con
errores de sintaxis absurdos que parecen otra cosa.

### Probarlo antes del reinicio

```sh
ssh -p 2225 user@IP '/boot/system/bin/python3 /boot/home/lanzar_gateway.py; sleep 5; \
  /boot/system/non-packaged/bin/hermes gateway status'
```

La primera línea imprime el mensaje del doble fork y **regresa de inmediato** (el padre muere a
propósito). Cinco segundos después, `gateway status` debe decir `running` con un PID.

## 5.2 Enganchar al arranque

El archivo de arranque de usuario es `~/config/settings/boot/UserBootscript`. Respalda antes:

```sh
cp ~/config/settings/boot/UserBootscript ~/config/settings/boot/UserBootscript.bak-$(date +%Y%m%d)
```

Añade al final (rutas absolutas, porque el `PATH` del arranque no es el de tu shell):

```sh
# HERMES_AGENT (gateway sin supervisor: Haiku no tiene systemd ni launchd)
export HERMES_HOME=/boot/home/.hermes
sleep 8
/boot/system/bin/python3 /boot/home/lanzar_gateway.py
```

`sleep 8` no es superstición: el stack de red de Haiku tarda unos segundos en tener ruta
después del login, y el lanzador igual reintenta, pero así el primer intento ya funciona y el
log queda limpio.

> El `sshd` también se engancha en este archivo. Si tu `UserBootscript` tiene el bloque de SSH,
> deja el de Hermes **después**: el lanzador no necesita SSH, pero si algo falla querrás poder
> entrar a leer el log.

## 5.3 Verificación real (las dos pruebas que importan)

### Prueba A: reiniciar

```sh
shutdown -r -q
```

Espera el arranque y, **sin tocar nada**, desde otra máquina:

```sh
ssh -p 2225 user@IP '/boot/system/non-packaged/bin/hermes gateway status'
# ✓ Gateway is running (PID: 378)
```

Un PID distinto al anterior prueba que arrancó de cero. Mira el log del lanzador:

```sh
grep lanzador ~/.hermes/gateway.log | tail -5
# [lanzador 2026-12-06 00:12:31] red lista tras 3 intento(s)
```

### Prueba B: matarlo

```sh
# El PID sale de gateway status (en Haiku no existe pgrep)
hermes gateway status        # anota el PID, por ejemplo 378
kill 378
# espera ~60 s
hermes gateway status
```

Debe volver con un **PID nuevo**, y el log debe traer:

```
[lanzador ...] gateway termino (status=...); reintento en 60s
```

Si el gateway no vuelve, el lanzador no quedó daemonizado (revisa que el `fork` del padre haga
`os._exit(0)` y no `exit()`).

## 5.4 Notas de operación

- **Logs.** `~/.hermes/gateway.log` mezcla el log de Hermes y el del lanzador. Los mensajes
  propios empiezan con `[lanzador`.
- **Pararlo de verdad.** No basta `hermes gateway stop`: el lanzador lo revive. Hay que matar
  primero el lanzador y después el gateway. En Haiku **no hay `pgrep`**: se filtra con
  `ps | grep lanzar_gateway.py` y se toma el PID de la segunda columna. Es el precio de tener
  autorreparación.
- **Reinicio tras cambiar `.env`.** El gateway lee las claves al arrancar. Cambiar el token
  exige reiniciar el proceso; con el lanzador, `kill` y esperar 60 s es suficiente.
- **Un gateway por equipo.** No lances el lanzador dos veces: tendrías dos procesos peleando por
  el mismo `getUpdates` de Telegram y el bot respondería de forma intermitente.
