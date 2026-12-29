---
aliases: [Auto updates, Updates, Releasing]
tags: [feature, updates, releases]
---

# Auto updates

Clawd updates itself from its [GitHub releases](https://github.com/Rodrien/clawd-touchbar/releases) using [Sparkle](https://sparkle-project.org). Versions up to 0.3.0 don't have this, so moving off them takes one last manual download.

## What you see

Once a day Clawd looks for a newer release. When there is one, an **↑** appears next to the menu bar icon and the menu gets **Update to Clawd x.y.z…**. Click it to read the release notes and choose **Install Update**, **Remind Me Later** or **Skip This Version**. Installing downloads it, swaps the app and reopens it.

The window opens by itself in two cases: right after Clawd launches or when the Mac has been idle, and when the menu bar icon is hidden, since the update would have nowhere to wait.

## Settings

In **Settings › General › Updates**:

| Control | What it does |
|---|---|
| **Check for updates every day** | On by default. Uncheck it to turn automatic updates off: Clawd then makes no update requests on its own. |
| **Install updates automatically** | Off by default. Clawd downloads updates without asking and restarts into them once no session is live and none of its windows is in use. Quitting Clawd installs a downloaded update too. This way you don't see the release notes first; they're on the releases page. |
| **Check Now** | Looks right away. Works with automatic updates off. |

Checking downloads one small file from GitHub. Nothing about you or your sessions is sent.

A build from source (`make`) has no update feed, so a release never replaces it.

## How it works

1. Each release carries `appcast.xml`, a feed describing that release: build number, release notes, download address and signature. The app reads it from `releases/latest/download/appcast.xml` (`SUFeedURL` in `Info.plist`). GitHub's "latest" skips pre-releases, so betas are never offered.
2. Sparkle compares the feed's build number (`CFBundleVersion`, the CI run number) with its own.
3. It downloads `Clawd.zip` and checks its EdDSA signature against the public key inside the running app (`SUPublicEDKey`) before unpacking. A changed or unsigned download is refused.
4. It replaces the app and reopens it.

Clawd is ad-hoc signed, so macOS treats every version as a new app for privacy permissions. After an update it may ask again whether Clawd may control Terminal or iTerm2 (see [Tap to jump](tap-to-jump.md)). A Developer ID certificate would fix that.

## Release notes

The update window shows the titles of the pull requests merged since the last full release, leaving out `docs`, `ci`, `chore`, `test`, `build` and `refactor` ones. To write them yourself, add `release-notes/<version>.md` (say, `release-notes/0.4.0.md`) before you push the tag. The same text heads the GitHub release. Someone who skipped a few versions sees only the newest one's notes.

## The signing key

Releases are signed with a private key that only the maintainer has. Set it up once, before the first release with updates:

```bash
swift package resolve
bin=.build/artifacts/sparkle/Sparkle/bin
$bin/generate_keys --account clawd-touchbar        # keeps the private key in your Keychain, prints the public one
```

Put the public key in `SUPublicEDKey` in `Info.plist` and commit it. Then give CI the private key:

```bash
$bin/generate_keys --account clawd-touchbar -x /tmp/clawd-key
gh secret set SPARKLE_PRIVATE_KEY --repo Rodrien/clawd-touchbar < /tmp/clawd-key
rm /tmp/clawd-key
```

**Keep a backup of the private key**, in a password manager for example. Installed Clawds only accept updates signed with it, so if it's lost, everyone has to download the next version by hand. Never commit it.

Without the key, or with one that doesn't match `Info.plist`, the release job stops before publishing.

## When it doesn't work

- **"Clawd can't be updated" from a disk image or Downloads:** move Clawd to Applications and open it from there.
- **The update controls are greyed out:** this is a build from source.
- **Is the feed there?** `curl -sL https://github.com/Rodrien/clawd-touchbar/releases/latest/download/appcast.xml`
- **What did it do?** Run `/Applications/Clawd.app/Contents/MacOS/Clawd` from a terminal and look for `update:` lines.
