# Uso

![Editor de perfil](../assets/profile-es.png)

## Perfiles

Un perfil guarda:

- Color o gris.
- Resolución: 75, 100, 150, 200, 300, 600, 1200 ppp o una personalizada.
- Formato: PDF + OCR, PDF + OCR + TXT, PDF o PNG.
- Calidad JPEG cuando el formato usa OCR.

El tamaño o recorte **no** forma parte del perfil: se elige al escanear cada página.

Puedes crear, editar, duplicar y eliminar perfiles desde Inicio. El perfil queda fijado al empezar el documento; para cambiar de perfil, guarda y empieza otro documento.

## Escanear

1. Elige un perfil y pulsa **Escanear**.
2. Por defecto se usa **Automático**, que detecta el borde del papel o del documento.
3. Si quieres elegir el tamaño antes de escanear, usa **Escanear con opciones…**.
4. La página aparece en la lista. Puedes seguir escaneando, insertar, reemplazar, mover o eliminar páginas.

La app conserva el escaneo completo de cada página, así que puedes ampliar el recorte o recuperar toda la hoja después.

## Escanear y dividir

Sirve para aprovechar todo el cristal del escáner:

- Cuatro tickets colocados a la vez, cada uno en su propio archivo.
- Dos A5 colocados uno al lado del otro, cada uno como página de un mismo documento.

1. En Inicio, pulsa **Escanear y dividir…**. Desde un documento abierto también está en el menú del botón **Escanear**.
2. La app escanea **toda la superficie** y busca varias áreas.
3. Revisa las áreas detectadas:
   - Arrastra un área para moverla.
   - Arrastra sus esquinas para cambiar el tamaño.
   - **Añadir área** dibuja una nueva.
   - **Dividir** corta por el pasillo blanco más ancho.
   - **Girar todo** corrige un escaneo colocado de lado.
   - **Ordenar** aplica el orden de lectura.
4. Elige **Guardar como**:
   - **Un documento**: todas las áreas serán páginas del mismo PDF.
   - **Documentos separados**: cada área será un archivo independiente.
5. Pulsa **Añadir N páginas** o **Crear N documentos**.

En un lote, la barra lateral agrupa las páginas por documento. Puedes renombrar cada documento y el nombre se usará para el archivo. Al pulsar **Guardar todo** se crea un archivo por documento; el OCR se aplica a cada uno por separado.

Si la detección no encuentra varias áreas, el escaneo completo aparece como una sola área y puedes dividirla a mano. La detección automática es una ayuda, no es obligatoria.

Con un perfil PNG solo se puede guardar una imagen por documento; para dividir varias áreas se crean documentos separados.

## Revisar y editar

Con una página seleccionada puedes:

- **Reemplazar**: vuelve a escanearla y ocupa el mismo lugar.
- **Cambiar tamaño**: recalcula el recorte desde el escaneo completo.
- **Recortar**: presets A4/A5/Foto/Recibo/1:1/4:3/Libre o recorte libre.
- **Rotar**: 90° a la izquierda, 90° a la derecha o 180°.
- **Mover**: arrastra la miniatura o usa Subir/Bajar.
- **Restablecer**: vuelve a la versión original de la página.
- **Eliminar**: se puede deshacer mientras el documento esté abierto.

Deshacer y rehacer están en la barra de herramientas y en `Cmd+Z` / `Cmd+Shift+Z`.

## OCR y guardado

El OCR se aplica **al guardar**, no al escanear ni al recortar. Así puedes editar la página sin repetir el OCR.

- **PDF + OCR**: PDF buscable con texto seleccionable.
- **PDF + OCR + TXT**: además crea un `.txt` con el texto de todas las páginas.
- **PDF**: solo imagen, sin OCR.
- **PNG**: una sola imagen por documento.

Al guardar, las páginas se unen en el orden actual. El archivo final se guarda en la carpeta de escaneos configurada.

## Borradores

Cada cambio se guarda automáticamente como borrador. Si cierras la app sin terminar, al volver a abrirla aparece en **Borradores sin terminar** y puedes recuperarlo o descartarlo.

Los borradores se eliminan al guardar o descartar el documento. Hasta entonces pueden ocupar espacio.

## Carpeta de escaneos

Por defecto: `~/Pictures/OpenDeskScan`.

Puedes cambiarla desde el menú de la app. Los escaneos antiguos de `~/Pictures/Escaneos` no se mueven automáticamente; la app te ofrece usar esa carpeta o copiar los archivos la primera vez.

## Imprimir

La app puede crear una cola de impresión por IP con el driver incluido. Consulta [WiFi](WIFI.md) para configurar la impresora y la cola.
