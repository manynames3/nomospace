# NomoSpace for macOS

The scan opens on demand. The toolbar keeps History, Help and secondary
actions available without taking space from the results. The results view
uses a size-ordered list and a separate folder inspector. The checkboxes
control selection. Highlighting a row changes the inspector only.

## Visual conventions

- Use native SwiftUI controls, SF Symbols and the bundled glass mark.
- Use the adaptive light and dark colors in Design.swift. Mint highlights
  the primary action and the current row.
- Only explicitly rebuildable, eligible results qualify for bulk selection.
  Every risk level has a text label. A blocked path carries a reason.
- The first screen shows capacity. The segmented results bar shows the
  estimated sizes of all findings, including inspection-only folders.
- The receipt lists content moved to Trash. Check available capacity
  separately after emptying Trash.

## Release checks

1. Inspect the start, scan, results, review and receipt screens in both appearances.
2. At the minimum window size, check long folder names, long paths and the selection bar.
3. Check the keyboard and VoiceOver labels for each checkbox and inspector action.
4. Filter before bulk selection and confirm hidden selections remain visible in the count.
5. Check that an incomplete scan or a protected path cannot authorize a move.
6. Check that activating a code returns to the review without moving anything.
7. Verify the downloaded ZIP with the steps in [Deployment](DEPLOYMENT.md).

## Reviewing the build

GitHub Actions packages an **ad-hoc signed, unnotarized review ZIP** as a
short-lived workflow artifact. This is for an authorized Mac UI review only,
not a public release. Verify the commit and its build provenance and do not
present the artifact as notarized production software.

## Native UI previews

The README and website display two reproducible captures of the actual native
SwiftUI components, stored under docs/assets. Both are visibly labeled SAMPLE
DATA. The DEBUG-only preview exporter avoids scanning anyone's files. These
captures are not a claim that the unnotarized beta has passed hands-on user QA.
