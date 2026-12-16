# Security design

The app is the only place the person's account, their voice and their photos
meet, so the rules below are enforced in code and covered by tests, not left to
convention.

## 1. Secrets never live in the app

No model key, no service credential, no database password. Speech-to-text,
vision and speech all run behind the Novum backend. A build-time check refuses
to start a production build if the mock backend is on, or if the API URL is not
`https`.

## 2. Tokens go to the platform keystore, not to preferences

`SecureStore` wraps `flutter_secure_storage`: Keychain on iOS and macOS,
`EncryptedSharedPreferences` on Android, the platform secret store on desktop.
The web build has no keystore, so it uses an in-memory store instead: a browser
session is never written to localStorage and ends with the tab.
`TokenManager` owns the whole lifecycle:

- the access token is refreshed one minute before it expires;
- concurrent requests share a single refresh (single-flight), so ten parallel
  calls never fire ten refreshes;
- a refresh that fails on 401 signs the person out once, and every waiting
  request fails with `requiresSignIn` instead of looping;
- the token is attached by `ApiClient` at call time; no screen sees it.

## 3. Nothing personal in the log

`AppLogger` is the only way to write a log line, and it redacts before writing:
`Bearer` headers, JWTs, emails, API-key-shaped strings, long base64 blobs and
UUIDs are replaced with `[redacted]`. Below `LogLevel.warning` nothing is
written in a release build. A test feeds a token, an email and a key through the
logger and asserts none of them survives.

## 4. Files stay inside their folder

`PathSafety` generates every stored file name from an app id and sanitises any
name that arrives from the glasses: no separators, no `..`, no leading dot, a
length cap and a fallback name. `resolveInside(root, name)` returns a path only
when it stays inside the media directory, and `isInside` re-checks before a read
or delete. The gallery cannot be talked into reading `/etc/passwd`.

## 5. Transport

- `https` only for anything outside localhost, enforced at start-up.
- One JSON client with a 20 s request timeout and a 30 s idle timeout on the
  answer stream, so a stalled socket becomes a readable error instead of a
  spinner that never ends.
- Retries are bounded (3 attempts) with exponential backoff and jitter, and only
  for idempotent or explicitly safe calls: network errors, 408, 429, 5xx. A 401
  triggers one refresh, a 400/403/404 never retries.
- The SSE parser ignores unknown event names, caps a single event at 1 MB, and
  fails the turn if the stream ends without `done`.

## 6. Permissions, asked for at the moment they are needed

Bluetooth is requested when the person taps "Find my glasses", the microphone
when they hold to talk, the camera when they use the phone camera instead of the
glasses. A permanent denial explains where to change it and offers the settings
screen; the app keeps working without that feature.

## 7. What the app deliberately does not do

- It does not record audio in the background, and it does not keep a raw
  recording after transcription succeeds.
- It does not upload the gallery; photos leave the device only when they are
  attached to a question the person asked.
- It does not send diagnostics unless `shareDiagnostics` is on.
- It does not store analytics identifiers.

## 8. Third-party components

| Package | Why | Note |
| --- | --- | --- |
| `flutter_blue_plus` 2.3.16 | BLE | requires a licence on every `connect()`. The code passes `License.commercial`, which is right for a paid product **only after the licence is bought**. Until then, `License.nonprofit` or no BLE. |
| `record` 7.2.0 | microphone | uses the OS encoder; the app asks for WAV, 16 kHz mono |
| `just_audio` 0.10.6 | playback | no network audio, only bytes from the answer stream |
| `flutter_secure_storage` 11.2.0 | tokens | |
| `permission_handler` 13.0.2 | prompts | |
| `share_plus` 13.3.1 | share a photo | hands the file to the OS sheet, nothing else |

## 9. Known gaps before a public release

1. Certificate pinning is not implemented; add it once the production host is
   final.
2. The backend contract (below) is a specification, not a running service; its
   authentication, rate limits and abuse controls are still to be built.
3. No jailbreak/root detection. For a consumer app of this kind it is optional,
   but it should be a deliberate decision, not an omission.
4. Account deletion calls `DELETE /v1/account`; the server-side deletion job
   must be verified once the backend exists.
