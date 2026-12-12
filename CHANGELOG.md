# Changelog

## 0.3.0 beta

- Start a local scan with one action. Inspect the largest results alongside folder paths and side effects.
- Limit bulk selection to visible rebuildable items. Hidden selections are counted and can be revealed.
- Review the complete selection before entering a beta code. Moving to Trash still requires separate confirmation.
- Show moved and skipped items separately and refresh available space when the app regains focus.
- Load the rule library and logo from the installed app, and test both after extracting the ZIP.

## 0.2.x beta

- Hardened cleanup with protected-path, symlink, running-app and open-file checks.
- Unknown caches now require Review, and sensitive application runtimes are protected.
- Added storage rules, folder inspection, scan-completeness guards, and free-space reporting.
- Corrected misleading reclaimed-space wording.
- Added native regression tests and macOS CI.

## 2026-07-04

### Fixed

- Fixed a packaged-app launch crash caused by SwiftPM's generated `Bundle.module` resource accessor looking for `nomospace_nomospace.bundle` in the development `.build` directory after the app was moved or downloaded.
- The storage rule loader now resolves `storage-rules.json` from packaged app resources first, then executable-adjacent resources, then the source-tree fallback used during local development.
- `scripts/package-app.sh` now validates the packaged app while the build-output resource bundle is temporarily hidden, so release packaging fails if the app accidentally depends on the repo's `.build` folder.
