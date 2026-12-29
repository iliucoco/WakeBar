<p align="center">
  <img src=".github/assets/wakebar.png" width="108" height="108" alt="WakeBar">
</p>
<h1 align="center">WakeBar</h1>
<p align="center">Manage display sleep, idle sleep and the screen saver for battery and power adapter from the macOS menu bar.</p>
<p align="center">
  <a href="README.md">简体中文</a> · <strong>English</strong> · <a href="README.ja.md">日本語</a>
</p>
<p align="center">
  <a href="https://github.com/iliucoco/WakeBar/releases/latest"><strong>Download</strong></a> ·
  <a href="https://github.com/iliucoco/WakeBar/releases">Release notes</a> ·
  <a href="https://github.com/iliucoco/WakeBar/issues">Report an issue</a>
</p>
<p align="center">
  <a href="https://github.com/iliucoco/WakeBar/actions/workflows/build.yml"><img src="https://github.com/iliucoco/WakeBar/actions/workflows/build.yml/badge.svg?branch=main" alt="Build WakeBar"></a>
</p>

## Get started

> [!IMPORTANT]
> **System power settings are read-only in the 0.2.0 GitHub Actions build.** Agent screen lock, Keep awake, screen saver settings and status views remain available. This build cannot change display sleep, idle sleep or system sleep, or restore disabled sleep automatically. Upgrading preserves your settings. If needed, turn off Disable system sleep before replacing the previous version.

