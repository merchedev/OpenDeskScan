# WiFi: configurar, escanear e imprimir

![Conexión del escáner](../assets/scanner-es.png)

La F4580 solo admite redes de **2,4 GHz**. No puede conectarse a 5 GHz ni usar AirPrint.

## Configurar la impresora por USB

![Configurar impresora WiFi](../assets/wifi-es.png)

La configuración WiFi se hace una vez, con la impresora conectada por USB.

1. Conecta la impresora al Mac por USB y enciéndela.
2. Menú **Impresora > Configurar impresora WiFi…**.
3. Pulsa **Buscar redes WiFi** o escribe el SSID manualmente.
4. Elige una red de 2,4 GHz.
5. Escribe la contraseña y pulsa **Conectar impresora**.
6. Cuando obtenga una IP, desconecta el USB.

La contraseña se envía por USB a la impresora y **no se guarda** en la app.

La ventana muestra la **MAC WiFi**. Para mantener siempre la misma IP, crea una **reserva DHCP** en el router con esa MAC.

## Escanear por WiFi

La impresora y el Mac deben estar en la misma red.

1. Menú **Escáner > Conexión del escáner…**.
2. Elige **WiFi** y escribe la IP de la impresora.
3. Pulsa **Probar escaneo**. La app escanea una página pequeña en gris a 75 ppp y la descarta.
4. Cierra la ventana. En Inicio verás **Escáner: WiFi · IP**.
5. Escanea como siempre.

Si la prueba falla:

- Comprueba que la IP es correcta.
- Comprueba que el Mac y la impresora están en la misma red.
- La red debe ser de 2,4 GHz.
- El router no debe tener aislamiento de clientes.
- El escaneo WiFi usa SNMP (161/udp) y el canal de escaneo de HPLIP; no usa el puerto 9100.
- Si no funciona, vuelve a **USB** en la misma ventana.

## Imprimir por IP

![Añadir impresora por IP](../assets/print-es.png)

1. Menú **Impresora > Añadir impresora por IP…**.
2. Escribe la IP de la impresora y pulsa **Probar conexión**.
3. Elige el nombre de la cola. CUPS no permite espacios; la app convierte `HP DeskJet F4580 WiFi` en `HP_DeskJet_F4580_WiFi`.
4. Pulsa **Añadir impresora al Mac**.
5. Imprime una página de prueba.

La app usa `socket://IP:9100`, el filtro `hpcups` y el PPD compatible incluido. La cola se crea **sin compartir en la red** por defecto.

Si cambia la IP de la impresora, vuelve a ejecutar esta ventana o crea una reserva DHCP.

## Comprobar la red de la impresora

Si no sabes la IP:

- En la impresora, mantén pulsado el botón **Scan** unos segundos para imprimir el informe de red.
- O consulta la lista de dispositivos del router.

La app también muestra la IP y la MAC en **Configurar impresora WiFi…** cuando la impresora está por USB.
