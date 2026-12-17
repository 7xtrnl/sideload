# LocalHub

LocalHub is an iPad / iPhone sideloading hub with its own UI. It signs `.ipa` files with your Apple ID and installs them on the same device. It is built from scratch and uses open-source engine libraries (SideSign and minimuxer).

LocalHub is not made by or connected to SideStore, AltStore, or Apple.

## What you need

- An iPad or iPhone with iOS / iPadOS 16.0 or newer.
- **LocalDevVPN** from the App Store (free). LocalHub uses its local VPN tunnel to talk to the device.
- A **pairing file** for this device. Make one on a computer with iloader, AltServer, or JitterbugPair.
- Your **Apple ID** and internet access (LocalHub talks to Apple servers).
- A way to install the unsigned LocalHub IPA once (for example iloader or the PC sideloader in this project).

A free Apple ID has limits: apps expire after 7 days, 3 apps at a time, and 2 active certificates. LocalHub itself counts as one of the 3 apps.

## Build the IPA with GitHub Actions

The build runs on a GitHub-hosted macOS runner. You do not need a Mac.

1. Create a new GitHub repository.
2. Put the **contents of this `ios/` folder** in the repository root (so `project.yml`, `LocalHub/`, `scripts/`, and `.github/` are at the top level). Do not commit `Dependencies/` or `.reference/`.
3. Push to the `main` branch. The workflow **Build IPA** starts automatically (you can also run it by hand from the Actions tab).
4. Open the finished run, download the artifact **LocalHub-unsigned-ipa**, and unzip it to get `LocalHub.ipa`.
5. Sign and install `LocalHub.ipa` on your device with iloader or your PC sideloader, using your Apple ID.

If the build fails, download the **build-log** artifact from the failed run to see the error.

## First setup in LocalHub

1. Install **LocalDevVPN** from the App Store, open it, and tap **Connect**. Allow the VPN configuration. Only one VPN can be active at a time.
2. Import your pairing file: Home > Setup > **Import**, or Device > **Import pairing file**.
3. Sign in with your Apple ID. If two-factor authentication is on, enter the code in the prompt. Your password is sent to Apple and is not saved.
4. Create a signing certificate: Certificates > **Create new certificate**. LocalHub keeps the certificate and private key in the iOS Keychain.
5. Install an app: Home or Apps > **Install .ipa**, then pick an `.ipa` file from Files. Or add a source in **Sources** (AltStore / SideStore JSON format) and install from there.

## Features

- **Home**: setup checklist, device / Apple ID / certificate / library status, quick actions, activity log.
- **Apps**: installed app list, expiry badges, app details, sign again and install, remove app.
- **Sources**: add AltStore / SideStore JSON sources, browse apps, install and update from a source.
- **Certificates**: create a certificate, load the certificate list from Apple, revoke a certificate (only after you confirm), export a `.p12` for LiveContainer.
- **Device**: connection status, UDID, pairing file import, LocalDevVPN help, tunnel peer IP override.
- **Settings**: account and team, background refresh toggle, theme (system / light / dark), pairing file, clear log, delete all local data, credits.
- **Background refresh**: iOS decides when it runs. LocalDevVPN must be connected. Apps that expire within 2 days are signed again.

## LiveContainer

Certificates > **Export for LiveContainer (.p12)** creates a password-protected `.p12` file in Files under `On My iPad > LocalHub > Exports`. In LiveContainer: Settings > Import Certificate > choose the `.p12` file > enter the same password.

## Limitations

- LocalDevVPN must be connected when you install, refresh, or remove apps.
- LocalHub needs internet access for Apple sign-in, certificates, and profiles.
- Free Apple ID limits stay: 7-day expiry, 3 apps, 2 certificates.
- LocalHub never revokes a certificate on its own. If Apple reports the certificate limit, revoke an old certificate in Certificates first.
- Background refresh is best effort; iOS controls when it runs. Manual **Refresh all** always works.
- Apps must be decrypted / not App Store DRM protected, like with other sideloading tools.

## Security

- Your Apple ID password is not stored.
- The Apple session, anisette state, and signing certificate + private key are stored in the iOS Keychain on this device.
- The pairing file is stored in Application Support with owner-only permissions.
- No secrets are written to logs.

## Project layout

```
project.yml                 XcodeGen spec (target LocalHub, iOS 16.0)
LocalHub/App/               App entry and root navigation
LocalHub/Models/            Data models and source JSON models
LocalHub/Services/          HubModel, DeviceService (minimuxer), AnisetteService, Keychain, background refresh
LocalHub/Views/             SwiftUI screens
LocalHub/Resources/         Asset catalog and app icon
scripts/fetch-deps.sh       Clones SideSign and minimuxer into Dependencies/
.github/workflows/build.yml GitHub Actions macOS build -> LocalHub.ipa artifact
```

## Credits and license

LocalHub is licensed under **AGPL-3.0** (see `LICENSE`). It uses:

- **SideSign** (https://github.com/SideStore/SideSign) — GPL-3.0: app signing, Apple Developer API, anisette.
- **minimuxer** (https://github.com/SideStore/minimuxer) — AGPL-3.0: on-device device connection and app installation.
- **LocalDevVPN** — separate App Store app that provides the local VPN tunnel.

See `NOTICE` for details.
