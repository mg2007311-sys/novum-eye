# Milestones

The spec's three milestones, what each one contains, and what was actually run
on the machine that built this.

## Milestone 1 — project setup, security and config, glasses bridge

| Delivered | Where |
| --- | --- |
| Flutter project for android, ios, web, macos, windows, linux | `pubspec.yaml`, platform folders |
| Build-time configuration with a production guard | `lib/core/config/app_config.dart` |
| One failure type for the whole app | `lib/core/errors/app_failure.dart` |
| Logger that redacts tokens, emails, keys | `lib/core/logging/app_logger.dart` |
| HTTP client, retry policy, SSE parser | `lib/core/network/` |
| Secure token store and refresh manager | `lib/core/security/` |
| Permission service (Bluetooth, microphone, camera) | `lib/core/security/permission_service.dart` |
| BLE packet format, chunking, CRC, reassembly | `lib/features/device/data/novum_protocol.dart` |
| `GlassesTransport` interface + mock simulator | `lib/features/device/` |
| Real BLE adapter behind the same interface | `lib/features/device/data/ble_glasses_transport.dart` |
| Device screen: scan, pair, battery, zoom | `lib/features/device/presentation/` |
| Theme, responsive shell, shared status views | `lib/app/`, `lib/shared/` |
| Tests: config, failures, retry, SSE, path safety, redaction, tokens, protocol, mock transport, device controller | `test/core/`, `test/device/` |

Trade-off: the mock simulator is a first-class transport, not a debug branch in
the UI, so the same screens and the same controller run against hardware later.

## Milestone 2 — AI pipeline, audio, zoom, media

| Delivered | Where |
| --- | --- |
| Microphone capture at 16 kHz mono, WAV container | `lib/features/assistant/data/audio_services.dart`, `lib/core/utils/wav.dart` |
| Transcription, image upload, streamed answer with audio | `lib/features/assistant/data/assistant_api.dart` |
| Mock assistant that answers locally in demo mode | `lib/features/assistant/data/mock_assistant_repository.dart` |
| Assistant controller: stages, cancel, one failure at a time | `lib/features/assistant/presentation/assistant_controller.dart` |
| Assistant screen: hold to talk, live words, playback, retry | `lib/features/assistant/presentation/assistant_screen.dart` |
| Zoom state and commands (1x, 2x, 5x, 10x) end to end | device controller, protocol, assistant request |
| Media intake: every frame and clip saved as it arrives | `lib/features/gallery/presentation/gallery_controller.dart` |
| File store with atomic index and path safety | `lib/features/gallery/data/media_store.dart` |
| Gallery, preview, delete, share | `lib/features/gallery/presentation/` |
| Tests: assistant controller, media store, WAV, end-to-end mock flow | `test/assistant/`, `test/gallery/`, `test/integration/` |

Trade-off: the answer stream is text plus base64 audio in the same SSE
connection rather than a second socket. One connection is easier to time out
and to cancel, and it keeps the answer and its voice in step.

## Milestone 3 — auth, settings, tests, security audit

| Delivered | Where |
| --- | --- |
| Sign in, refresh, sign out, delete account | `lib/features/auth/` |
| Login screen with field-level messages | `lib/features/auth/presentation/login_screen.dart` |
| Demo sign-in in demo mode | `lib/features/auth/data/mock_auth_repository.dart` |
| Settings: default zoom, audio output, auto-save, diagnostics, haptics | `lib/features/settings/` |
| Usage: requests, audio minutes, images, estimated cost | `lib/features/usage/` |
| Responsive behaviour on phone, tablet, laptop, desktop | `lib/shared/responsive/breakpoints.dart`, every screen |
| Android manifest permissions and iOS usage strings | `android/`, `ios/` |
| Display name "Novum Eye" everywhere user-facing | android, ios, web, windows, linux, macos |
| 102 tests, static analysis clean | `test/` |
| Security audit written down, with gaps listed | `docs/security.md` |

## Verification, honestly

Run on the build machine (Linux, Flutter 3.50.1 stable, Dart 3.10):

| Command | Result |
| --- | --- |
| `flutter analyze` | **No issues found!** (strict-casts, strict-inference, strict-raw-types, `avoid_print` and `todo` as errors) |
| `flutter test` | **102 tests, all passed** |
| `flutter build web --release` | **built** (this is the build proof in this repository) |

Not run here, because the machine has no Android SDK, no JDK and no Xcode:

- `flutter build apk` / `flutter build appbundle`
- `flutter build ios` / `flutter build ipa`
- `flutter build macos` / `flutter build windows` / `flutter build linux`

Not verified at all, because the hardware and the service do not exist yet:

- pairing with a physical pair of glasses over BLE (the adapter compiles and
  follows the documented GATT layout, but has never talked to real hardware);
- the real backend contract (`docs/api-contract.md` is a specification);
- latency, battery use and thermal behaviour on a phone.

The next step for each is a device in hand and a staging endpoint: both are
build-flag switches, not code changes.

## What comes after

1. Buy the `flutter_blue_plus` commercial licence (or ship with
   `License.nonprofit`) — required before any release that uses BLE.
2. Stand up the backend from `docs/api-contract.md`, then run the same test
   suite against it with `--dart-define=MOCK_BACKEND=false`.
3. Pair a physical pair of glasses and record the real GATT service and
   characteristic UUIDs in `ble_glasses_transport.dart`.
4. Certificate pinning, crash reporting without PII, and store listings.
