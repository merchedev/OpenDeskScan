# Contributing to OpenDeskScan

Thanks for helping. OpenDeskScan is a macOS app for HP scanners/printers that no longer have official drivers. Spanish and English contributions are welcome.

## Before you start

- Use macOS 13 or later.
- Install Xcode Command Line Tools: `xcode-select --install`.
- For `hpcups` changes, install CUPS headers: `brew install cups cmake`.

## Build and test

```bash
./scripts/build-all.sh
```

The installer is generated in `dist/`. For a quick compile check:

```bash
swiftc -typecheck -sdk "$(xcrun --show-sdk-path)" \
  -target arm64-apple-macos13.0 \
  -framework SwiftUI -framework AppKit -framework PDFKit \
  -framework UniformTypeIdentifiers app/*.swift
```

Before opening a PR:

- Test USB and Wi-Fi scanning if your change touches the scanner.
- Test printing if your change touches `hpcups`, PPDs, or CUPS.
- Test the app in Spanish and English.
- Run `./scripts/verify-no-personal-data.sh`.
- Do not include personal IPs, MACs, serial numbers, SSIDs, or scanned documents.

## Code style

- Follow the existing Swift style and Spanish/English string pattern.
- User-facing strings must be localizable. Add Spanish keys and English translations in `app/Resources/en.lproj/Localizable.strings`.
- Keep process execution argument-based; do not use shell strings.
- Never store passwords.
- Keep file permissions private for user data.
- Keep new dependencies optional and documented.

## Pull requests

- Keep changes focused.
- Explain what changed and why.
- Add screenshots for UI changes, with generic data.
- Mention the macOS version and Mac architecture you tested.
- Update `CHANGELOG.md` if the change is user-facing.

## License

Contributions are accepted under **GPL-2.0-or-later**, consistent with HPLIP and the macOS port.

## Reporting security issues

Do not open a public issue with an exploit. Describe the problem without sensitive details and ask for a private channel in the issue. If GitHub Security Advisories are enabled, use them.
