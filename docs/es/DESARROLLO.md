# Desarrollo y compilación

## Estructura

```text
app/                 App SwiftUI + PDFKit
app/Resources/       Info.plist, icono y traducciones es/en
ocr/                 hp-ocr (Vision)
crop/                hp-crop (Vision + Core Image)
merge/               hp-merge (PDFKit)
wifi/                hp-wificonfig (HPLIP hpmud + libusb)
installer/           Recursos del instalador, postinstall y desinstaladores
vendor/              Binarios de HPLIP, net-snmp, libjpeg-turbo, PPD y models.dat
scripts/             Compilación y empaquetado
tests/               Pruebas del núcleo
docs/                Documentación es/en
```

## Requisitos

- macOS 13 o posterior.
- Xcode Command Line Tools (`xcode-select --install`).
- Para regenerar `hpcups`: `brew install cups cmake`.
- No hace falta Xcode completo.

## Compilar la app y el instalador

```bash
./scripts/build-all.sh
```

Genera en `dist/`:

- `OpenDeskScan v2.6.0.pkg`
- `OpenDeskScan v2.6.0.zip`

El script compila `hp-ocr`, `hp-crop`, `hp-merge` y la app universal (x86_64 + arm64, macOS 13+). Usa los binarios de `vendor/` para HPLIP, net-snmp y libjpeg-turbo.

## Regenerar los binarios de HPLIP

```bash
./scripts/build-scanner-net.sh   # hp-scan con escaneo USB + WiFi
./scripts/build-wificonfig.sh    # hp-wificonfig
./scripts/build-hpcups.sh        # hpcups + PPD + models.dat
```

Después copia los resultados a `vendor/`:

```bash
cp build/hp-scan-net vendor/hp-scan
cp build/hp-wificonfig vendor/hp-wificonfig
cp build/hpcups vendor/hpcups
cp build/models.dat vendor/models.dat
cp build/ppd/*.ppd vendor/ppd/
```

- `hp-scan` enlaza HPLIP 3.26.6, libusb 1.0.30 y net-snmp 5.9.5.2 de forma estática.
- `hpcups` enlaza libjpeg-turbo 3.1.2 estático.
- El resultado no depende de Homebrew.

## Arquitectura

- `AppModel`: estado de la app, perfiles, borradores y alertas.
- `DocumentSession`: documento abierto, páginas, deshacer/rehacer y guardado.
- `ScannerService`: ejecuta `hp-scan` por USB o WiFi.
- `ScannerSettings`: conexión USB/WiFi e IP del escáner.
- `PrintService`: crea colas CUPS con `lpadmin`, prueba el puerto 9100 e imprime la página de prueba.
- `PrinterService`: ejecuta `hp-wificonfig` y habla con la impresora por USB.
- `DraftStore`: manifiestos y archivos de borrador.
- `AppPaths`: rutas, migración y carpeta de escaneos configurable.

## Pruebas

- `swiftc -typecheck ... app/*.swift` para comprobar que compila.
- `tests/SelfTest.swift` para las pruebas del núcleo con un escáner simulado.
- Pruebas manuales: USB, WiFi, impresión, OCR, perfiles, borradores, migración y desinstalación.

## Seguridad

- Los hooks `ESCANEAR_TOOLS_DIR` y `ESCANEAR_TEST_ROOT` solo se compilan con `-D ESCANEAR_TESTING`.
- La app verifica que el PPD y `hpcups` sean de root y no escribibles por otros.
- La cola se crea con `printer-is-shared=false`.
- Las rutas de borrador se validan contra la carpeta del documento.
- La IP del escáner se valida antes de construir el URI de HPLIP.

## HPLIP

La app usa HPLIP 3.26.6. Antes de cada release, comprueba si hay CVEs conocidas y actualiza si es necesario. No publiques binarios con vulnerabilidades críticas conocidas.
