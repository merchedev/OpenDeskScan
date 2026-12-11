# OpenDeskScan

[![Release](https://img.shields.io/github/v/release/merchedev/OpenDeskScan?label=release)](https://github.com/merchedev/OpenDeskScan/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-13%2B-blue)](https://github.com/merchedev/OpenDeskScan)
[![Universal](https://img.shields.io/badge/arch-x86__64%20%7C%20arm64-lightgrey)](https://github.com/merchedev/OpenDeskScan)
[![License](https://img.shields.io/github/license/merchedev/OpenDeskScan)](LICENSE)
[![Build](https://github.com/merchedev/OpenDeskScan/actions/workflows/build.yml/badge.svg)](https://github.com/merchedev/OpenDeskScan/actions/workflows/build.yml)

**OpenDeskScan** es una app nativa para macOS para escanear y configurar por WiFi impresoras HP que ya no tienen driver oficial, empezando por la **HP Deskjet F4580**.

Escanea por USB o WiFi, guarda PDF buscables con OCR, organiza perfiles y corrige las páginas antes de guardarlas. También puede escanear varios tickets o varias páginas en una sola pasada y separarlos en documentos, y crear la cola de impresión por IP con el driver incluido.

> La app no está afiliada a HP ni a Apple. HP y Deskjet son marcas de HP.

![Ventana principal de OpenDeskScan](docs/assets/main-es.png)

## Descargar e instalar

Descarga la última versión desde **[Releases](https://github.com/merchedev/OpenDeskScan/releases/latest)**:

- `OpenDeskScan.v2.6.0.pkg` — instalador.
- `OpenDeskScan.v2.6.0.zip` — instalador + LEEME + desinstalador.

1. Abre el `.pkg`.
2. Si macOS lo bloquea por no estar notarizado: clic derecho sobre el `.pkg` > **Abrir** > **Abrir**.
3. Escribe la contraseña de administrador.
4. Abre **OpenDeskScan** desde Aplicaciones.

Si macOS sigue bloqueando la app: **Ajustes del Sistema > Privacidad y seguridad > Abrir igualmente**.

**Requisitos:** macOS 13 o posterior, Mac Intel o Apple Silicon, la impresora encendida y el cable USB o la misma red WiFi.

## Primer escaneo

1. Conecta la impresora por USB y enciéndela.
2. Abre OpenDeskScan y elige un perfil (o crea uno).
3. Pulsa **Escanear**.
4. Revisa la página, recórtala o gírala si hace falta.
5. Pulsa **Guardar documento**.

Los escaneos se guardan por defecto en `~/Pictures/OpenDeskScan`. Puedes cambiar la carpeta desde el menú de la app.

## Escanear por WiFi

La impresora debe estar ya conectada a la misma red que el Mac.

1. Menú **Escáner > Conexión del escáner…**.
2. Elige **WiFi**, escribe la IP de la impresora (por ejemplo `192.168.1.100`) y pulsa **Probar escaneo**.
3. Cierra la ventana y escanea como siempre.

La F4580 solo admite **2,4 GHz**. Si la red aísla a los clientes o la impresora está en otra WiFi, usa el cable USB.

## Imprimir por WiFi

1. Menú **Impresora > Añadir impresora por IP…**.
2. Escribe la IP de la impresora y pulsa **Probar conexión**.
3. Elige el nombre de la cola y pulsa **Añadir impresora al Mac**.
4. Imprime una página de prueba.

La app instala el filtro `hpcups` y un PPD compatible. No hace falta HP Smart ni AirPrint.

## Privacidad

- **Sin telemetría, sin cuentas y sin nube.**
- Los escaneos, perfiles y borradores se quedan en tu Mac.
- La contraseña WiFi se envía a la impresora por USB y **no se guarda** en la app.
- La app solo se comunica con la impresora en la red local.

Más detalles en [Privacidad](docs/es/PRIVACIDAD.md).

## Documentación

- [Instalación y desinstalación](docs/es/INSTALACION.md)
- [Uso: perfiles, escaneo, OCR y borradores](docs/es/USO.md)
- [WiFi: configurar la impresora, escanear e imprimir](docs/es/WIFI.md)
- [Solución de problemas](docs/es/PROBLEMAS.md)
- [Privacidad](docs/es/PRIVACIDAD.md)
- [Desarrollo y compilación](docs/es/DESARROLLO.md)
- [Publicar una release](docs/es/RELEASES.md)

English documentation: [README.en.md](README.en.md) · [docs/en/](docs/en/).

## Compilar desde el código

Requisitos: macOS 13+, Xcode Command Line Tools y, solo para regenerar `hpcups`, `brew install cups cmake`.

```bash
./scripts/build-all.sh
```

El instalador se genera en `dist/`. Los binarios de HPLIP, net-snmp y libjpeg-turbo se incluyen ya compilados; los scripts para regenerarlos están en `scripts/`.

## Créditos y licencia

- **HPLIP**, de HP: driver de escáner e impresión open source.
- **hp-deskjet-2320-macos-driver**, de squatchus: base del port de HPLIP a macOS.
- **net-snmp**: descubrimiento y consultas SNMP para el escaneo por red.
- **libjpeg-turbo**: codificación JPEG del filtro de impresión.
- **Apple Vision, AppKit, PDFKit y Core Image**: OCR, interfaz y edición.

Licencia: **GPL-2.0-or-later**. Ver [LICENSE](LICENSE) y [NOTICE.md](NOTICE.md).

No está afiliado a HP ni a Apple.
