# Solución de problemas

## macOS no abre el instalador o la app

La app no está notarizada por Apple.

1. Haz clic derecho sobre el `.pkg` o la app.
2. Elige **Abrir**.
3. Confirma **Abrir**.

Si sigue bloqueada: **Ajustes del Sistema > Privacidad y seguridad > Abrir igualmente**.

## Image Capture o Vista Previa no ven el escáner

Es normal. Apple no incluye driver ICA para la F4580. Usa OpenDeskScan.

## No encuentra la impresora por USB

- Comprueba el cable y que la impresora esté encendida.
- Prueba otro puerto USB.
- Cierra y vuelve a abrir la ventana de configuración.
- Si la impresora está conectada por WiFi, el USB no es necesario para escanear; solo para configurar la WiFi.

## El escaneo WiFi falla

- Comprueba que el Mac y la impresora están en la misma red.
- Usa una red de **2,4 GHz**.
- Comprueba la IP en el informe de red de la impresora.
- Desactiva el aislamiento de clientes o la red de invitados del router.
- El escaneo WiFi usa SNMP y el canal de HPLIP; no usa el puerto 9100.
- Si no funciona, usa USB.

## La impresión sale en blanco o no imprime

- No uses el driver genérico “HP DeskJet Series” de macOS. Usa **Impresora > Añadir impresora por IP…**.
- Comprueba que la cola usa el PPD compatible de OpenDeskScan.
- Imprime una página de prueba desde la app.
- Comprueba que la impresora tiene tinta y papel.
- Si la cola antigua falla, elimínala en **Ajustes del Sistema > Impresoras y escáneres** y vuelve a crearla con la app.

## El OCR tarda mucho

El OCR se ejecuta al guardar y trabaja página a página. A 300 ppp es rápido; a 600 o 1200 ppp tarda más. Para documentos normales, 300 ppp suele ser suficiente.

## El OCR no reconoce bien el texto

- Usa 300 ppp o más.
- Comprueba que la página está recta y bien recortada.
- El OCR funciona mejor con texto impreso que con letra manuscrita.

## He perdido un documento

- Abre **Borradores sin terminar** en Inicio.
- Los borradores se guardan automáticamente hasta que guardas o descartas.
- Los escaneos guardados están en `~/Pictures/OpenDeskScan` o en la carpeta que hayas elegido.

## Quiero cambiar la carpeta de escaneos

Menú de la app > **Cambiar carpeta de escaneos…**. Los archivos ya guardados no se mueven; solo cambia la carpeta de los nuevos.

## Quiero desinstalarlo

Usa `Desinstalar OpenDeskScan.command` o `Uninstall OpenDeskScan.command` del ZIP. No borra tus escaneos, perfiles ni borradores.

## Cómo pedir ayuda

Abre un issue en GitHub con:

- Versión de OpenDeskScan.
- Versión de macOS.
- Mac Intel o Apple Silicon.
- Conexión USB o WiFi.
- Pasos para reproducirlo.

**No publiques IPs reales, MACs, números de serie ni nombres de redes WiFi.** Cámbialos por ejemplos.
