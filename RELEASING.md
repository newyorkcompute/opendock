# Releasing OpenDock

Releases are built by the [Release workflow](.github/workflows/release.yml) on GitHub's
macOS runner. Merging a pull request that adds a version's [release notes](#release-notes) tags
the merge commit, and the tag builds a universal (Apple silicon + Intel) `OpenDock.app`,
zips it, attests the zip's [build provenance](#verifying-a-download), and publishes a GitHub
Release with the zip, its SHA-256 checksum, and those notes.

## Cutting a release

1. Open a pull request that adds `.github/release-notes/v<version>.md`, such as `v0.1.0.md`. Its
   **Check version** check says which version merging it releases, and fails if that version
   isn't newer than every version so far.

   A version with a suffix, like `v0.2.0-beta.1`, is a beta. Who is offered it depends on
   whether there's a full release yet: see [Betas](#betas).
2. Make sure `main` is green in CI, then merge it. **This publishes the release. Nothing asks
   again.**

The [Tag release workflow](.github/workflows/tag-release.yml) tags the merge commit, which starts
the Release workflow. When that finishes, the release appears under **Releases** with
`OpenDock-<version>.zip` and `OpenDock-<version>.zip.sha256`. No other pull request releases
anything, and neither does editing notes that are already there.

If GitHub has no free Mac, the Release run is cancelled after about 15 minutes with nothing
published. Re-run it from its page.

A repository admin can also release by pushing the tag by hand:

```sh
git tag v0.1.0
git push origin v0.1.0
```

The tag sets `CFBundleShortVersionString` (`v0.2.0-beta.1` becomes `0.2.0`; the suffix only
appears in the zip name and the release title). `CFBundleVersion` is the commit count, so it
only ever goes up.

Update checks compare `CFBundleVersion`. A release pull request adds a commit, so its build number
is always higher than the last release's. If you tag by hand, don't tag a full release on the same
commit as its beta: people on the beta wouldn't be offered it.

### Release notes

`.github/release-notes/<tag>.md`, such as `v0.1.0-beta.1.md`, says what's in a release.
`scripts/release-notes.sh` adds how to install and verify it. A tag pushed by hand without that
file lists the pull requests merged since the last release.

### Dry runs

To check the pipeline without publishing anything, run **Actions > Release > Run workflow**
on any branch, optionally with a version. Pull requests that touch the workflow or
`scripts/resolve-sparkle-public-key.sh` also run it. The other release scripts run in CI on
every pull request, except notarizing, which needs a manual run or a tag. A dry run does the
same build and uploads the zip and checksum as a workflow artifact instead of creating a
release. It doesn't attest the zip, so only released zips have attestations.

A manual run on `main` uses the release keys.
Runs on other branches, and pull requests, build an ad-hoc signed app without the keys.

## Verifying a download

