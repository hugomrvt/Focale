# Contributing to Focale

Hugo Mourlevat (@hugomrvt) maintains the project. Feedback is welcome through issues. Pull requests and merges in this repository are reserved for the maintainer. You can fork the project under its [license](LICENSE).

## Report an issue

Use English. Include the Focale version, macOS version, processor family, image dimensions, file type and the smallest sequence that reproduces the problem. A synthetic example is best. Remove names, location data, file paths and personal photos from screenshots and logs.

## Change review

Keep one behavior change per branch. Use a short branch name such as `fix/transparent-edges`. Give each commit and pull request a concise English title such as `fix(export): preserve transparent edges in PNG copies`. Explain what changed, how to verify it and how to roll it back.

Run the [test and build checks](Docs/Testing.md) before merging. Include a regression test for behavior changes and inspect affected previews and exports. Squash the approved pull request into one commit. Keep the title and body focused on the change.

## Releases

New releases use `MAJOR.MINOR.PATCH` and an increasing macOS build number. Tag the reviewed commit as `vMAJOR.MINOR.PATCH`. Record user-visible changes, compatibility notes and known limitations in the changelog. Verify the app, installers, source archive and checksums from a clean checkout before publishing. Release preparation and publication are manual.
