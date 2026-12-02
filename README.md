# BOES Audio Bar

<p>
  <img src="Artwork/Previews/AppIcon-Light.png" width="112" height="112" alt="BOES Audio Bar Dock icon in light appearance">
  <img src="Artwork/Previews/AppIcon-Dark.png" width="112" height="112" alt="BOES Audio Bar Dock icon in dark appearance">
</p>

I built BOES Audio Bar for my **14-inch MacBook Pro with M1 Pro** and **LG UltraWide 34WP75CP-B**. After switching between Bluetooth headphones and the monitor a few times, the LG audio would sometimes stutter or cut out. I wanted to keep using the Mac’s volume keys for the monitor and choose my speakers and microphone from the menu bar.

## Install

Download the Apple silicon ZIP, unzip it and move **BOES Audio Bar.app** to Applications. The builds run on macOS 13 or later and use an ad hoc signature. Gatekeeper may block the downloaded app. You can also build a local copy using the instructions below. [Latest release](https://github.com/boesbo/BOES-Audio-Bar/releases/latest)

## Using the app

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Artwork/Previews/MenuMark-on-dark.png">
  <img src="Resources/MenuMark.png" width="28" height="20" alt="BOES Audio Bar menu bar icon">
</picture>
Click **!B** in the menu bar. Choose your speakers or headphones under **Output** and your microphone under **Input**. The sliders adjust output volume and microphone gain on devices that support them.

The gear button opens **Settings** inside the same macOS menu. You can also press **⌘,** while the app is active. The back arrow returns to the audio controls.

- **Language.** In **Settings**, choose **English**, **Español** or **Italiano**. The interface updates immediately and remembers your choice. On first launch the app uses the first supported language in your macOS language list, with English as the fallback.
- **Volume keys.** With the LG selected, volume up, volume down and mute control its built-in speakers. The on-screen bar has 20 segments, one for each 5% volume step. Muting empties the bar and crosses out the speaker. Press mute again to restore the previous volume. When macOS switches to Bluetooth headphones, the keys follow the active output.
- **Remembered volume.** The app reads the LG’s volume when the connection supports it. My Revodok passes volume commands to the monitor. When a read returns an empty reply, as it does on that dock, the app reapplies the last saved level when the LG becomes the active output. On first use it starts at 30% until you adjust it. A nonzero volume command also releases the LG’s separate hardware mute. Saved mute is restored as silence. Press a volume key or move the slider to reapply a level even when the displayed value is already at its limit.
- **Permissions.** In **Settings → Permissions**, check Accessibility access for the volume keys. Click **Open** to reach the corresponding macOS settings. After an ad hoc update, System Settings may still show the previous build as authorized. If the keys stop working and the app shows **Permission required**, remove BOES Audio Bar from the Accessibility list, add the installed copy again and enable it.
- **Login and Dock.** In **Settings**, enable **Open at Login** to start the app when you sign in. The **Show in Dock** checkbox controls whether the app also appears in the Dock. Choose **Quit** in the audio menu to exit.

Click the info button (ⓘ) next to the gear, then choose **View on GitHub** to open this repository.

## Tested setup

| Component | Tested with |
| --- | --- |
| Mac | 14-inch MacBook Pro with Apple M1 Pro |
| Monitor | LG UltraWide 34WP75CP-B |
| Connection | HDMI through a UGREEN Revodok Pro 2102 |

On this setup I verified the volume keys against the monitor’s own volume display. A local video kept playing through three round trips between the Mac speakers and the LG. I also tested microphone selection and launch at login.

The app uses Swift, AppKit and Core Audio. macOS routes audio directly to the selected device and manages automatic Bluetooth switching. For the LG speakers, the app sends DDC/CI volume commands through private IOKit functions on Apple silicon.

## Build and test

Building requires macOS 13 or later and Swift 6.1 or later. Run these commands from the repository root.

```sh
./Scripts/build-app.sh
swift test --disable-xctest
```

Copy `BOES Audio Bar.app` from the path printed by the build script into Applications. The bundle normally lives in `.build`. For a checkout on iCloud Drive, the script stores the signed bundle in a local cache and puts a link to it in `.build`.

The tests cover rapid volume-key presses, switching back from headphones while an LG command is still in flight, mute restoration and recovery from a failed volume command.

The build script uses ad hoc signing by default. To reuse a signing identity from your Keychain across builds, set `BOES_CODE_SIGN_IDENTITY` to the certificate name.

Xcode 26 or later builds the native Liquid Glass icon from `Artwork/AppIcon.icon`. Use `BOES_REQUIRE_GLASS_ICON=1 ./Scripts/build-app.sh` to require that icon. With only the Command Line Tools installed, the script uses the included light and dark raster artwork. [Apple Icon Composer documentation](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer)

## Acknowledgments

The Apple silicon DDC transport is adapted from m1ddc and retains its MIT license. [m1ddc](https://github.com/waydabber/m1ddc) · [License notice](Sources/LGDDC/LICENSE)
