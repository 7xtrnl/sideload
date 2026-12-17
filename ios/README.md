# LocalHub

LocalHub is an iPad / iPhone sideloading hub with its own UI. It signs `.ipa` files with your Apple ID and installs them on the same device. It is built from scratch and uses open-source engine libraries (SideSign and minimuxer).

LocalHub is not made by or connected to SideStore, AltStore, or Apple.

## What you need

- An iPad or iPhone with iOS / iPadOS 16.0 or newer.
- A **loopback VPN**. LocalDevVPN was removed from the App Store on 10 December 2026. It still works if it is already installed. Otherwise use **WireGuard** (free on the App Store) with the SideStore config. LocalHub has SideStore's WireGuard loopback server (EMProxy, from minimuxer) built in.
- A **pairing file** for this device. Make one with the **Local Sideloader** on your PC (Step 1 > **Create pairing file**).
- Your **Apple ID** and internet access (LocalHub talks to Apple servers).
- A way to install the unsigned LocalHub IPA once: the **Local Sideloader** on your PC (in the parent project folder). You do not need iloader.

A free Apple ID has limits: apps expire after 7 days, 3 apps at a time, and 2 active certificates. LocalHub itself counts as one of the 3 apps.

## Build the IPA with GitHub Actions

The build runs on a GitHub-hosted macOS runner. You do not need a Mac.

This repository keeps the app in the `ios/` folder. The workflow file must be at the repository root: `.github/workflows/build.yml`. It finds `ios/project.yml` automatically.

1. On GitHub, open your repository (`7xtrnl/sideload`).
2. Select **Add file** > **Create new file**.
3. In the file name box, type `.github/workflows/build.yml`.
4. Paste the content of `.github/workflows/build.yml` from this project folder and select **Commit changes**.
5. Open the **Actions** tab. The workflow **Build IPA** starts automatically (you can also select **Run workflow**).
6. Open the finished run, download the artifact **LocalHub-unsigned-ipa**, and unzip it to get `LocalHub.ipa`.

If the build fails, download the **build-log** artifact from the failed run to see the error.

## Install LocalHub and make the pairing file (no iloader)

Use the **Local Sideloader** on your PC (the web app in the parent project folder, `http://127.0.0.1:8765`).

1. Connect the iPad by USB, unlock it, and tap **Trust This Computer**.
2. In the Local Sideloader, open Step 1 and select the iPad.
3. Select **Create pairing file**. The file `LocalHub-Pairing.plist` is saved to your Downloads folder. Send it to the iPad (AirDrop, iCloud Drive, or Files).
4. Sign in with your Apple ID and install `LocalHub.ipa` from the Local Sideloader. It signs the app with your certificate and installs it on the iPad.
5. Open LocalHub on the iPad and import the pairing file: Home > Setup > **Import**, or Device > **Import pairing file**.

### Certificates on a free Apple ID

A free Apple ID has 2 active certificate slots.

- The Local Sideloader uses one slot for its own certificate. It signs LocalHub with this certificate.
- LocalHub creates its own certificate in the other slot when you sign in (Certificates > **Create new certificate**).
- Old certificates from other tools (for example AltStore or iloader) use the same slots. If Apple says the certificate limit is reached, revoke an old certificate in the Local Sideloader sidebar (**Signing certificates**) or in LocalHub (Certificates). Both apps ask you to confirm first. **Do not revoke the certificate that signs LocalHub**, or LocalHub stops opening.
- LocalHub cannot refresh itself. Refresh LocalHub from the Local Sideloader **Library** tab before its 7-day profile expires.

## Loopback VPN: LocalDevVPN or WireGuard

LocalHub needs a loopback VPN tunnel to reach the device's own services. LocalDevVPN is no longer in the App Store, so new users use **WireGuard** (free, available in Germany and other countries).

1. Install **WireGuard** from the App Store.
2. In LocalHub, tap **Save WireGuard config** (Home, Device or Setup guide). LocalHub saves `SideStore.conf` to Files under **On My iPad > LocalHub**. The file is already there after the first launch.
3. Open WireGuard, tap **+**, select **Create from file or archive**, and pick `SideStore.conf`.
4. Allow the VPN configuration when iOS asks, then turn the tunnel on.
5. Return to LocalHub and tap **Check connection**.

