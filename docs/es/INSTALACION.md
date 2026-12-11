# Instalación y desinstalación

![Ventana principal](../assets/main-es.png)

## Requisitos

- macOS 13 Ventura o posterior.
- Mac Intel o Apple Silicon.
- HP Deskjet F4580 encendida.
- Cable USB o la misma red WiFi que el Mac.
- Contraseña de administrador para instalar.

No hace falta Homebrew, HP Smart ni ningún driver de HP.

## Instalar

1. Descarga `OpenDeskScan v2.5.0.pkg` desde la página de releases.
2. Haz doble clic en el `.pkg`.
3. Si macOS dice que no puede abrir un programa de un desarrollador no identificado:
   - Haz clic derecho sobre el `.pkg`.
   - Elige **Abrir** y confirma **Abrir**.
4. Escribe la contraseña de administrador.
5. Abre **OpenDeskScan** desde Aplicaciones.

La app no está notarizada por Apple. Por eso el instalador y la app pueden mostrar el aviso de Gatekeeper. Es normal en un proyecto open source sin cuenta de desarrollador de Apple.

Si la app sigue bloqueada:

1. Abre **Ajustes del Sistema > Privacidad y seguridad**.
2. Busca el aviso sobre OpenDeskScan.
3. Pulsa **Abrir igualmente**.

## Primer arranque

La primera vez, OpenDeskScan:

- Crea su carpeta de datos en `~/Library/Application Support/OpenDeskScan`.
- Copia perfiles y borradores de la versión anterior si existían.
- Crea la carpeta de escaneos `~/Pictures/OpenDeskScan`.
- Puede ofrecerte usar o copiar los escaneos antiguos de `~/Pictures/Escaneos`.

No se borra nada de la versión anterior. La carpeta antigua se conserva como copia.

## Dónde se guarda todo

| Contenido | Ruta |
|---|---|
| Escaneos finales | `~/Pictures/OpenDeskScan` (configurable) |
| Perfiles | `~/Library/Application Support/OpenDeskScan/profiles.json` |
| Borradores | `~/Library/Application Support/OpenDeskScan/Drafts` |
| Escaneos de versiones anteriores | `~/Pictures/Escaneos` |
| Datos de versiones anteriores | `~/Library/Application Support/Escanear HP F4580` |

Puedes cambiar la carpeta de escaneos desde el menú de la app: **Cambiar carpeta de escaneos…**.

## Desinstalar

En el ZIP del instalador hay dos desinstaladores:

- `Desinstalar OpenDeskScan.command` (español).
- `Uninstall OpenDeskScan.command` (inglés).

Haz doble clic en uno de ellos y escribe la contraseña de administrador. El desinstalador:

- Elimina la app, los binarios de HPLIP y los enlaces de `/usr/local/bin`.
- Pregunta si quieres eliminar también la cola de impresión creada por la app.
- **No borra** tus escaneos, perfiles ni borradores.

Si quieres borrar también tus datos personales, elimina manualmente:

- `~/Pictures/OpenDeskScan`
- `~/Library/Application Support/OpenDeskScan`

Y, si vienen de la versión anterior:

- `~/Pictures/Escaneos`
- `~/Library/Application Support/Escanear HP F4580`
