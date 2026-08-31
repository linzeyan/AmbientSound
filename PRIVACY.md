# AmbientSound — Privacy Policy

_Last updated: 31 August 2026_

AmbientSound ("the app") is a white noise and ambient sound player for relaxation, sleep, and focus. It is **not affiliated with any third-party service**.

## Summary

The app collects **no personal data**. It has **no backend server** and **no analytics or tracking** of any kind. The only data that can leave your device is synced to **your own iCloud account**, and only if you turn iCloud Sync on.

## Data We Collect

**None.** The developer does not collect, store, transmit, or have access to any of your data.

## Data Stored on Device

The app stores only the following locally on your device:

- **Favorites**: Sounds and saved mixes you mark as favorites (via `UserDefaults`)
- **Recently played**: The last 20 sounds you played (via `UserDefaults`)
- **Saved mixes**: Named mixer combinations and their per-sound volumes (via `UserDefaults`)
- **Your imported sounds**: Audio files you add yourself, plus their card name/glyph, stored in the app's private container
- **Your synthesized sounds**: The settings for tones, pads and descending tones you create — frequencies, rates and the card's name/glyph. These are numbers, not recordings; the app generates the audio from them as it plays (via `UserDefaults`)
- **Settings**: App preferences such as master volume, fade duration, timer, spatial motion, appearance, and language (via `UserDefaults`)

## iCloud Sync (optional, off by default)

If you enable **iCloud Sync** in Settings, favorites, recently played, saved mixes, your imported sounds and your synthesized sounds are synced across your devices through **Apple iCloud** (iCloud Key-Value Store and the app's iCloud Drive container). App preferences are not synced; they stay on each device. This data lives in **your personal iCloud account**; the developer has no server and no access to it. Turning sync off keeps all data on the device. Apple's handling of iCloud data is governed by [Apple's Privacy Policy](https://www.apple.com/legal/privacy/).

With sync off, no data ever leaves your device.

## Audio Files

The app includes 17 built-in sounds: 14 recorded ambient loops (ocean, rain, fireplace, wind, birds, stream, thunder, crickets, dripping water, zen bell, clock, page turning, keyboard, hair dryer) and 3 synthesized noises (white, pink, brown). All bundled audio files are:

- **CC0 / Public Domain** licensed
- Stored locally within the app bundle
- Never transmitted over the network

Audio files you import yourself stay in the app's private container (or your iCloud Drive container when sync is on) and are never sent to the developer.

## Siri & Shortcuts

The app offers Shortcuts actions (play a sound, stop playback, set the sleep timer). These run entirely on-device through Apple's App Intents framework; no data is collected.

## Permissions

The app requests **no special permissions**. Background audio is enabled solely to allow playback while the app is in the background or the device is locked. Importing a sound uses the standard system file picker, which grants access only to the file you choose.

## Children's Privacy

The app is not directed to children, though it is safe for all ages. We collect no data from anyone.

## Changes

If this policy changes, the updated version will be posted at this page.

## Contact

Questions or concerns: please open an issue on our GitHub repository.