LocalHub starts SideStore's WireGuard loopback server (EMProxy) itself when it connects. Keep LocalHub open while it installs or refreshes apps with WireGuard. WireGuard stops in Airplane Mode, so use Wi-Fi. If you still have LocalDevVPN installed, you can use it instead; it keeps working in the background.

On iPadOS 26.4 or newer, the pairing file must be a **Remote Pairing** file. The Local Sideloader creates one automatically when the iPad supports Remote Pairing (iPadOS 17.4 and newer). A Lockdown pairing file cannot connect through WireGuard on iPadOS 26.4 or newer.

## First setup in LocalHub

1. Turn on the loopback VPN: connect **LocalDevVPN** if you still have it, or turn on the **WireGuard** tunnel (see the section above). Allow the VPN configuration. Only one VPN can be active at a time.
2. Import your pairing file: Home > Setup > **Import**, or Device > **Import pairing file**.
3. Sign in with your Apple ID. If two-factor authentication is on, enter the code in the prompt. Your password is sent to Apple and is not saved.
4. Create a signing certificate: Certificates > **Create new certificate**. LocalHub keeps the certificate and private key in the iOS Keychain.
5. Install an app: Home or Apps > **Install .ipa**, then pick an `.ipa` file from Files. Or add a source in **Sources** (AltStore / SideStore JSON format) and install from there.

## Features

- **Home**: setup checklist, device / Apple ID / certificate / library status, quick actions, activity log.
- **Apps**: installed app list, expiry badges, app details, sign again and install, remove app.
- **Sources**: add AltStore / SideStore JSON sources, browse apps, install and update from a source.
- **Certificates**: create a certificate, load the certificate list from Apple, revoke a certificate (only after you confirm), export a `.p12` for LiveContainer.
- **Device**: connection status, UDID, pairing file import, loopback VPN help (LocalDevVPN or WireGuard), **Save WireGuard config**, tunnel peer IP override.
- **Settings**: account and team, background refresh toggle, theme (system / light / dark), pairing file, clear log, delete all local data, credits.
- **Background refresh**: iOS decides when it runs. LocalDevVPN must be connected. Apps that expire within 2 days are signed again. WireGuard cannot be used for background refresh because LocalHub must be open for its loopback server.

## LiveContainer

Certificates > **Export for LiveContainer (.p12)** creates a password-protected `.p12` file in Files under `On My iPad > LocalHub > Exports`. In LiveContainer: Settings > Import Certificate > choose the `.p12` file > enter the same password.

## Troubleshooting

- **Sign-in fails with "Could not get Apple sign-in data" or an HTTP 401 / 503 error from Apple.** Apple changed its sign-in checks in November 2026. The old on-device anisette method gets HTTP 401 from Apple's PTM/TK step, and an old Mac identity gets HTTP 503 or error -22410. LocalHub 0.2.1 and newer use Mac-based anisette servers (the same ones as the PC Local Sideloader) and a current Mac identity to get around these changes. Check your internet connection, wait a minute, and try again. The public anisette servers can be busy.

## Limitations

- A VPN tunnel must be connected when you install, refresh, or remove apps. With WireGuard, keep LocalHub open while it works; WireGuard also stops in Airplane Mode.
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
LocalHub/Services/          HubModel, DeviceService (minimuxer), WireGuardConfig, AnisetteService, Keychain, background refresh
LocalHub/Views/             SwiftUI screens
LocalHub/Resources/         Asset catalog and app icon
scripts/fetch-deps.sh       Clones SideSign and minimuxer into Dependencies/
```

The GitHub Actions workflow is at the project root: `.github/workflows/build.yml`. Copy it to the repository root on GitHub.

## Credits and license

LocalHub is licensed under **AGPL-3.0** (see `LICENSE`). It uses:

- **SideSign** (https://github.com/SideStore/SideSign) — GPL-3.0: app signing, Apple Developer API, anisette.
- **minimuxer** (https://github.com/SideStore/minimuxer) — AGPL-3.0: on-device device connection and app installation.
- **WireGuard** — separate App Store app that carries the loopback tunnel. LocalHub uses SideStore's config and loopback server (EMProxy, inside minimuxer) with it. LocalDevVPN (removed from the App Store) also still works.

See `NOTICE` for details.
