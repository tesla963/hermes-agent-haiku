# 04 · Instalar Hermes Agent

Con el toolchain y las tres dependencias nativas resueltas (`docs/03`), el resto es directo.

## 4.1 El paquete, sin dependencias

```sh
pip3 install --root-user-action=ignore --no-deps hermes-agent
```

`--no-deps` es deliberado: si dejas que pip resuelva, verá `psutil==7.2.2` en el `Requires` del
paquete e intentará compilarlo, y fallará. Tú ya tienes un `psutil` funcional; no lo toques.

`--root-user-action=ignore` evita el aviso de pip por instalar fuera de un entorno virtual.
En Haiku no hay `venv` en esta receta: se instala a nivel de sistema, en
`/boot/system/non-packaged`. Es una decisión consciente, con la consecuencia de que actualizar
Python con `pkgman` puede dejar los paquetes huérfanos.

Comprueba que el binario apareció:

```sh
ls /boot/system/non-packaged/bin | grep hermes
# hermes
hermes --version
```

En este punto `hermes --version` puede fallar por `ModuleNotFoundError`. Es normal: falta la
mitad de sus dependencias. Sigue.

## 4.2 Las dependencias puras

Son 22 paquetes; ninguno compila. Este comando está verificado contra el equipo (un
`pip install --dry-run` con la misma lista responde *Requirement already satisfied* para todo,
sin cambios pendientes):

```sh
pip3 install --root-user-action=ignore \
  openai==2.24.0 \
  python-dotenv==1.2.2 \
  fire==0.7.1 \
  "httpx[socks]==0.28.1" \
  rich==14.3.3 \
  tenacity==9.1.4 \
  pyyaml==6.0.3 \
  ruamel.yaml==0.18.17 \
  requests==2.33.0 \
  jinja2==3.1.6 \
  prompt_toolkit==3.0.52 \
  croniter==6.0.0 \
  "PyJWT[crypto]==2.12.1" \
  "python-telegram-bot[webhooks]==22.6"
```

`python-telegram-bot` solo hace falta si vas a usar el gateway de Telegram; arrastra `tornado`,
`httpx` y `websockets`. `PyJWT[crypto]` reutiliza el `cryptography` que ya compilaste: si pip
intenta bajarse otro, es que el tuyo no quedó registrado.

Verifica el conjunto:

```sh
python3 -c "import openai, pydantic, psutil, cryptography, jwt, telegram, rich, httpx; \
print('imports OK')"

hermes --version
# Hermes Agent v0.15.2 (2026.5.29.2)
# Project: /boot/system/non-packaged/lib/python3.14/site-packages
# Python: 3.14.7
# OpenAI SDK: 2.24.0
```

> Si `hermes --version` dice `Update available`, no actualices a ciegas en Haiku: una versión
> nueva puede cambiar pins o añadir dependencias nativas sin receta. El port está atado a una
> versión concreta hasta que alguien lo vuelva a probar.

## 4.3 Configuración mínima

Hermes crea `~/.hermes/` (en Haiku, `/boot/home/.hermes/`) en el primer arranque. Si no existe:

```sh
hermes --help > /dev/null
ls -la ~/.hermes
```

### `config.yaml`

Lo mínimo que hay que tocar es el modelo y **desactivar las instalaciones perezosas**. Ese
ajuste (`security.allow_lazy_installs`) hace que Hermes intente instalar herramientas con `uv`
cuando le falta algo en tiempo de ejecución: en Haiku no hay `uv` y no hay wheels, así que cada
intento se queda esperando una compilación que nunca acaba.

```yaml
model:
  default: deepseek-flash
  provider: deepseek

security:
  allow_private_urls: false
  redact_secrets: true
  allow_lazy_installs: false
```

Cambia `model`/`provider` por el que vayas a usar de verdad. Si tu proveedor necesita una URL
propia (Ollama local, por ejemplo), añádela bajo `model`.

**Antes de guardar, respalda:**

```sh
cp ~/.hermes/config.yaml ~/.hermes/config.yaml.bak-$(date +%Y%m%d)
```

### `.env`

Las credenciales van en `~/.hermes/.env`, nunca en `config.yaml` ni en un repositorio:

```sh
umask 077
cat > ~/.hermes/.env <<'EOF'
DEEPSEEK_API_KEY=tu_clave_aqui
TELEGRAM_BOT_TOKEN=tu_token_aqui
TELEGRAM_ALLOWED_USERS=123456789
EOF
chmod 600 ~/.hermes/.env
```

`TELEGRAM_ALLOWED_USERS` es la lista de `chat_id` autorizados, separados por coma. **Sin esa
lista, cualquiera que encuentre tu bot puede hablarle a tu equipo.**

## 4.4 Primer vuelo

```sh
hermes --version
hermes doctor        # si tu versión lo incluye: revisa python, rutas y credenciales

# un turno real, sin TUI
hermes -z "responde solo: hola desde Haiku"
```

`hermes -z` (o `hermes run`) ejecuta una instrucción y termina. Es la forma más limpia de
comprobar que hay modelo, red y claves funcionando.

Si responde, el agente está operativo. Lo que falta es que sobreviva al reinicio:
`docs/05-gateway-al-arranque.md`.

## 4.5 Lo que no funciona en Haiku

| Función | Estado | Motivo |
|---|---|---|
| `hermes gateway install` | **No** | `unsupported_supervisor_platform`: no hay systemd ni launchd |
| `hermes gateway start` supervisado | **No** | Lo mismo; usa el lanzador de `docs/05` |
| Instalaciones perezosas (`uv`) | **No** | No hay `uv` ni wheels para Haiku |
| Contenedores Docker / Modal | **No** | Sin Docker en Haiku; el backend de terminal útil es `local` |
| TTS local con modelos grandes | Con reservas | Funciona, pero sin GPU (llvmpipe) es lento |
| `scp` | **No** | El `sshd` no expone `sftp`; usa tuberías SSH |