1. Download `WakeBar-*-macOS-universal.zip` from [Releases](https://github.com/iliucoco/WakeBar/releases/latest). WakeBar runs on Apple Silicon and Intel Macs with macOS 14 or later.
2. Verify the checksum as described in the release notes, unzip the file and move `WakeBar.app` to Applications. Version 0.2.0 uses an ad hoc signature without a personal Apple developer certificate. It has not been notarized by Apple. See the release notes if macOS blocks the first launch.
3. Open WakeBar and click the sun in the menu bar. A green dot marks the active power source. Click outside the panel to dismiss it.

## Common tasks

| Goal | How |
| --- | --- |
| Stay awake when plugged in and save battery on the go | Choose `Stay awake on power, save battery` from Presets. On battery, the display turns off after 5 minutes of inactivity and the Mac sleeps after 15. |
| Keep the display on for a presentation | Choose a duration under `Keep awake`. The session ends when the timer expires or you quit WakeBar. Your settings stay intact. |
| Use different screen saver delays | Set a delay or choose Off for each power source. Leave WakeBar running to switch automatically when you connect or disconnect power. |
| Find out why your Mac stays awake | Open `Processes blocking sleep` to see requests grouped by process and PID. Each request shows its type, reason, start time, elapsed time and timeout when available. Hover over a reason to see the original text. |
| Update WakeBar | Choose `Check for updates` to see the latest stable release and its notes. Choose `Later` or `Download update`. After SHA-256 verification, Finder shows the ZIP. Quit WakeBar, unzip it and replace the app in Applications. |

The panel updates when the power source, battery level, preferences or sleep requests change. Click the refresh button in the upper right to check manually. Use the globe to choose English, Simplified Chinese or Japanese. The interface follows the system language by default. The app name stays `WakeBar` in every language.

Automatic recovery requires a build with an Apple Team ID and an approved power service. It starts when you turn on `Disable system sleep` in WakeBar or launch WakeBar with it already on. If another app turns the setting off, WakeBar tries to turn it back on, even with the panel closed. A second conflict within 30 seconds stops recovery and shows a warning. To stop recovery, turn the setting off in WakeBar or quit the app. Quitting leaves the system setting in place.

> [!WARNING]
> With system sleep disabled, your Mac may stay awake, heat up and drain its battery with the lid closed. Turn the setting off in WakeBar and make sure the Mac is asleep or shut down before putting it in a bag.

## Agent screen lock

Choose `Agent screen lock` in the menu bar panel. If `Input permissions` appears, click `Open Settings`. If WakeBar is missing, click `+` and add WakeBar.app from Applications.

On macOS 27.3, the pane is called `System & App Protection Override`. Filtering input across apps requires `Control Your Entire Mac and All Apps`. This is broad access, so only enable it if you trust WakeBar. On earlier versions, follow the switch instructions in the panel. Reopen the panel or click Refresh to check access, then choose a mode.

| Mode | When to use it |
| --- | --- |
| Show lock screen | For tools such as Codex that target individual windows. A WakeBar clock covers each display without taking keyboard focus. Full-screen captures include the clock. |
| Black out displays | For tools such as Skydive that capture the whole screen. WakeBar temporarily sets RGB output to black while the desktop remains available to capture. Mirrored displays and displays without gamma control are unsupported. Check every display before stepping away. |

Click or press a key locally to bring up the cover and macOS authentication. Use Touch ID or your Mac password to return. Cancel to resume the cover. WakeBar tries to switch to the clock if the display configuration changes or blackout fails. The session keeps the Mac awake independently of Keep awake and leaves screen saver, lid and system lock settings unchanged. An actual system lock may pause GUI automation.

> [!WARNING]
> The Mac stays unlocked. This feature discourages casual viewing and accidental input. WakeBar filters common local keyboard and mouse events by source. Software input still works. System shortcuts, gestures, virtual devices and secure input may bypass filtering. Quitting or force quitting WakeBar removes the cover. Use the macOS lock screen (`Control + Command + Q`) for access protection.

## Update sources

Each check requests the latest release from GitHub. The default preference is [jsDelivr CDN](https://cdn.jsdelivr.net) if the system region is mainland China. You can switch sources in the update panel. If GitHub times out or is unreachable, WakeBar verifies the publisher's signature over the versioned filename and SHA-256 checksum in the CDN manifest and warns that cached information may be out of date. Missing or invalid signatures block the update. WakeBar tries the other source if a download or checksum fails. Cancelling stops retries. Installation is manual.

## Login items and permissions

The ad hoc build from the current source works without re-signing. macOS requests administrator approval when you manually change display sleep, idle sleep or system sleep. A preset groups its power changes into a single request. WakeBar never receives or stores the password. Automatic sleep recovery is off in this build.

The following power service steps apply only to builds with an Apple Team ID. Login Items permission cannot enable editing in the public 0.2.0 build. Follow the Agent screen lock guide above for input permissions.

1. To edit display sleep, idle sleep or system sleep, click **Open Login Items** at the bottom of the panel.
2. Scroll to **App Background Activity** and turn on the switch next to **WakeBar.app**. Older versions of macOS call this section **Allow in the Background**. Initial approval may require an administrator.
3. Reopen the menu bar panel. Once approved, the prompt disappears and you can edit power settings.

**Launch at login** is optional. It only starts the app when you sign in. Without background access, you can still view status, set screen saver delays and use Keep awake.

## Build from source

With Xcode and Swift 6 installed, run the following commands in the project directory to build a preview.

```sh
swift test
CODE_SIGN_IDENTITY=- ./build.zsh
```

With an Apple Development certificate installed, run `./build.zsh` for a signed preview. Both commands produce `WakeBar-<version>-macOS-universal-preview.zip` and its `.zip.sha256` checksum file in `dist/`. Unzip the package to use the app.

Preview and release builds assemble `WakeBar.app` in a temporary directory and remove that directory after successful packaging. Set `DIST_DIR` to choose another output directory.

Release maintainers can run `./build.zsh --release` on the Mac holding the update signing key, then upload the ZIP, `SHA256SUMS` and `SHA256SUMS.sig` to the same GitHub release. Keep a secure backup of the `local.coco.WakeBar.UpdateSigning` Keychain item. Plan a public key transition for installed clients before rotating the key.

[MIT License](LICENSE) · Copyright (c) 2026 iliucoco
