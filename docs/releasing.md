# Maintainer release guide

1. Update the version in `Cargo.toml` and refresh the root package version in `Cargo.lock`. Write bilingual notes in `docs/releases/vVERSION.md`. Describe the tested platforms, packaging, signing and any migration steps.
2. Run `npm ci --prefix ui`, `./scripts/test.sh` and `./scripts/release.sh` on a Mac. The package version comes from Cargo. The release script verifies the application signature and produces a ZIP with its SHA-256 file in `target/distribution/`.
3. Merge the release commit into main and check both macOS jobs. Tag that exact commit, for example `git tag -a v0.1.0 -m "KeyIsle 0.1.0"`, then push the tag. The workflow builds Apple silicon and Intel packages and creates a draft after both jobs pass.
4. Verify the tag, the two ZIPs and their matching checksums in the draft. Mark a preview as a pre-release, then publish it. To correct published binaries, use a new version.

The current pipeline uses ad-hoc signing. Developer ID distribution would require a maintainer certificate, Apple notarization and stapling before archiving.
