# Créditos y avisos

Este proyecto usa y redistribuye componentes de terceros:

## HPLIP

- Proyecto: HP Linux Imaging and Printing (HPLIP)
- Autor: HP / Hewlett-Packard Development Company
- Web: https://developers.hp.com/hp-linux-imaging-and-printing
- Licencia: GPL-2.0-or-later
- Uso aquí: backend de escáner `hpaio`, transporte `libhpmud` (incluido el canal `HP-WIFICONFIG`), `models.dat`, binario `hp-scan` y herramienta `hp-wificonfig`.

## hp-deskjet-2320-macos-driver

- Proyecto: https://github.com/squatchus/hp-deskjet-2320-macos-driver
- Autor: squatchus y colaboradores
- Licencia: GPL-2.0-or-later
- Uso aquí: port de HPLIP a macOS, parches de compilación, binario universal `hp-scan` y filtro `hpcups` incluidos en `vendor/`.

El binario `vendor/hp-scan` se compiló a partir de ese proyecto con HPLIP 3.26.6, libusb 1.0.30 y net-snmp 5.9.5.2 (estático), con un deployment target de macOS 13.0. El código fuente correspondiente y el script de compilación están disponibles en el repositorio upstream indicado y en `scripts/build-scanner-net.sh`. `vendor/models.dat`, `vendor/ppd/hp-deskjet_f4500_series.ppd` y `vendor/ppd/hp-deskjet_f4580_compat.ppd` proceden de HPLIP 3.26.6 (el PPD compatible usa la clase de la serie 2300). El filtro `vendor/hpcups` se compiló desde HPLIP 3.26.6 con `scripts/build-hpcups.sh` y libjpeg-turbo 3.1.2 estático.

## net-snmp

- Proyecto: net-snmp
- Web: http://www.net-snmp.org/
- Licencia: varias licencias BSD/MIT-CMU. El texto completo está en `vendor/net-snmp-COPYING.txt`.
- Uso aquí: consultas SNMP para el descubrimiento y la apertura del escáner de red en `hp-scan`. Se enlaza de forma estática; no se redistribuye como biblioteca separada.

## libjpeg-turbo

- Proyecto: libjpeg-turbo
- Web: https://libjpeg-turbo.org/
- Licencia: IJG y BSD (ver `vendor/libjpeg-turbo-LICENSE.md`).
- Uso aquí: codificación JPEG interna del filtro `hpcups`. Se enlaza de forma estática en `vendor/hpcups`.

## Apple

- Vision, AppKit, Core Image y PDFKit son frameworks del sistema macOS.
- No se redistribuye código de Apple.

## Este proyecto

- App “OpenDeskScan”, herramientas `hp-ocr`, `hp-crop` y `hp-wificonfig`, instalador y scripts de build. La herramienta `hp-wificonfig` está basada en el protocolo y transporte open source de HPLIP.
- Licencia: GPL-2.0-or-later, para mantener compatibilidad con HPLIP y el port de macOS.

Este proyecto no está afiliado ni patrocinado por HP ni por Apple.
