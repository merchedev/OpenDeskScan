# Publishing a release

## Versioning

SemVer: `MAJOR.MINOR.PATCH`.

- `MAJOR`: incompatible changes.
- `MINOR`: new compatible features.
- `PATCH`: fixes.

The version is stored in `VERSION` and documented in `CHANGELOG.md`.

## Checklist

1. Update `VERSION`.
2. Add the entry to `CHANGELOG.md`.
3. Check HPLIP, net-snmp, and libusb CVEs.
4. Run `./scripts/build-all.sh`.
5. Test on a clean Mac or a new user account:
   - Installation.
   - USB scanning.
   - Wi-Fi scanning.
   - Printing by IP.
   - OCR, profiles, and drafts.
   - Migration from the previous version.
   - Uninstall.
6. Check that there is no personal data:
   - Real IPs, MACs, serial numbers, and SSIDs.
   - User home paths.
   - Signatures and checksums.
7. Create the `vX.Y.Z` tag.
8. Publish the release with:
   - `OpenDeskScan vX.Y.Z.pkg`
   - `OpenDeskScan vX.Y.Z.zip`
   - `SHA256SUMS.txt`
9. Verify the release page and download links.

## GitHub Actions

- `.github/workflows/build.yml`: checks that the app builds on every push/PR.
- `.github/workflows/release.yml`: on a `v*` tag, builds, generates checksums, and publishes the release.

## Signing

The app is ad-hoc signed. The `.pkg` is not signed with an Apple certificate. Users must use **right-click > Open** the first time.

If an Apple Developer account becomes available:

- Sign the app with Developer ID.
- Sign the `.pkg`.
- Notarize with `notarytool`.
- Staple the ticket.
- Add the secrets to the GitHub workflow.

## Checksums

Generate the file:

```bash
cd dist
cp "OpenDeskScan v2.6.0.pkg" "OpenDeskScan.v2.6.0.pkg"
cp "OpenDeskScan v2.6.0.zip" "OpenDeskScan.v2.6.0.zip"
shasum -a 256 "OpenDeskScan.v2.6.0.pkg" "OpenDeskScan.v2.6.0.zip" > SHA256SUMS.txt
```

Attach `SHA256SUMS.txt` to the release. Users can verify it with:

```bash
shasum -a 256 -c SHA256SUMS.txt
```

## Release notes

Use `docs/releases/vX.Y.Z.md` as the release body. Include:

- What's new.
- Installation.
- Requirements.
- Known issues.
- Credits.
