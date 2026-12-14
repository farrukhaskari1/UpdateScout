# Publishing checklist

Use this checklist before making the repository public or creating a release.

## Before the first push

- Run `./scripts/check-public.sh` and `swift test`.
- Review `git status` and every file in the first public commit.
- Confirm commit authors use a GitHub noreply email if they do not want a
  personal address exposed in Git history.
- Do not add `.build`, `dist`, `.env` files, local JSON configuration, signing
  certificates, provisioning profiles, notarization credentials, or diagnostic
  output.
- Create the GitHub repository as private first, push, verify its contents, then
  change visibility to public.

## GitHub repository settings

- Enable secret scanning and push protection.
- Enable private vulnerability reporting.
- Protect the default branch and require the CI workflow to pass.
- Restrict workflow permissions to read-only by default. The included workflow
  already declares `contents: read`.

## Releases

- Keep Developer ID certificates and notarization credentials in the maintainer's
  keychain or encrypted CI secrets, never in repository files.
- Publish only the signed, notarized app archive and release notes.
- Verify the final archive with `codesign`, `spctl`, and notarization before
  attaching it to a GitHub release.
- Check the archive contents independently; do not upload an entire local working
  directory.

Secret scanners reduce risk but cannot prove that a repository is free of every
kind of sensitive information. A manual review is still required before changing
repository visibility.

## Signed releases and self-updates

1. Increase both version values in Resources/Info.plist. Use a stable three-part marketing version and an increasing numeric build.
2. Prepare the Developer ID Application identity and notarytool profile. Generate and retain a [Sparkle signing key](https://sparkle-project.org/documentation/) in the publisher keychain. Keep backups outside this checkout.
3. For local releases, export DEVELOPER_ID_APPLICATION, NOTARY_PROFILE and SPARKLE_PUBLIC_KEY. Run ./release.sh. Sparkle uses its default signing keychain account unless SPARKLE_PRIVATE_KEY is supplied. The script verifies that the signature matches the public key before producing metadata.
4. For GitHub Actions, protect the release environment with reviewers. Add DEVELOPER_ID_P12_BASE64, P12_PASSWORD, DEVELOPER_ID_APPLICATION, NOTARY_KEY_BASE64, NOTARY_KEY_ID, NOTARY_ISSUER and SPARKLE_PRIVATE_KEY as environment secrets. Set SPARKLE_PUBLIC_KEY as an environment variable. Use a team App Store Connect API key. Run Release on main with signing enabled. The default manual run is a dry run. A matching version tag on a commit reachable from main requests signing if the certificate is configured. It otherwise runs a universal build without publishing anything. Put the release notes in releases/vX.Y.Z.md before preparing a new version.
5. The workflow can refresh a draft targeting the same commit. It refuses to overwrite a published release or a draft targeting another commit. Review the draft and verify the stapled universal UpdateScout.zip, appcast.xml and update-scout.rb. Test upgrading from the previous build. Publish the stable release as latest to activate the feed. To distribute via a tap, place the generated update-scout.rb in the tap’s Casks directory after publication and test installation.

Local ad-hoc builds leave the Sparkle updater inactive. They cannot exercise production signing or live self-updates.
