# 02 · Toolchain nativo

Haiku R1/beta6 trae Python 3.14 y OpenSSH, pero **no** trae `pip`, ni `gcc`, ni Rust, ni
`pkg-config` funcional. Hermes necesita compilar tres módulos nativos, así que el toolchain es
obligatorio.

```sh
pkgman install -y rust_bin gcc make setuptools_python3.14 haiku_devel
```

Eso instala todo lo demás por dependencia: `binutils 2.46.1`, `gmp`, `mpfr`, `mpc`,
`gcc_syslibs`, `makefile_engine`.

## Trampa nº1: `pkgman` se queda colgado en `Applying changes`

**Síntoma.** El comando imprime:

```
[system] Applying changes ...
```

y ahí se queda para siempre. No hay error, no hay timeout, el paquete nunca se activa.

**Causa.** Falta el directorio donde el `package_daemon` guarda el estado del volumen de
usuario:

```
Failed to open packages activation file
```

**Arreglo.**

```sh
mkdir -p /boot/home/config/packages/administrative
```

Y vuelve a lanzar el `pkgman install`.

## Trampa nº2: el `.hpkg` está ahí pero desactivado

**Síntoma.** `pkgman install X` responde:

```
The to be activated package 'X.hpkg' does already exist
```

o se cuelga otra vez en `Applying changes`.

**Diagnóstico.** El archivo existe en `/boot/system/packages`, pero **no** figura en la lista de
paquetes activados:

```sh
ls /boot/system/packages | grep X
grep X /boot/system/packages/administrative/activated-packages
```

**Arreglo.** Hay que sacar ese `.hpkg` de `/boot/system/packages` y reinstalar. Y hay una
segunda regla que se aprendió a golpes: **instalar de uno en uno**. Instalar varios paquetes en
una sola transacción vuelve a colgarse.

```sh
pkgman install -y binutils
pkgman install -y mpc
pkgman install -y gcc
```

## Trampa nº3: `haiku_devel` exige reiniciar

`haiku_devel` trae los objetos de arranque que gcc necesita para enlazar (`crti.o`,
`start_dyn.o`, `init_term_dyn.o`). Sin ellos, cualquier compilación termina en:

```
cannot find crti.o
```

Al instalarlo, `pkgman` avisa: **`A reboot is necessary`**. No es opcional. Y hay un detalle:
`haiku_devel` arrastra la actualización del paquete base `haiku` de `hrev59866+79` a
`+101`, así que después del reinicio `uname -a` cambia.

El reinicio correcto es:

```sh
shutdown -r -q
```

`shutdown -r now` imprime el *usage* y **no reinicia**. Es fácil quedarse esperando un reinicio
que nunca ocurre.

## pip: no hay paquete, se genera

HaikuPorts no empaqueta `pip` para Python 3.14. Se crea con `ensurepip`, que trae setuptools y
pip embebidos:

```sh
python3 -m ensurepip
# → pip 26.2.1 sobre Python 3.14.7
```

Verifica:

```sh
python3 -m pip -V
```

## Verificación obligatoria del compilador

No confíes en que `pkgman` dijo que sí. Compila y **ejecuta** algo:

```sh
printf 'int main(){return 7;}\n' > /boot/home/t.c
gcc /boot/home/t.c -o /boot/home/t && /boot/home/t; echo $?
```

Debe imprimir **7**. Si imprime `cannot find crti.o`, falta `haiku_devel` o el reinicio.

## Toolchain que queda disponible

| Herramienta | Versión verificada |
|---|---|
| `gcc` | 15.3.0 (2026_10_11) |
| `make` | GNU Make 4.4.1 |
| `binutils` | 2.46.1 |
| `rustc` / `cargo` | 1.94.1 |
| `cmake` | 4.5.0 (si lo necesitas: `pkgman install cmake`) |
| `ninja` | 1.13.2 (`pkgman install ninja`) |
| `python3` | 3.14.7 |
| `pip` | 26.2.1 |

Con esto se puede compilar Rust y C. Es lo que hace posible el resto de la guía.
