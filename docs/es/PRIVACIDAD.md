# Privacidad

## Resumen

OpenDeskScan funciona en tu Mac y en tu red local. No tiene cuentas, nube, analítica ni telemetría.

- No se envía ningún dato a servidores de OpenDeskScan.
- No se venden datos ni se comparten con terceros.
- Los documentos se procesan en el Mac.
- La app solo se comunica con la impresora y con CUPS en el Mac.

## Qué se guarda en el Mac

| Dato | Dónde | Para qué |
|---|---|---|
| Escaneos finales | `~/Pictures/OpenDeskScan` | Tus documentos |
| Perfiles | `~/Library/Application Support/OpenDeskScan/profiles.json` | Ajustes de escaneo |
| Borradores | `~/Library/Application Support/OpenDeskScan/Drafts` | Recuperar documentos sin guardar |
| Ajustes | Preferencias de macOS | IP de la impresora, conexión del escáner y tamaño de papel |

No se guardan contraseñas WiFi en la app.

## Contraseña WiFi

La contraseña WiFi se escribe en la ventana **Configurar impresora WiFi**.

- Se envía a la impresora por el cable USB.
- No se guarda en la app.
- No se escribe en los logs.
- La impresora la guarda para conectarse a la red.

## Red

- La app se comunica con la impresora en la red local para escanear e imprimir.
- El escaneo WiFi usa HPLIP y SNMP.
- La impresión usa `socket://IP:9100` y CUPS.
- No hay conexiones a servicios externos.
- La detección de áreas de **Escanear y dividir** se hace en el Mac con Vision; la imagen no se envía a ningún servicio.

## Escaneos y borradores

Los escaneos y borradores se guardan sin cifrar, en las carpetas indicadas. La app crea sus carpetas con permisos privados (`700`) y los archivos nuevos con permisos de solo lectura para el usuario (`600`).

Para proteger los documentos en reposo, usa **FileVault** y bloquea el Mac cuando no lo uses.

## Compartir la impresora

La cola se crea **sin compartir en la red** por defecto. Si la compartes manualmente desde CUPS, otros equipos de la red podrían imprimir en ella.

## Reportar un problema

Al abrir un issue, no incluyas:

- IPs reales.
- Direcciones MAC.
- Números de serie.
- Nombres de redes WiFi.
- Documentos escaneados.

Usa ejemplos como `192.168.1.100`, `AA:BB:CC:DD:EE:FF` o `MiRedWiFi`.

## Cambios en esta política

Si en el futuro se añade una función que use la red de otra forma, se documentará aquí y en las notas de la release.
