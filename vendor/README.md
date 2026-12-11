# Binarios de HPLIP

- `hp-scan`: binario universal (x86_64 + arm64) del port de HPLIP para macOS, con escaneo por USB y por red.
  - Origen: https://github.com/squatchus/hp-deskjet-2320-macos-driver
  - HPLIP: 3.26.6
  - libusb: 1.0.30 (estático)
  - net-snmp: 5.9.5.2 (estático, sin OpenSSL; solo SNMPv1/v2c)
  - Deployment target: macOS 13.0
  - Compilación reproducible: `scripts/build-scanner-net.sh`
  - Licencia: GPL-2.0-or-later; net-snmp bajo licencias BSD/MIT-CMU (texto en `net-snmp-COPYING.txt`)
  - El escaneo por red usa `hpaio:/net/Deskjet_F4500_series?ip=…`; el USB sigue siendo el dispositivo por defecto.
- `hp-wificonfig`: CLI universal (x86_64 + arm64) para configurar WiFi por USB en modelos con `wifi-config=1`, como la HP Deskjet F4500/F4580.
  - Código fuente: `wifi/hp-wificonfig.c`.
  - Compilación reproducible: `scripts/build-wificonfig.sh` (HPLIP 3.26.6 + libusb 1.0.30).
  - Licencia: GPL-2.0-or-later.
- `hpcups`: filtro CUPS universal (x86_64 + arm64) de HPLIP 3.26.6, compilado para macOS.
  - Origen: https://github.com/squatchus/hp-deskjet-2320-macos-driver (script adaptado)
  - Compilación reproducible: `scripts/build-hpcups.sh` (HPLIP 3.26.6 + libjpeg-turbo 3.1.2 estático).
  - libjpeg-turbo: 3.1.2 (estático, sin SIMD; licencias IJG/BSD, texto en `libjpeg-turbo-LICENSE.md`).
  - Licencia: GPL-2.0-or-later.
- `ppd/hp-deskjet_f4500_series.ppd`: PPD oficial de HPLIP 3.26.6 para la HP Deskjet F4500/F4580, con `cupsFilter` apuntando a `/Library/Printers/hplip/hpcups`.
  - Origen: HPLIP 3.26.6.
  - Licencia: GPL-2.0-or-later.
- `ppd/hp-deskjet_f4580_compat.ppd`: PPD compatible de la serie 2300 (`Pyramid15`, PCL3GUI2) que sí imprime en la F4580 de este proyecto. La app lo usa para las colas nuevas.
  - Origen: HPLIP 3.26.6 / port de macOS `hp-deskjet-2320-macos-driver`.
  - Licencia: GPL-2.0-or-later.
- `models.dat`: base de modelos de HPLIP 3.26.6.
  - Origen: HPLIP, https://developers.hp.com/hp-linux-imaging-and-printing
  - Licencia: GPL-2.0-or-later

Los binarios se incluyen para que `scripts/build-all.sh` pueda generar el instalador sin descargar HPLIP ni compilar el backend en cada build. El código fuente y el proceso de compilación están en el repositorio upstream y en `scripts/build-scanner-net.sh`, `scripts/build-wificonfig.sh` y `scripts/build-hpcups.sh`.
