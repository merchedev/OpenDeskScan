# Publicar una release

## Versionado

Se usa SemVer: `MAJOR.MINOR.PATCH`.

- `MAJOR`: cambios incompatibles.
- `MINOR`: funciones nuevas compatibles.
- `PATCH`: correcciones.

La versión se guarda en `VERSION` y se documenta en `CHANGELOG.md`.

## Checklist

1. Actualiza `VERSION`.
2. Añade la entrada en `CHANGELOG.md`.
3. Revisa CVEs de HPLIP, net-snmp y libusb.
4. Ejecuta `./scripts/build-all.sh`.
5. Prueba en un Mac limpio o en una cuenta nueva:
   - Instalación.
   - Escaneo USB.
   - Escaneo WiFi.
   - Impresión por IP.
   - OCR, perfiles y borradores.
   - Migración desde la versión anterior.
   - Desinstalación.
6. Comprueba que no hay datos personales:
   - IPs, MACs, números de serie y SSIDs reales.
   - Rutas de usuario.
   - Firmas y checksums.
7. Crea el tag `vX.Y.Z`.
8. Publica la release con:
   - `OpenDeskScan vX.Y.Z.pkg`
   - `OpenDeskScan vX.Y.Z.zip`
   - `SHA256SUMS.txt`
9. Verifica la página de release y los enlaces de descarga.

## GitHub Actions

- `.github/workflows/build.yml`: comprueba que la app compila en cada push/PR.
- `.github/workflows/release.yml`: al crear un tag `v*`, compila, genera checksums y publica la release.

## Firma

La app se firma de forma ad-hoc. El `.pkg` no está firmado con un certificado de Apple. Por eso los usuarios deben usar **clic derecho > Abrir** la primera vez.

Si en el futuro hay una cuenta de Apple Developer:

- Firmar la app con Developer ID.
- Firmar el `.pkg`.
- Notarizar con `notarytool`.
- Grapar el ticket.
- Añadir los secretos al workflow de GitHub.

## Checksums

Genera el archivo:

```bash
cd dist
cp "OpenDeskScan v2.6.0.pkg" "OpenDeskScan.v2.6.0.pkg"
cp "OpenDeskScan v2.6.0.zip" "OpenDeskScan.v2.6.0.zip"
shasum -a 256 "OpenDeskScan.v2.6.0.pkg" "OpenDeskScan.v2.6.0.zip" > SHA256SUMS.txt
```

Adjunta `SHA256SUMS.txt` a la release. El usuario puede comprobarlo con:

```bash
shasum -a 256 -c SHA256SUMS.txt
```

## Notas de release

Usa `docs/releases/vX.Y.Z.md` como cuerpo de la release. Incluye:

- Novedades.
- Instalación.
- Requisitos.
- Problemas conocidos.
- Créditos.
