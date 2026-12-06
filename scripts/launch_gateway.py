#!/usr/bin/env python3
"""Supervised launcher for the Hermes gateway on Haiku.

- Double fork + setsid: survives the closing of the SSH session.
- Waits for the network before starting (at boot the network takes a while).
- If the gateway exits, it restarts it after 60 s (there is no systemd/launchd).
"""
import os
import socket
import sys
import time

LOG = "/boot/home/.hermes/gateway.log"
HERMES = "/boot/system/non-packaged/bin/hermes"
NET_ATTEMPTS = 60      # attempts x 3 s = 180 s maximum
RETRY = 60


def log(msg):
    try:
        with open(LOG, "ab", buffering=0) as fh:
            line = "[launcher %s] %s\n" % (time.strftime("%Y-%m-%d %H:%M:%S"), msg)
            fh.write(line.encode())
    except OSError:
        pass


def wait_for_network():
    for i in range(NET_ATTEMPTS):
        try:
            socket.create_connection(("api.telegram.org", 443), timeout=5).close()
            log("network ready after %d attempt(s)" % (i + 1))
            return True
        except OSError:
            time.sleep(3)
    log("no network after %d s; starting anyway" % (NET_ATTEMPTS * 3))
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

    wait_for_network()

    while True:
        pid = os.fork()
        if pid == 0:
            os.execv(HERMES, ["hermes", "gateway", "run", "--no-supervise"])
            os._exit(127)          # only if execv fails
        try:
            _, status = os.waitpid(pid, 0)
            log("gateway exited (status=%s); retrying in %ds" % (status, RETRY))
        except OSError as exc:
            log("waitpid failed: %s" % exc)
        time.sleep(RETRY)


if __name__ == "__main__":
    main()
