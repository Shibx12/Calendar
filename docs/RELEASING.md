# Releasing CalendarBar

CalendarBar releases are Developer ID signed, notarized by Apple, stapled, and published with a Sparkle 2 appcast. Pushing a `v*` tag starts `.github/workflows/release.yml`.

## One-time setup

1. Export the `Developer ID Application` certificate and private key as a password-protected `.p12` file.
2. Resolve the package and run `.build/artifacts/sparkle/Sparkle/bin/generate_keys`. Export the private key with `.build/artifacts/sparkle/Sparkle/bin/generate_keys -x sparkle-private-key` and move it immediately into secure secret storage.
3. Configure these GitHub Actions secrets:

   - `APPLE_CERTIFICATE_BASE64`: base64-encoded `.p12`
   - `APPLE_CERTIFICATE_PASSWORD`: `.p12` password
   - `KEYCHAIN_PASSWORD`: temporary CI keychain password
   - `DEVELOPER_ID_APPLICATION`: full signing identity, for example `Developer ID Application: Name (TEAMID)`
   - `APPLE_ID`: notarization Apple ID
   - `APPLE_TEAM_ID`: Apple Developer team identifier
   - `APPLE_APP_SPECIFIC_PASSWORD`: app-specific password for notarization
   - `SPARKLE_PUBLIC_KEY`: public EdDSA key printed by `generate_keys`
   - `SPARKLE_PRIVATE_KEY`: exported private EdDSA key used only by the release workflow

The Sparkle private key and Apple certificate must never be committed to the repository.

## Publish

```bash
git tag v1.1.0
git push origin v1.1.0
```

The workflow runs the test suite, embeds Sparkle, signs with hardened runtime, submits the application to Apple, staples the notarization ticket, signs the update archive, generates `appcast.xml`, and publishes both files to GitHub Releases.

Local `make app` builds remain ad-hoc signed and intentionally disable the updater because they do not contain the production Sparkle public key.
