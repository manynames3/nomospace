# Deployment

nomospace has two deployable surfaces:

- Native macOS app bundle for demos and beta testing.
- Static sales landing page on Cloudflare Pages.

## macOS app

Build and package the local evaluation app:

```sh
scripts/test.sh
scripts/package-app.sh
scripts/package-download.sh
open .build/release/nomospace.app
```

Local and CI builds use ad hoc signing by default. Packaging includes the rule
library and logo, validates the signature, extracts the ZIP to a temporary
directory and runs the extracted executable's self-test.

## Website distribution

For a local Developer ID Application identity and an existing notarytool
Keychain profile, set `DEVELOPER_ID_APPLICATION` to the identity name or
fingerprint and `NOTARY_PROFILE` to the profile name before running
`scripts/package-download.sh`. The script submits to Apple, staples the
ticket, and checks Gatekeeper. Keep credentials in Keychain.

For a cloud-managed Developer ID, use Xcode Organizer's Developer ID
distribution with the paid team and upload for notarization. Export the
accepted archive, verify the stapled ticket and zip the exported app
using `ditto -c -k --norsrc --keepParent`. Never substitute the CI build.

Verify the release ZIP in an empty directory before linking it on the site.

```sh
ditto -x -k nomospace-evaluation.zip .
codesign --verify --deep --strict nomospace.app
xcrun stapler validate nomospace.app
spctl --assess --type execute --verbose=4 nomospace.app
nomospace.app/Contents/MacOS/nomospace --self-test
shasum -a 256 nomospace-evaluation.zip
```

Compare the downloaded release checksum with the verified ZIP. Keep the
previous release available for rollback. The beta uses manual access codes.

## Cloudflare Pages

The sales page is a static site in `landing/`.

Production URL:

[https://nomospace.pages.dev](https://nomospace.pages.dev)

Local preview:

```sh
python3 -m http.server 8788 -d landing
```

Regenerate page assets:

```sh
swift scripts/make-landing-assets.swift
```

Deploy:

```sh
wrangler pages deploy landing --project-name nomospace --branch main
```

The project config is in `wrangler.toml`.
