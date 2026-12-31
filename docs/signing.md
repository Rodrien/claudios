---
aliases: [Signing, Notarization, Developer ID]
tags: [releases]
---

# Signing and notarization

Release builds are signed with the maintainer's Apple Developer ID and notarized by Apple, so they open without the "Apple could not verify" block. macOS also recognizes each update as the same app, so it doesn't ask again whether Claudios may control Terminal or iTerm2.

This is separate from the [update signing key](auto-updates.md#the-signing-key): that one lets installed copies trust an update, this one lets macOS trust the app. A release needs both.

| Build | Signature |
|---|---|
| `make` | Ad-hoc. Needs no Apple account. |
| Pushes and pull requests in CI | Ad-hoc |
| Version tags, and **Run workflow** on the Build & Release workflow | Developer ID, notarized |

## Set it up once

You need a paid [Apple Developer Program](https://developer.apple.com/programs/) membership.

1. **Create the certificate.** In Xcode, open **Settings › Apple Accounts**, select your team, then **Manage Certificates… › + › Developer ID Application**. Only the team's Account Holder can. An *Apple Development* certificate won't do: Apple only notarizes Developer ID signatures.
2. **Check it's there**, and note the team ID in parentheses:
   ```bash
   security find-identity -v -p codesigning | grep "Developer ID Application"
   ```
3. **Create an app-specific password** at [account.apple.com](https://account.apple.com), under **Sign-In and Security › App-Specific Passwords**. Notarization uses it instead of your real password.
4. **Export the certificate.** In Keychain Access, under **My Certificates**, right-click *Developer ID Application* and export it as a `.p12` with a password. Back it up in a password manager.
5. **Add the secrets for CI.** Each command without a file prompts for the value:
   ```bash
   repo=Rodrien/claudios
   base64 -i ~/Desktop/claudios.p12 | gh secret set DEVELOPER_ID_P12 --repo $repo
   gh secret set DEVELOPER_ID_P12_PASSWORD --repo $repo   # the .p12's password
   gh secret set APPLE_ID --repo $repo                    # your Apple Account email
   gh secret set APPLE_APP_PASSWORD --repo $repo          # from step 3
   gh secret set APPLE_TEAM_ID --repo $repo               # from step 2
   rm ~/Desktop/claudios.p12
   ```

To try it without releasing anything, run the workflow by hand and download its artifact: `gh workflow run release.yml --ref <branch>`. A tag without these secrets fails before anything is published.

## Sign on your own Mac

Save the notarization login in your Keychain once; it prompts for the app-specific password:

```bash
xcrun notarytool store-credentials claudios --apple-id <email> --team-id <team ID>
```

Then build signed and notarized installers in `dist/`:

```bash
make dist VERSION=0.4.0 ARCHS="arm64 x86_64" \
  SIGN_ID="Developer ID Application" NOTARY_ARGS="--keychain-profile claudios"
```

For a signed build just for this Mac, `make SIGN_ID="Apple Development"` is enough.

## When it doesn't work

- **`no identity found`:** the certificate or its private key isn't in this Mac's Keychain. The key only exists on the Mac that created it, so import the `.p12`.
- **`ambiguous`:** you have several matching certificates. Pass the full name or the hash from `security find-identity` as `SIGN_ID`.
- **Notarization says `Invalid`**, and stapling then fails: `xcrun notarytool log <submission id> --keychain-profile claudios` lists what Apple rejected.
- **Check a finished app:** `spctl --assess --type execute --verbose=2 Claudios.app` should say `source=Notarized Developer ID`.

`Claudios.entitlements` holds the one permission the hardened runtime would otherwise block: controlling Terminal and iTerm2 for [Tap to jump](tap-to-jump.md).