Every release zip has a [build provenance attestation](https://docs.github.com/en/actions/security-guides/using-artifact-attestations-to-establish-provenance-for-builds):
a Sigstore-signed record that the zip was built by this repository's Release workflow, from
a given tag and commit. While releases aren't notarized, it's the way to check that a zip
really came from this repo's CI before clearing its quarantine flag. With the
[GitHub CLI](https://cli.github.com):

```sh
gh attestation verify OpenDock-*.zip --repo newyorkcompute/opendock
```

It shows the workflow and tag that built the zip (add `--format json` for the full record,
including the commit), and fails if the zip was modified or built anywhere else. The attestations are also listed under the repository's
**Actions > Attestations**.

## Building locally

```sh
make release                 # universal app in build/OpenDock.app (make release-native: this Mac only)
make dist                    # build/dist/OpenDock-<version>.zip + .sha256
```

`scripts/build-app.sh` reads these environment variables (also from a git-ignored
`.env.local` at the repo root; the environment takes precedence):

| Variable | Default | Sets |
| --- | --- | --- |
| `OPENDOCK_VERSION` | `0.1.0` | `CFBundleShortVersionString` |
| `OPENDOCK_BUILD` | commit count | `CFBundleVersion` |
| `OPENDOCK_SIGN_IDENTITY` | `-` (ad hoc) | `codesign` identity (name or SHA-1), e.g. `Developer ID Application: Name (TEAMID)`. Only Developer ID signatures get a secure timestamp; for local self-signed certificates see [CONTRIBUTING.md](CONTRIBUTING.md#installing-your-build-and-keeping-its-permissions) |

To sign and notarize locally, store notary credentials once with
`xcrun notarytool store-credentials opendock`, then:

```sh
export OPENDOCK_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
make release
NOTARY_KEYCHAIN_PROFILE=opendock make notarize
make dist
```

## Signing and notarization

### Where the keys are stored

The signing, notarization, and Sparkle keys are secrets of the `release` environment
(**Settings > Environments > release**). Only `v*` tags and `main` can use it, and runs don't
wait for approval, so merging to `main` is what protects the keys: read changes to workflows and
build scripts with that in mind. Don't save them as repository secrets: any workflow on any
branch can read those.

Only repository admins and one deploy key can create or move `v*` tags. The deploy key's private
half is the secret `RELEASE_TAG_KEY` in the same environment. To replace it, on a Mac signed in
to `gh` as an admin:

```sh
KEYS="$(mktemp -d)"
ssh-keygen -q -t ed25519 -N "" -C "OpenDock release tags" -f "$KEYS/key"
gh repo deploy-key add "$KEYS/key.pub" --allow-write --title "Release tags" --repo newyorkcompute/opendock
gh secret set RELEASE_TAG_KEY --env release --repo newyorkcompute/opendock < "$KEYS/key"
rm -r "$KEYS"
```

Then delete the old key under **Settings > Deploy keys**. The tag rule (**Settings > Rules**) lets
every deploy key with write access through, so don't add others.

### First launch

Until the project has an Apple Developer ID, releases are **not notarized**, so Gatekeeper
blocks them on first launch. Users have to either:

- open it once, dismiss the warning, then click **Open Anyway** in **System Settings >
  Privacy & Security** (macOS 15 removed the older right-click > **Open** shortcut), or
- remove the quarantine flag: `xattr -dr com.apple.quarantine /Applications/OpenDock.app`.

The release notes of unnotarized builds say this automatically. Users can
[verify the zip](#verifying-a-download) first.

### Without a Developer ID

Run this once on a Mac, signed in to `gh` as someone who can administer the repository:

```sh
scripts/make-release-keys.sh --upload
```

It creates a self-signed certificate and the [Sparkle key](#automatic-updates-sparkle), keeps
them in `~/.opendock-release-keys`, and saves them in the `release` environment as the secrets
`SELF_SIGNED_CERT_P12`, `SELF_SIGNED_CERT_PASSWORD`, and `SPARKLE_PRIVATE_KEY`. Back that
folder up somewhere private.

The certificate doesn't help with Gatekeeper. It gives every release the same signature, so
macOS keeps the permissions people granted (Accessibility, Calendar, and so on) when they
update. Releases built without it are ad-hoc signed and lose them each time. Do this before
the first release: a release without the Sparkle key can't update itself.

### With a Developer ID

The workflow signs and notarizes as soon as these secrets exist in the `release` environment
(**Settings > Environments > release**); no workflow changes are needed. Without
them, those steps are skipped.

| Secret | Value |
| --- | --- |
| `DEVELOPER_ID_CERT_P12` | Base64 of a `.p12` export of the **Developer ID Application** certificate and its private key: `base64 -i cert.p12 \| pbcopy` |
| `DEVELOPER_ID_CERT_PASSWORD` | The password chosen when exporting the `.p12` |

Plus one set of notarization credentials:

| Secret | Value |
| --- | --- |
| `APPLE_ID` | Apple ID email of a member of the developer team |
| `APPLE_TEAM_ID` | 10-character team ID ([Membership details](https://developer.apple.com/account)) |
| `APPLE_APP_PASSWORD` | An [app-specific password](https://account.apple.com) for that Apple ID |

or an App Store Connect API key (preferred for CI, since it doesn't depend on a person's
account):

| Secret | Value |
| --- | --- |
| `NOTARY_API_KEY` | Contents of the `AuthKey_<KEYID>.p8` file (team key with Developer access) |
| `NOTARY_API_KEY_ID` | The key ID |
| `NOTARY_API_ISSUER_ID` | The issuer ID shown above the keys list |

A Developer ID certificate is used instead of the self-signed one when both exist. Moving to
it changes the signature, so people allow permissions one more time after that update.

With it the app is signed with the hardened runtime and a secure timestamp.
With notary credentials too, tag builds and manual runs submit it with `xcrun notarytool`,
staple the ticket with `xcrun stapler`, and check it with `spctl` before zipping. PR dry
runs get none of these secrets, so they build an ad-hoc signed app without an appcast.

## Automatic updates (Sparkle)

The app embeds [Sparkle](https://sparkle-project.org) 2, at the version in `Package.swift`.
**Check for Updates…** is in the menu bar menu, and Settings > General has the current version and an automatic-check
toggle (about once a day). The app is menu-bar-only: while Sparkle's update window is on
screen it briefly uses a normal activation policy so that window can appear, then goes back
to having no Dock icon.

`SUFeedURL` is `https://github.com/newyorkcompute/opendock/releases/latest/download/appcast.xml`,
which is the `appcast.xml` asset on the release GitHub marks as the latest. The private EdDSA key is never committed. `SUPublicEDKey` is stamped at build time,
together with `SURequireSignedFeed` and `SUVerifyUpdateBeforeExtraction`: installed copies only
accept an `appcast.xml` signed with the same key, so someone who can change a release's files
can't point them at an older version or other release notes. Don't edit `appcast.xml` by hand;
that breaks its signature.

The app is not sandboxed, so Sparkle's Installer and Downloader XPC services stay off
(`SUEnableInstallerLauncherService` and `SUEnableDownloaderService` are not set). The
framework still ships with `Autoupdate`, `Updater.app`, and those XPC services inside it;
`scripts/build-app.sh` copies and signs them.

### Betas

GitHub never picks a pre-release as the latest release, so the workflow decides by whether
there's a full release (a tag without a suffix) yet:

- **Before the first full release,** a beta is published as the latest release. Everyone on an
  older beta is offered it.
- **After it,** a beta is published as a pre-release. Nobody is offered it, and people who
  download it are offered the next full release, but not another beta.

Don't tick **Set as a pre-release** on a beta from before the first full release: with no other
latest release, installed copies have no feed to read, and **Check for Updates…** shows an error.

### Generate the key pair once

`scripts/make-release-keys.sh` (above) already makes this key. To make it with Sparkle's own
tools instead, on a Mac, use the copy Swift Package Manager downloaded and checked:

```sh
swift package resolve
.build/artifacts/sparkle/Sparkle/bin/generate_keys
```

That stores the private key in your login keychain and prints `SUPublicEDKey`. Export the
private key to a file (one base64 line), then delete the file after copying it:

```sh
.build/artifacts/sparkle/Sparkle/bin/generate_keys -x sparkle-private-key.txt
```

Add the file's contents as the secret `SPARKLE_PRIVATE_KEY` in the `release` environment
(**Settings > Environments > release**). Do not commit the file.
The same tool with `-p` prints the public key again later.

Release builds derive `SUPublicEDKey` from that secret and stamp it into Info.plist, so the
secret alone is enough. To pin the public key instead, set the Actions **variable** (not a
secret) `SPARKLE_PUBLIC_ED_KEY` to the exact string `generate_keys` printed. If both are set
they must match. For a local build, put the same public key in `.env.local`:

```sh
echo 'SPARKLE_PUBLIC_ED_KEY="the string generate_keys printed"' >> .env.local
```

`make xcodeproj` bakes that value into the generated project; rerun it after changing the
key. Until either value exists, builds omit `SUPublicEDKey` and log a warning. Update checks
then cannot verify a feed. That is expected for local development.

### What the release workflow does

After the zip is built, `scripts/generate-appcast.sh` runs Sparkle's `generate_appcast` with
`--ed-key-file` (the key is not passed on the command line). The enclosure URL is the zip on
that git tag, and `appcast.xml` is uploaded as a release asset. Each appcast contains just
that version, which is enough for Sparkle to offer the update. Delta updates are not
produced, because the workflow does not have the previous zip in the same directory.

If `SPARKLE_PRIVATE_KEY` is missing, the step logs a warning and exits successfully. The zip
and checksum still publish; there is no `appcast.xml`, so Sparkle will not offer that build
as an update.

### What notarization adds

Sparkle does not notarize. Notarization is the Developer ID certificate and the notary
credentials in the tables above. When those secrets exist, the same workflow signs with the
hardened runtime, notarizes, and staples **before** the zip that `generate_appcast` records.
That is what makes Gatekeeper accept the app on first launch without a trip to System Settings.

Until then, Sparkle can still install a newer zip and clears the quarantine flag as it does,
but a self-signed or ad-hoc signature is not a Developer ID signature, so
the first launch of a downloaded copy is still blocked the way
[Signing and notarization](#signing-and-notarization) describes. Ship the key pair whenever
you want update checks to verify the appcast; ship the Developer ID and notary secrets
whenever you want Gatekeeper to accept the app those updates install.
