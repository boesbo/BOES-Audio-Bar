# BOES Audio Bar

<p>
  <img src="Artwork/Previews/AppIcon-Light.png" width="112" height="112" alt="BOES Audio Bar Dock icon in light appearance">
  <img src="Artwork/Previews/AppIcon-Dark.png" width="112" height="112" alt="BOES Audio Bar Dock icon in dark appearance">
</p>

I built BOES Audio Bar for my **14-inch MacBook Pro with M1 Pro** and **LG UltraWide 34WP75CP-B**. After switching between Bluetooth headphones and the monitor a few times, the LG audio would sometimes stutter or cut out. I wanted to keep using the Mac’s volume keys for the monitor and choose my speakers and microphone from the menu bar.

## Using the app

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Artwork/Previews/MenuMark-on-dark.png">
  <img src="Resources/MenuMark.png" width="28" height="20" alt="BOES Audio Bar menu bar icon">
</picture>
Click **!B** in the menu bar. Choose your speakers or headphones under **Uscita** (output) and your microphone under **Ingresso** (input). The sliders adjust output volume and microphone gain on devices that support them.

- **Volume keys.** With the LG selected, volume up, volume down and mute control its built-in speakers. The on-screen bar has 20 segments, one for each 5% volume step. Muting empties the bar and crosses out the speaker. Press mute again to restore the previous volume. When macOS switches to Bluetooth headphones, the keys follow the active output.
- **Remembered volume.** The app reads the LG’s volume when the connection supports it. My Revodok passes volume commands to the monitor. When a read returns an empty reply, as it does on that dock, the app uses the last saved level, or 30% on first use. It sends a new level when you press a volume key, click mute or move the slider.
- **Permissions.** Open **Permessi** to check Accessibility access for the volume keys and open the relevant macOS settings. After an ad hoc update, System Settings may still show the previous build as authorized. If the keys stop working and the app shows **Da autorizzare**, remove BOES Audio Bar from the Accessibility list, add the installed copy again and enable it.
- **Login and Dock.** Enable **Avvia al login** to start the app when you sign in. To keep it in the menu bar only, right-click the Dock icon and choose **Nascondi dal Dock**. Use **Mostra nel Dock** to bring it back, or **Esci** to quit.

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
