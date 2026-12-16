# Novum Eye

The app for Novum's AI glasses. The glasses see and hear; this app asks the
assistant about it and speaks the answer back, on a phone, a tablet, a laptop
or a desktop.

This repository holds milestones 1, 2 and 3 of the spec: the app shell, the
glasses link, the voice-and-photo assistant, the gallery, settings, usage, and
the tests that cover them. The interface is dark by default, built from one
surface, one pill button and one segmented control, with type set in Inter
(SIL Open Font License, `assets/fonts/OFL.txt`). It runs end to end today against a simulated pair of
glasses and a simulated backend, so every screen can be judged before the
hardware and the servers exist. The real Bluetooth adapter and the real HTTP
client are already wired in behind the same interfaces: switching is a build
flag, not a rewrite.

## What is real and what is simulated

| Part | Today | Switch |
| --- | --- | --- |
| Glasses | `MockGlassesTransport` generates battery, frames and audio from bundled assets | `--dart-define=MOCK_GLASSES=false` uses `BleGlassesTransport` (needs a physical pair) |
| Backend | `Mock*` repositories answer locally | `--dart-define=MOCK_BACKEND=false` uses `AuthApi`, `AssistantApi`, `UsageApi` against `API_BASE_URL` |
| Voice | Real microphone capture (`record`), real playback (`just_audio`) | none needed |
| Storage | Real files on the device plus a JSON index | none needed |

Nothing else is faked: the protocol codec, the retry policy, the SSE parser,
token refresh, path safety and the logger are the same code that will ship.

## Requirements

- Flutter 3.50.3 (stable) or newer, Dart 3.14+
- Xcode for iOS/macOS, Android Studio + JDK 17 for Android, Visual Studio for
  Windows, `libgtk-3-dev` + `ninja-build` for Linux

## Run it

```bash
flutter pub get
flutter run -d chrome          # or: -d macos, -d windows, -d linux, an iOS/Android device
```

The development build opens in demo mode: sign in with any valid email and a
password of at least 8 characters, and a simulated pair of glasses is already
advertising.

Point it at a real backend:

```bash
flutter run \
  --dart-define=APP_ENV=production \
  --dart-define=API_BASE_URL=https://api.novum.example \
  --dart-define=MOCK_BACKEND=false \
  --dart-define=MOCK_GLASSES=false
```

`APP_ENV=production` refuses to start if the URL is not `https`, if the mock
backend is still on, or if the mock glasses are still on.

## Check it

```bash
flutter analyze                # static analysis, must print "No issues found!"
flutter test                   # 102 tests, unit + widget + one end-to-end flow
flutter build web --release    # the build this repository was verified with
```

Android, iOS, macOS, Windows and Linux builds are wired up (manifest, plist and
window titles included) but were **not** built on the machine that wrote this
code, because it has no Android SDK, no JDK and no Xcode.

## Layout

```
lib/
  core/        config, errors, logging, network, security, utilities
  app/         theme, root shell, MaterialApp
  shared/      breakpoints and shared widgets
  features/
    auth/      sign in, tokens, session
    device/    glasses transport, BLE protocol, device screen
    assistant/ voice question, photo, streamed answer
    gallery/   saved photos and clips
    settings/  preferences
    usage/     requests, audio minutes, cost
docs/          architecture, data models, security, API contract, milestones
```

`docs/architecture.md` has the folder tree, the ASCII diagram and the request
flow. `docs/ar-summary.md` is the plain-Arabic walkthrough.

## Licence note

`flutter_blue_plus` 2.x asks for a licence on every connect. The code passes
`License.commercial`, which is the correct declaration for a paid product but
requires a purchased licence from the package author before release. Until that
licence is bought, use `License.nonprofit` in `ble_glasses_transport.dart` or
ship without the BLE transport.
