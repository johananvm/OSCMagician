# OSC Magician

**Build your own OSC control surface on Android.**

Create pages of sliders, buttons, knobs and meters to control OSC-compatible
mixers, DAWs, lighting software and other devices over your network. Arrange
the controls to fit your setup, then use your phone as a custom remote.

[Download for Android](https://github.com/johananvm/OSCMagician/releases/latest)
 · [Website](https://oscmagician.com/)
 · [Help & FAQ](https://oscmagician.com/help.html)

![Example OSC Magician control surface in landscape mode](website/assets/landscape.png)

*An example surface. Your controls and layout are up to you.*

## What you can do

- **Make it yours:** arrange and resize sliders, buttons, knobs, meters, labels
  and shapes on a grid. Set each control's OSC address, range and colors.
- **Stay in sync:** send OSC messages over UDP and receive updates from your
  connected software or hardware. Labels can also display incoming OSC text.
- **Organize your setup:** create multiple portrait or landscape pages and use
  fullscreen play mode when you're ready to perform.
- **Edit from a browser:** use the web editor on another device on your local
  network to configure pages, controls and OSC settings.
- **Take your setup with you:** export and import pages and settings as JSON.

<img src="website/assets/surface-play.png" alt="Example surface in play mode" width="260">
<img src="website/assets/surface-edit.png" alt="Example surface in edit mode with a grid" width="260">

*Play mode and edit mode.*

## Install

1. Open the [latest release](https://github.com/johananvm/OSCMagician/releases/latest)
   and download the **.apk** file to your Android device.
2. Open the downloaded file to install it. Android may ask you to allow
   installs from the app you used to download it.

## Get started

You'll need an OSC-compatible application or device that can communicate over
UDP. Check its documentation for the OSC addresses and values it expects.

1. Open **⋮ → Settings** and enter the target device's IP address and OSC
   receive port. Set the listen port if you want to receive feedback, then
   tap **Apply**.
2. Tap the **pencil** to enter edit mode, then **+** to add a control.
3. Drag the control to move it, drag its bottom-right handle to resize it, and
   tap it to set its OSC address and other options.
4. Tap **play** and try the control. To receive feedback, configure the other
   device to send OSC to the IP address and listen port shown in Settings.

For a guided walkthrough, open **⋮ → Help & tutorial** in the app.

## Edit from a browser

1. Tap **Web editor** in the phone's toolbar.
2. On another device on the same network, open one of the displayed addresses
   and enter the six-digit access code.
3. Edit your project, then choose **Save to phone**. Save before closing the
   dialog: closing it stops the web editor. Phone interaction is blocked while
   the editor is open.

The editor remembers its port when available. If another browser changes the
project, reload before saving; this discards unsaved browser changes.

**Use a trusted network.** OSC messages and the web editor's HTTP connection
are not encrypted; keep the access code private. Exported projects also contain
your settings and connection details.

## Need help?

If a control isn't working, check that both devices can reach each other, OSC
is enabled on the receiving device, and the IP address, port, OSC address and
value range match. A firewall or network isolation can also block traffic.

See the [Help & FAQ](https://oscmagician.com/help.html), email
[info@oscmagician.com](mailto:info@oscmagician.com), or
[open an issue](https://github.com/johananvm/OSCMagician/issues).
Please don't share sensitive network details.

## Building from source

Requires Flutter 3.47 or newer. CI uses Flutter 3.50.1.
The iOS project uses Swift Package Manager for its Flutter plugins.

```sh
flutter pub get
flutter test
flutter run
flutter build apk --release
flutter build appbundle --release
```

Without `android/key.properties`, release builds are signed with the debug key.
The Android release workflow builds a signed APK and app bundle for tagged
releases. Add release notes in `.github/release-notes/vX.Y.Z.md` for a
versioned release.

## License and privacy

OSC Magician is open source under the [MIT License](LICENSE). See the
[privacy policy](https://oscmagician.com/privacy.html) for information on how
the app handles data.
