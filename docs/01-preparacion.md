# 01 · Preparación del sistema

## Requisitos

| Requisito | Mínimo | Notas |
|---|---|---|
| Arquitectura | `x86_64` | Las ruedas que se generan son `haiku_r1~beta6_x86_64` |
| Haiku | R1/beta6 `hrev59866+101` | La versión usada aquí; versiones anteriores pueden no traer Python 3.14 |
| RAM | 2 GB | Compilar `pydantic-core` con Rust consume; 8 GB es cómodo |
| Disco libre | ~2 GB | Código fuente de `psutil`, caché de cargo, wheels |
| Red | Salida a internet | `pkgman` (HaikuPorts), PyPI, crates.io |
| Acceso | Teclado local o SSH | El proceso es largo: conviene SSH desde otra máquina |

Comprueba primero dónde estás parado:

```sh
uname -a
# Haiku shredder R1~beta6 hrev59866+101 Nov 13 2026 16:49 x86_64 x86_64 Haiku

python3 -V
# Python 3.14.7

free -h
df -h /boot
```

## Habilitar SSH (recomendado)

Haiku trae `sshd` de fábrica. Sin interfaz gráfica de por medio, trabajar por SSH es más
cómodo: se pueden lanzar compilaciones largas en segundo plano y reconectar.

Crea una configuración propia para no tocar la del sistema:

```sh
mkdir -p ~/.ssh
cat > ~/.ssh/sshd_config <<'EOF'
Port 2225
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
AuthorizedKeysFile /boot/home/.ssh/authorized_keys
EOF
chmod 700 ~/.ssh
chmod 600 ~/.ssh/authorized_keys
```

Arrancarlo a mano la primera vez:

```sh
/boot/system/bin/sshd -f /boot/home/.ssh/sshd_config -E /boot/home/.ssh/sshd-boot.log
```

Y para que sobreviva a los reinicios, al final de `~/config/settings/boot/UserBootscript`:

```sh
# SSH
sleep 3
/boot/system/bin/sshd -f /boot/home/.ssh/sshd_config -E /boot/home/.ssh/sshd-boot.log &
```

> **Respalda siempre ese archivo antes de editarlo.** Es un script de arranque: si lo dejas
> inválido, el sistema arranca pero tus servicios no.
> ```sh
> cp ~/config/settings/boot/UserBootscript ~/config/settings/boot/UserBootscript.bak-$(date +%Y%m%d)
> ```

## La cuenta y las rutas

En Haiku, tu carpeta personal es `/boot/home` (no `/home/usuario`). Todo el trabajo se hizo
como el usuario normal `user`, sin `sudo` en ningún paso:

- Paquetes del sistema: `pkgman install` (no requiere root, es transaccional).
- Paquetes Python: `pip` instala en
  `/boot/system/non-packaged/lib/python3.14/site-packages`.
- Configuración de Hermes: `/boot/home/.hermes/` (`HERMES_HOME`).

## Transferir archivos: `scp` no funciona

El `sshd` de Haiku no trae el subsistema `sftp` activado, así que `scp` muere con:

```
subsystem request failed on channel 0
```

Todo se transfiere por tubería SSH:

```sh
# Mac/Linux → Haiku
ssh -p 2225 user@IP 'cat > /boot/home/archivo.py' < ./archivo.py

# Haiku → Mac/Linux
ssh -p 2225 user@IP 'cat /boot/home/archivo.log' > ./archivo.log
```

Si el archivo viene de Windows o pasó por un editor que usa CRLF, limpia el retorno de carro en
el destino, o la shell remota se atraganta:

```sh
ssh -p 2225 user@IP 'sed "s/\r$//" > /boot/home/archivo.py' < ./archivo.py
```

## Comprobación final antes de empezar

```sh
gcc --version        # si falla, falta el toolchain → docs/02
python3 -m pip -V    # si falla, falta pip         → docs/02
ping -c 2 pypi.org   # si falla, la instalación no puede bajar nada
```

Con esas tres en verde, sigue con el toolchain.
