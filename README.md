# OpenPhotoFrame

<p align="center">
  <img src="assets/icon.png" alt="OpenPhotoFrame Icon" width="128" height="128">
</p>

**Turn your old Android tablet into a beautiful digital photo frame.**

OpenPhotoFrame is a free, open-source slideshow app that syncs photos from your private cloud (Nextcloud) or local storage. No ads, no subscriptions, no nag screens – just your photos.

## ✨ Features

- **🖼️ Beautiful Slideshow** – Smooth crossfade transitions between your photos
- **☁️ Nextcloud Sync** – Sync photos from a Nextcloud public share link (WebDAV)
- **📁 Local First** – Works offline, photos are cached locally
- **✨ New Pictures First** – Newly arrived photos are shown right away, then the chosen order resumes
- **🔀 Photo Order** – Random with every photo once before any repeats, or by date taken, file name or place. The position survives a restart. Based on the photo order by [Michael Taylor](https://github.com/mtayloooor/OpenPhotoFrame), the date from file names on [LibrePhotoFrame](https://github.com/saimonn/LibrePhotoFrame) by Simon Séhier
- **👥 Portrait Pairs** – Optionally shows two portrait photos side by side on a landscape screen. Idea from [LibrePhotoFrame](https://github.com/saimonn/LibrePhotoFrame) by Simon Séhier
- **📤 Share from the Phone** – The Android app [Send to frame](phone/README.md) sends photos from the gallery's share menu over the home network, with the crop and a comment if you like
- **⚙️ Simple Settings** – Configure slide duration, transition speed, and sync interval
- **🌙 Always On** – Designed to run 24/7 as a dedicated photo frame
- **🔒 Privacy First** – Your photos stay on your server, no third-party cloud required

## 🚀 Why OpenPhotoFrame?

Existing apps like *Fotoo* or *PhotoCloud Frame Slideshow* are either:
- Riddled with **ads and nag screens**
- Require **paid subscriptions** for basic features
- Force you to use **public cloud services** (Google Photos, etc.)

OpenPhotoFrame is different:
- ✅ **100% Free & Open Source** (GPLv3)
- ✅ **No ads, no in-app purchases, no tracking**
- ✅ **Works with your self-hosted Nextcloud**
- ✅ **Simple & focused** – does one thing well (KISS principle)

## 📦 Installation

### Android
*Coming soon to F-Droid*

For now, build from source (see Development section).

### Linux (for Development/Testing)
```bash
flutter run -d linux
```

## 🔄 Automatic Updates

This fork can update itself from its own [GitHub releases](https://github.com/skyjumpy/openphotoframe/releases), without a computer: tap **Settings → Device → Search for updates → Check now**, then **Download & install**. Android may ask for confirmation (you may need to allow "Install unknown apps" once). The slideshow starts again after the update.

- **Safe:** the app only accepts a newer version of itself that is signed with the same key. It never offers versions of the original OpenPhotoFrame.
- **Test versions:** **Settings → Device → Test versions** lists the builds of open pull requests. Signed builds are published as pre-releases named `test-pr-…` and removed when the pull request is closed.
- **Rooted frames:** if Android's question doesn't show up, the app offers to install the update as root. Based on [ferni7's fork](https://github.com/ferni7/OpenPhotoFrame).
- **Automatic updates** (off by default): searches roughly every 8 hours and asks before installing. If the app is the device's **Device Owner**, it can also install silently.

### Silent updates via Device Owner

Device Owner is Android's device-management mode. It is what lets the app install updates without any confirmation dialog. It can only be set on a device with **no accounts** (e.g. right after a factory reset), via ADB:

```bash
adb shell dpm set-device-owner io.github.skyjumpy.openphotoframe/io.github.micw.openphotoframe.ScreenAdminReceiver
```

Then enable **Settings → Device → Automatic updates → Install without confirmation**. To remove it again later:

```bash
adb shell dpm remove-active-admin io.github.skyjumpy.openphotoframe/io.github.micw.openphotoframe.ScreenAdminReceiver
```

> Updates only install over an existing app when signed with the same key.

## 🛠️ Development

### Requirements
- Flutter SDK (3.x)
- Dart SDK

### Build & Run
```bash
# Clone the repository
git clone https://github.com/micw/OpenPhotoFrame.git
cd OpenPhotoFrame

# Get dependencies
flutter pub get

# Run on Linux (fast iteration)
flutter run -d linux

# Run on connected Android device
flutter run -d <device-id>
```

### Updating the App Icon
To update the app icon, replace `assets/icon.png` with your new icon (recommended: 1024x1024 PNG), then run:
```bash
dart run flutter_launcher_icons
cp assets/icon.png fastlane/metadata/android/en-US/images/icon.png
```
This generates the icons for iOS, Web, Windows, macOS and Linux and updates the F-Droid metadata.

The Android icon is a separate picture. It is in the `mipmap` folders under `android/app/src/main/res` and, for the phone app, `phone/android/app/src/main/res`: `ic_launcher_foreground.png` (108dp, of which launchers show the middle 72dp) and `ic_launcher.png` (Android 7).

### Architecture
The app follows a **Local First** architecture with clean separation of concerns:

- **Player (UI)** – Displays photos from a local directory with smooth transitions
- **Syncer (Service)** – Downloads photos from cloud sources in the background
- **Repository Pattern** – Abstracts storage access
- **Strategy Pattern** – Swappable playlist algorithms (random, weighted freshness)

## ⚙️ Configuration

Touch controls during the slideshow:

| Gesture | Action |
|---------|--------|
| Tap the center | Open settings |
| Tap the left/right edge, or swipe | Previous/next photo |
| Pinch, or double tap the center | Zoom in (the slideshow pauses) |
| Drag while zoomed | Move around in the photo |
| Tap while zoomed | Zoom out (the slideshow resumes) |

A zoomed photo returns to normal by itself after one minute without a touch.

Available settings:

| Setting | Description |
|---------|-------------|
| Time per photo | How long each photo is shown (5 sec - 15 min) |
| Transition time | Crossfade animation speed (0.5-5 sec) |
| Fill the screen with landscape photos | Crops landscape photos evenly around the center. Square and portrait photos are always shown whole. Can be changed for a single photo by holding a finger on it |
| Font | Font of the photo info: the standard font, Rouge Script, Playwrite Österreich (Austrian school cursive), Courgette or Playwrite Grundschrift (German school print) |
| Portrait photos in pairs | Shows two portrait photos side by side on a landscape screen. Off by default |
| Photo source | A folder you choose in the app (for example one filled by Syncthing) or Nextcloud/WebDAV |
| Sync Interval | Auto-sync frequency (disabled, or 5-60 min) |
| Delete Orphaned Files | Remove local photos deleted from server |

### 💡 Tip: Enter URL via ADB

If typing the Nextcloud URL on a tablet is cumbersome, you can paste it via ADB:

```bash
# Focus the URL input field on the tablet, then run:
adb shell input text 'https://cloud.example.com/s/YOUR_SHARE_TOKEN'
```

### 💡 Tip: Disable Lock Screen via ADB

Some Android devices (especially Huawei with EMUI) don't allow disabling the lock screen in the settings UI. You can disable it via ADB:

```bash
adb shell locksettings set-disabled true
```

### 🔑 Permissions on Android 10 and newer

Newer versions of Android restrict what an app may do in shared folders and while it is in the background. The app asks for these permissions or offers them in the settings. On frames without the matching settings pages, grant them via ADB:

```bash
# Android 11 and newer: receive, replace and delete photos
adb shell appops set --uid io.github.skyjumpy.openphotoframe MANAGE_EXTERNAL_STORAGE allow
# Open after switching on, in the morning and after updates
adb shell appops set io.github.skyjumpy.openphotoframe SYSTEM_ALERT_WINDOW allow
# Install updates from within the app
adb shell appops set io.github.skyjumpy.openphotoframe REQUEST_INSTALL_PACKAGES allow
# See the photos, and the place where they were taken (Android 10 to 12)
adb shell pm grant io.github.skyjumpy.openphotoframe android.permission.READ_EXTERNAL_STORAGE
adb shell pm grant io.github.skyjumpy.openphotoframe android.permission.ACCESS_MEDIA_LOCATION
```

Some frames with Android 11 still use the old storage system (`adb shell getprop persist.sys.fuse` prints `false`) and ignore the first command. If the app can't use the photo folder there, also run this and restart the app. It relies on `REQUEST_INSTALL_PACKAGES` from above:

```bash
adb shell pm grant io.github.skyjumpy.openphotoframe android.permission.WRITE_EXTERNAL_STORAGE
adb shell am force-stop io.github.skyjumpy.openphotoframe
```

## 🤝 Contributing

Contributions are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) before submitting a pull request.

## 📄 License

This project is licensed under the **GNU General Public License v3.0**.

See the [LICENSE](LICENSE) file for details.

The fonts in [assets/fonts](assets/fonts) are licensed under the SIL Open Font License 1.1. Their license texts are next to them.
