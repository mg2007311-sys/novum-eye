# Architecture

## Folder structure

```
novum-eye/
├── android/                 manifest with Bluetooth, camera and microphone permissions
├── ios/                     Info.plist usage strings, display name "Novum Eye"
├── web/                     manifest.json, index.html (title, theme colour)
├── macos/ windows/ linux/   desktop runners, window titles set
├── assets/media/            simulator frame (png) and clip (mp4) used by the mock glasses
├── lib/
│   ├── main.dart            start-up: config check, logger, ProviderScope
│   ├── app/
│   │   ├── app.dart         MaterialApp, locale ar/en, theme
│   │   ├── theme.dart       brand colours, typography, component themes
│   │   └── root_shell.dart  the four destinations and their responsive shell
│   ├── core/
│   │   ├── config/app_config.dart        build-time settings, production guard
│   │   ├── errors/app_failure.dart       one failure type for the whole app
│   │   ├── logging/app_logger.dart       the only log writer, redacts PII
│   │   ├── network/api_client.dart       HTTP, auth header, JSON, multipart, SSE
│   │   ├── network/retry_policy.dart     exponential backoff, jitter, which errors retry
│   │   ├── network/sse.dart              server-sent events parser
│   │   ├── platform/clock.dart           injectable clock for tests
│   │   ├── security/secure_store.dart    Keychain / Keystore wrapper
│   │   ├── security/auth_tokens.dart     access + refresh token model
│   │   ├── security/token_manager.dart   refresh-once, single-flight, sign-out on failure
│   │   ├── security/permission_service.dart  Bluetooth, microphone, camera prompts
│   │   ├── utils/ids.dart                sortable unique ids
│   │   ├── utils/path_safety.dart        file names and paths kept inside the media folder
│   │   ├── utils/wav.dart                16 kHz mono PCM to WAV container
│   │   └── providers.dart                shared singletons (config, client, logger, ...)
│   ├── shared/
│   │   ├── responsive/breakpoints.dart   compact < 600 ≤ medium < 1024 ≤ expanded
│   │   └── widgets/status_views.dart     loading, empty, error, offline
│   └── features/
│       ├── auth/        domain (session, repository) · data (api, impl, mock) · presentation
│       ├── device/      domain (models, transport) · data (protocol, mock, ble) · presentation
│       ├── assistant/   domain (turn, events) · data (api, audio, mock) · presentation
│       ├── gallery/     domain (media item, repository) · data (file store) · presentation
│       ├── settings/    domain (user settings) · data (prefs) · presentation
│       └── usage/       domain (summary) · data (api) · presentation (providers)
└── test/
    ├── support/fakes.dart       asset bundle, clock, audio, playback, assistant, permissions
    ├── core/                    failure, retry, sse, path safety, logger, wav, tokens, client
    ├── device/                  protocol codec, mock transport, controller
    ├── assistant/ gallery/ settings/   controller and store behaviour
    ├── widget/                  login screen, root shell
    └── integration/mock_flow_test.dart  pairing → photo → question → answer → gallery
```

Every feature is three layers. `domain` holds plain models and an interface,
`data` holds one implementation that talks to the outside world plus a mock,
`presentation` holds the Riverpod controller and the screens. Screens never
import `http`, `flutter_blue_plus` or `record`; they read a provider.

## The shape of the system

```
                    ┌──────────────────────────────────────────┐
                    │              Novum Eye          │
                    │            (Flutter, one codebase)       │
                    └──────────────────────────────────────────┘
                                      │
        ┌─────────────────────────────┼─────────────────────────────┐
        │                             │                             │
   presentation                  presentation                  presentation
  DeviceScreen                  AssistantScreen               Gallery / Settings
        │                             │                             │
  DeviceController              AssistantController          GalleryController
        │                             │                       SettingsController
        ▼                             ▼                             ▼
  GlassesTransport           AssistantRepository            MediaRepository
  (interface)                 (interface)                   (interface)
        │                             │                             │
   ┌────┴─────┐                 ┌─────┴──────┐                      │
   ▼          ▼                 ▼            ▼                      ▼
 MockGlasses BleGlasses     MockAssistant  AssistantApi      FileMediaStore
 (assets)    (BLE GATT)     (local)        (HTTP + SSE)      (files + index.json)
                  │                             │
                  ▼                             ▼
          ┌───────────────┐          ┌────────────────────────┐
          │ Physical      │          │ Novum backend          │
          │ glasses       │          │ /v1/stt /v1/images     │
          │ BLE GATT      │          │ /v1/assistant/respond  │
          └───────────────┘          │ (SSE)  /v1/usage       │
                                     └───────────┬────────────┘
                                                 │
                                     ┌───────────┴────────────┐
                                     ▼                        ▼
                              STT service              VLM + TTS services
```

Two rules hold this together:

1. **The app never holds a model key.** Speech-to-text, vision and speech run
   behind the backend, so a model can be replaced without an app release and a
   credential never reaches a phone.
2. **Hardware and servers are behind interfaces.** The simulator and the real
   glasses satisfy the same `GlassesTransport`; the mock and the real backend
   satisfy the same repositories. Tests use the mocks; a build flag chooses.

## One question, end to end

```
person taps the ring / says the wake word
        │
        ▼
AssistantController.startListening()
        │  PermissionService.ensureMicrophone()
        ▼
AudioCaptureService (record)  ──► 16 kHz mono PCM  ──► WavWriter  ──► RecordedAudio
        │
        ▼
AssistantRepository.transcribe()      POST /v1/stt (multipart)
        │
        ▼  text
AssistantRepository.uploadImage()     POST /v1/images  (only if a frame was captured)
        │
        ▼  image_id
AssistantRepository.respond()         POST /v1/assistant/respond  (SSE)
        │
        ├── event: delta  ──► words appear on screen as they arrive
        ├── event: audio  ──► base64 WAV ──► AudioPlaybackService ──► the glasses or the phone
        ├── event: done   ──► AssistantTurn(id, text, latency, usedImage)
        └── event: error  ──► AppFailure ──► one readable sentence on screen
        │
        ▼
GalleryController  ◄── MediaIntake (saves whatever the glasses send, as it arrives)
```

The photo path is separate and never blocks the answer: the frame is uploaded,
the id is attached to the question, and if the upload fails the question is
still asked without it.

## Responsive behaviour

Three width classes, one build:

| Class | Width | Shell | Login | Device | Assistant | Gallery |
| --- | --- | --- | --- | --- | --- | --- |
| compact | < 600 | bottom navigation bar | one column, 20 px margins | stacked cards | stacked: preview above transcript | 2-column grid |
| medium | 600–1023 | navigation rail | one centred column, max 420 | two columns | preview left, transcript right | 3-column grid |
| expanded | ≥ 1024 | extended rail with labels | centred column, max 420 | three panes | three panes, max content 1180 | 4–5 column grid |

The grid count comes from the same breakpoints, so a phone in landscape is a
medium window and gets the tablet layout. Nothing is hidden at a small size: the
same controls exist, they stack.
