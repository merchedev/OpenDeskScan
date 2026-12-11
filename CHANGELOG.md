# Changelog

## v2.6.0 — 2026-12-11

### Escanear y dividir
- Nuevo flujo **Escanear y dividir…** para capturar toda la superficie del cristal y separarla en varias áreas.
- Detección asistida de tickets, recibos y hojas colocadas a la vez, con corrección manual: mover, redimensionar, añadir, dividir, girar y ordenar.
- Dos destinos: **Un documento** con varias páginas o **Documentos separados**, uno por área.
- Los documentos separados se agrupan en un lote con títulos editables y se guardan con **Guardar todo**.
- El OCR y los TXT se generan por documento dentro del lote.
- Cada página conserva el escaneo completo, así que después se puede ampliar el recorte o restablecer el área original.
- Los borradores guardan los grupos del lote y se recuperan como cualquier otro borrador.
- Compatibilidad con perfiles PNG: una imagen por documento, con creación de documentos separados cuando hay varias áreas.

### Detalles
- Nuevo detector local con Vision y análisis de tinta; no envía imágenes a ninguna red.
- La app enlaza el framework Vision del sistema. No hay cambios en los binarios vendor ni en HPLIP.
- Todos los textos nuevos están en español e inglés.

## v2.5.0 — 2026-12-11

Primera versión pública de **OpenDeskScan**, pensada para GitHub.

### Seguridad
- HPLIP actualizado de 3.25.2 a **3.26.6** en `hpcups`, `hp-scan`, `hp-wificonfig`, `models.dat` y PPDs.
- La cola de impresión se crea con **`printer-is-shared=false`**.
- Permisos privados para datos (`700` en carpetas, `600` en archivos nuevos).
- Validación de rutas de borradores, IP del escáner y propietario de PPD/filtro.
- Los hooks `ESCANEAR_TOOLS_DIR` y `ESCANEAR_TEST_ROOT` solo se compilan con `-D ESCANEAR_TESTING`.
- Checksums de los binarios vendor y verificación previa al empaquetado.
- Documentación de seguridad y privacidad en `docs/`.

### Nombre y migración
- La app, el bundle y el instalador pasan a **OpenDeskScan**.
- Nuevo bundle ID: `io.github.merchedev.opendeckscan`.
- Migración automática de perfiles, borradores y ajustes desde `Escanear HP F4580`.
- Nueva carpeta de escaneos `~/Pictures/OpenDeskScan`, configurable desde la app.
- Los escaneos antiguos de `~/Pictures/Escaneos` se conservan; la app ofrece usarlos o copiarlos.

### Interfaz
- Interfaz **bilingüe español/inglés**.
- Nuevo menú para cambiar la carpeta de escaneos.
- Instalador y desinstaladores en español e inglés.
- Documentación bilingüe en `README.md`, `README.en.md` y `docs/`.

### Instalador
- `hpcups` 3.26.6 universal con libjpeg-turbo 3.1.2 estático.
- `hp-scan` 3.26.6 universal con net-snmp 5.9.5.2 y libusb 1.0.30 estáticos.
- `hp-wificonfig` 3.26.6 universal.
- PPDs y `models.dat` de HPLIP 3.26.6.

### GitHub
- README de usuario en español e inglés.
- Guías de instalación, uso, WiFi, problemas, privacidad, desarrollo y releases.
- Plantillas de issues y PR.
- CI de compilación y workflow de release con checksums.
- Scripts `verify-no-personal-data.sh`, `verify-vendor.sh` y `release.sh`.

### Limitaciones conocidas
- La app no está notarizada por Apple; macOS puede pedir clic derecho > Abrir.
- El escaneo WiFi y la impresión se han verificado en la F4580. La prueba USB final con HPLIP 3.26.6 queda pendiente por falta de cable; la ruta USB no ha cambiado.
- La F4580 solo admite WiFi de 2,4 GHz y no usa AirPrint.

## v2.4.0 — 2026-12-10