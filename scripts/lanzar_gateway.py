#!/usr/bin/env python3
"""Lanzador supervisado del gateway de Hermes para Haiku.

- Doble fork + setsid: sobrevive al cierre de la sesion SSH.
- Espera a que haya red antes de arrancar (en el boot la red tarda).
- Si el gateway termina, lo relanza a los 60 s (no hay systemd/launchd).
"""
import os
import socket
import sys
import time

LOG = "/boot/home/.hermes/gateway.log"
HERMES = "/boot/system/non-packaged/bin/hermes"
WAIT_NET = 60          # intentos x 3 s = 180 s maximo
RETRY = 60


def log(msg):
    try:
        with open(LOG, "ab", buffering=0) as fh:
            linea = "[lanzador %s] %s\n" % (time.strftime("%Y-%m-%d %H:%M:%S"), msg)
            fh.write(linea.encode())
    except OSError:
        pass


def esperar_red():
    for i in range(WAIT_NET):
        try:
            socket.create_connection(("api.telegram.org", 443), timeout=5).close()
            log("red lista tras %d intento(s)" % (i + 1))
            return True
        except OSError:
            time.sleep(3)
    log("sin red tras %d s; arranco igual" % (WAIT_NET * 3))
    return False


def main():
    if os.fork() > 0:
        sys.exit(0)
    os.setsid()
    if os.fork() > 0:
        os._exit(0)

    os.chdir("/boot/home")
    os.environ["HERMES_HOME"] = "/boot/home/.hermes"

    log_fd = os.open(LOG, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o644)
    devnull = os.open(os.devnull, os.O_RDONLY)
    os.dup2(devnull, 0)
    os.dup2(log_fd, 1)
    os.dup2(log_fd, 2)

    esperar_red()

    while True:
        pid = os.fork()
        if pid == 0:
            os.execv(HERMES, ["hermes", "gateway", "run", "--no-supervise"])
            os._exit(127)          # solo si execv falla
        try:
            _, status = os.waitpid(pid, 0)
            log("gateway termino (status=%s); reintento en %ds" % (status, RETRY))
        except OSError as exc:
            log("waitpid fallo: %s" % exc)
        time.sleep(RETRY)


if __name__ == "__main__":
    main()
