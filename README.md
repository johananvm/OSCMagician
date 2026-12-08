# OSC Magician

An Android app for building your own OSC (Open Sound Control) control surfaces.
Lay out sliders, buttons, knobs and meters on a grid, then use them to control
mixers, DAWs, lighting software or anything else that speaks OSC over UDP.

## Download

Get the latest APK from the
[Releases page](https://github.com/johananvm/OSCMagician/releases/latest) and
open it on your Android device. You may need to allow installing apps from
unknown sources.

The Android package ID is `com.oscmagician`. Builds using the previous
`com.oscmagician.osc_magician` ID install as a separate app and do not
automatically transfer saved screens; export them first and import them into
the new app.

## Website

The static website is in [website/](website/). Open
[`index.html`](website/index.html) in a browser to preview it. Its example
screenshots show a custom surface rendered by the app.
The [help page](website/help.html) answers common questions, and the
[privacy policy](website/privacy.html) describes how the app handles data.

## Features

- **Controls**: horizontal and vertical sliders, push, hold and toggle buttons,
  and turnable knobs. Each sends its value as a float to its own OSC address,
  scaled to the min/max you choose.
- **Meters**: horizontal and vertical level meters (green to red) that show
  values received on their OSC address.
- **Labels and shapes**: multiline text and bordered boxes to annotate and group
  controls. Shapes have separate border and fill colors and adjustable fill
  opacity; controls remain visible above them. Labels can optionally display
  incoming OSC strings.
- **Two-way sync**: incoming OSC messages on a control's address update that
  control, so the surface follows changes made elsewhere. OSC bundles are
  supported; their messages are processed immediately without scheduling
  bundle timetags.
- **Multiple pages**, each in portrait or landscape. Landscape pages can be
  manually previewed upright in edit mode. Control settings follow the phone's
  orientation, and the surface orientation is restored when they close.
- **Fullscreen play mode** to hide the bars while performing.
- **Import and export** all pages and settings as a JSON file.
- **Web editor** to configure OSC settings, pages and controls from another
  device on the local network.

## Usage

New installations can follow the interactive getting-started guide. Reopen it
at any time via **⋮ → Help & tutorial**; its steps can open settings, add and
edit a control, and switch to play mode.

1. Open **⋮ → Settings** and enter the IP address and port of the device that
   should receive OSC. Set the listen port for incoming messages; the device's
   own IP address is shown there too.
2. Tap the **pencil** to enter edit mode, then **+** to add a control.
3. Drag controls to move them, drag their bottom-right handles to resize them,
   and tap one to change its name, OSC address, value range, color, position
   and size.
   To edit a shape behind another control, long-press the overlap and select
   the shape. Its position and size can also be changed in the editor.
4. Tap **play** to use the surface. Use the bar at the bottom to switch or add
   pages, and **⋮ (page options)** in edit mode to rename or delete a page.
   Use the orientation button beside **+** at the top to switch the current
   page between portrait and landscape.

To update a label remotely, enable **Update text from OSC** in its editor and
set the receive address. The first string argument of a matching message
replaces the label text; newline characters and wrapping create multiple lines.
Increase the label's grid height to give the text more room.

Press Back on the main surface to confirm before exiting the app.

### Web editor

Tap **Web editor** in the surface toolbar on the phone. On a device on the same
network, open one of the displayed HTTP addresses and enter the access code.
The centered dialog blocks phone editing while the web editor is running.
Closing it stops the web editor after confirmation.
Edit OSC settings, pages and controls, then choose **Save to phone**. Position
and size are expressed in grid cells. Drag controls in the layout preview to
move them, drag the bottom-right handle to resize, or click a control to edit
its settings. Use **Add control** to choose a control type. If controls
overlap, use **Overlapping controls** to choose one and bring it to the front.
You can also import or export a project in the browser. Imported projects are
not applied until saved.

The port is chosen automatically and reused when available; the access code
changes each time the editor is started. The landscape preview follows the
phone's canvas proportions. Keep the app open and stop the editor when
finished. HTTP and the access code are not encrypted: use only a trusted
network, and do not share the code. A firewall or Wi-Fi client isolation may prevent connections.
If another browser changes the project while you are editing,
reload before saving; unsaved browser changes will be discarded. OSC value
updates are retained while saving.

The proposed Google Play listing and keyword research are in
[play-store-optimization.md](play-store-optimization.md).

## Building from source

Requires Flutter 3.47 or newer. CI uses Flutter 3.50.1.

```sh
flutter pub get
flutter test
flutter run            # on a connected device or emulator
flutter build apk --release
flutter build appbundle --release
```

Without `android/key.properties`, release builds are signed with the debug key.
The Android release workflow builds both an APK for direct installation and a
signed app bundle (`.aab`) for Google Play, and attaches both to tagged releases.
For a versioned release, add notes in `.github/release-notes/vX.Y.Z.md`;
the release workflow includes them alongside the generated GitHub notes.

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.
