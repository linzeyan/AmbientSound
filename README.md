# Ambient Sound iOS App

An iOS application that provides ambient sound playback with features similar to the web-based white noise app.

## Features

- 8 ambient sounds (ocean, rain, fireplace, wind, birds, stream, thunder, white noise)
- Multi-track mixing - play multiple sounds simultaneously with individual volume control
- Sleep timer - set timer to automatically stop playback
- Favorites system - save favorite sound combinations
- Background playback - continue playing sounds when app is in background
- Audio session management - proper iOS audio handling for background playback
- Settings view - customize app preferences
- Visual feedback - clear playback state indicators

## Architecture

The app follows a clean architecture pattern with separation of concerns:

### Models
- `Sound` - Represents individual ambient sounds
- `SoundGroup` - Groups of sounds for favorites
- `PlaybackState` - Playback state enumeration

### Services
- `AudioManager` - Core audio management using AVAudioEngine
- `PlaybackManager` - Playback state and timer management
- `FavoritesManager` - Favorites persistence using UserDefaults

### Views
- SwiftUI views for the user interface
- Sound cards with play/pause and volume controls
- Timer controls
- Favorites management
- Settings view

### ViewModels
- `SoundViewModel` - ViewModel for individual sounds
- `TimerViewModel` - ViewModel for timer functionality

### Utilities
- `AudioSessionManager` - Audio session management
- `Constants` - App constants

## Implementation Status

See [docs/status.md](docs/status.md) for current implementation progress.

## Getting Started

The Xcode project (`AmbientSound.xcodeproj`) is generated from [project.yml](project.yml) via [xcodegen](https://github.com/yonaskolb/XcodeGen) — don't edit the `.xcodeproj` directly, edit `project.yml` and regenerate.

```sh
make setup   # install xcodegen (if needed) + generate the project — run this first
make build   # build for the iOS Simulator
make test    # run the unit test suite (boots a simulator if none is running)
make run     # build, install, and launch the app on a simulator
```

Or open `AmbientSound.xcodeproj` in Xcode after running `make generate`.

Before shipping, add actual sound files (`ocean.mp3`, `rain.mp3`, etc.) to the `AmbientSound` target — the app currently has no bundled audio.

## Requirements

- iOS 16.0+ (matches `project.yml`'s deployment target)
- Xcode 15+
- [xcodegen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

## License

This project is licensed under the MIT License.