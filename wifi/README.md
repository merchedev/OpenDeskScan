# hp-wificonfig

Configuración WiFi por USB para impresoras HP compatibles, sin depender del
software antiguo de HP.

## Uso

```bash
hp-wificonfig list --json
hp-wificonfig scan --device "hp:/usb/Deskjet_F4500_series?serial=..." --json
hp-wificonfig connect --device "hp:/usb/..." --ssid "MiRedWiFi" --password-stdin --json
hp-wificonfig status --device "hp:/usb/..." --json
```

La contraseña se lee de la terminal o de `stdin`; no se acepta por argumentos y
no se escribe en la salida. `--debug` muestra el XML intercambiado con la
contraseña redactada.

## Protocolo

La herramienta usa el canal USB `HP-WIFICONFIG` de HPLIP (`hpmud`) y el
protocolo USB XML de los modelos con `wifi-config=1`:

- `GetAdaptorListRequest`
- `SetAdaptorPowerRequest`
- `UndirectedScanRequest`
- `AssociateRequest`
- `GetIPConfigurationRequest`

La implementación de referencia de HPLIP está en `base/wifi.py` y
`ui5/wifisetupdialog.py`.

## Añadir más impresoras

`wifi-config` se consulta en `models.dat` de HPLIP:

- `1` → USB XML (implementado aquí).
- `3` → LEDM (pendiente; se puede añadir un backend nuevo).
- Otros valores → requieren un backend específico.

La estructura actual concentra el protocolo USB XML en `hp-wificonfig.c`.
Para añadir LEDM u otro protocolo, se recomienda separar las operaciones en
un backend con esta interfaz:

```text
list_adapters()
set_power()
scan_networks()
associate()
get_ip_configuration()
```

La app deberá seguir usando el mismo JSON, así que un backend nuevo no requiere
cambios en la interfaz de la app.

## Compilar

```bash
./scripts/build-wificonfig.sh
```

Descarga HPLIP 3.26.6 y libusb 1.0.30 en `build/` y genera
`build/hp-wificonfig` universal (x86_64 + arm64). Después se copia a
`vendor/hp-wificonfig` para empaquetarlo.

## Licencia

El transporte y el protocolo están basados en HPLIP, GPL-2.0-or-later.
El código propio de `hp-wificonfig` se distribuye con la misma licencia que el
resto del proyecto.
