<div align="center">
<img src="docs/icon.png" width="112" alt="">

# Mac Volume Mixer

**A volume slider for every app, in your Mac's menu bar.**

Turn the browser down without touching your music. No audio driver, no account, no network.

<a href="https://github.com/kuranio/mac-volume-mixer/releases/latest/download/Mac-Volume-Mixer.dmg"><img src="docs/download-button-en.svg" width="233" alt="Download for Mac"></a>

[Install](#install) · [How it works](#how-it-works) · [License](#license) · [Español](README.es.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/panel-en-dark.png">
  <img src="docs/panel-en-light.png" width="330" alt="Mac Volume Mixer's panel: main volume, output devices and one volume slider per app">
</picture>
</div>

macOS has one volume for everything. Mac Volume Mixer gives each app its own, and adds the main volume and the output picker, so it can take the place of the system's Sound menu.

## Features

- **Volume per app**, from 0 to 100%, plus a mute button. Double-click a slider to go back to 100%.
- **Main volume and output device** in the same panel.
- **Remembers** each app's volume.
- **Groups helper processes:** a browser shows up once, not as five helpers.
- **A familiar icon:** headphones when you wear them, a speaker with more or fewer waves when you don't.
- **Light and dark**, keyboard and VoiceOver support, in English and Spanish.

## Install

You need macOS 15 or later, on Apple silicon or Intel.

1. **[Download Mac Volume Mixer](https://github.com/kuranio/mac-volume-mixer/releases/latest/download/Mac-Volume-Mixer.dmg)** and open the file.
2. Drag the app to **Applications**.
3. Open it. macOS will block it the first time, because the app is not notarized by Apple (that needs a paid developer account). Go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**. You only do this once.
4. Click its menu bar icon and choose **Allow**, so it can use system audio.

### Build it yourself

If you would rather not run a download macOS can't verify, build it from source. You need Xcode 16 or later:

```bash
git clone https://github.com/kuranio/mac-volume-mixer.git
cd mac-volume-mixer
./build.sh install
```

### Replace the system's Sound icon

1. In System Settings, open the menu bar and Control Center section and stop showing **Sound** in the menu bar.
2. Hold <kbd>⌘</kbd> and drag Mac Volume Mixer's icon to where you want it.
3. Turn on **Open at login** in Mac Volume Mixer's panel.

### Uninstall

Turn off **Open at login**, quit Mac Volume Mixer and move it to the Trash. It leaves no driver behind.

## How it works

At 100%, an app plays straight to your speakers and Mac Volume Mixer stays out of the way. Below that, Mac Volume Mixer uses a Core Audio [process tap](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps) to mute the app's direct output and play it back at the volume you chose, on the same device. It only does this while the app is making sound. If Mac Volume Mixer quits, every app goes back to its normal volume.

| File | What it does |
|---|---|
| `AppTap.swift` | Mutes one app and plays it back at another volume |
| `MixerEngine.swift` | Follows apps and devices, and decides which taps are needed |
| `AudioAppScanner.swift` | Works out which app each audio process belongs to |
| `MixerView.swift`, `Fader.swift` | The panel |

## Privacy

Mac Volume Mixer has no network code, no analytics and no dependencies. Audio goes through memory and is never saved. The only permission it asks for is **System Audio Recording Only**, which macOS requires for any app that touches another app's sound.

## Good to know

- AirPlay speakers appear in the list only once they are connected. Connect them from Control Center or **Sound Settings…**
- Volume goes up to 100%; there is no boost.
- It has been tested on an Apple silicon Mac with macOS 26, not yet on Intel. If something fails on yours, [open an issue](https://github.com/kuranio/mac-volume-mixer/issues) with your Mac, macOS version and output device.
- It checks the audio permission through a private macOS function, so it could not go on the App Store as it is.

## Development

`tools/package.sh` builds the `.dmg` that goes in Releases. `./build.sh` builds the app for your own Mac.

Check that the volume really changes, using a barely audible tone:

```bash
open -n "/Applications/Mac Volume Mixer.app" --args --self-test /tmp/report.txt
```

Interface text lives in `Resources/*.lproj`. To add a language, copy `en.lproj`, translate it, and add the folder to `build.sh`.

## License

[PolyForm Noncommercial 1.0.0](LICENSE.md). You can use, change and share Mac Volume Mixer for free for any noncommercial purpose. **You can't sell it or use it commercially.** Keep the license and the [notice](NOTICE) when you share it.

Copyright 2026 Raúl García Díaz.
