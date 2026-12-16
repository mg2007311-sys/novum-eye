# Backend contract

This is the contract the app speaks. It is a specification: the app is written
against it and tested with a mock that implements it, but no service runs it
yet. Every path is versioned under `/v1`.

Common rules:

- JSON in, JSON out, `Content-Type: application/json`, except multipart uploads.
- `Authorization: Bearer <access token>` on everything except sign-in and
  refresh.
- Errors are `{"error": {"code": "snake_case", "message": "one readable sentence"}}`
  with an HTTP status. The app maps 401 to a refresh, 408/429/5xx to a bounded
  retry, and 400/403/404 to a message it shows once.
- No model credential is ever issued to the client.

## POST /v1/auth/login

```json
{ "email": "mostafa@example.com", "password": "…" }
```

```json
{
  "access_token": "…", "refresh_token": "…", "token_type": "Bearer",
  "expires_in": 3600,
  "user": { "id": "usr_…", "email": "…", "display_name": "Mostafa", "created_at": "2026-01-01T00:00:00Z" }
}
```

`401 invalid_credentials`, `429 too_many_attempts` (with `Retry-After`).

## POST /v1/auth/refresh

`{ "refresh_token": "…" }` → the same token object. The refresh token rotates;
the old one stops working. `401 invalid_refresh_token` signs the person out.

## GET /v1/auth/me

`{ "user": { … } }`.

## POST /v1/auth/logout

`{ "refresh_token": "…" }` → `204`.

## DELETE /v1/account

`204`. Erases the account and its stored media. The app signs out locally after.

## POST /v1/stt

`multipart/form-data`: `audio` (WAV, 16 kHz mono), `language=auto`,
`sample_rate=16000`.

```json
{ "text": "what is this in front of me", "language": "ar", "duration_seconds": 3.4 }
```

Empty or unintelligible speech → `422 no_speech`. The app turns that into
"We could not hear that."

## POST /v1/images

`multipart/form-data`: `image` (jpeg or png, up to 8 MB).

```json
{ "id": "img_…", "width": 1024, "height": 768, "expires_at": "…" }
```

The id is what the question references; the bytes are not sent twice.

## POST /v1/assistant/respond (SSE)

```json
{
  "text": "what is this",
  "image_id": "img_…",
  "zoom": 5,
  "response_style": "concise_voice",
  "stream_audio": true
}
```

`Content-Type: text/event-stream`. Events, in order:

```
event: delta
data: {"text": "That is "}

event: delta
data: {"text": "a coffee machine."}

event: audio
data: {"audio_base64": "UklGR…", "mime": "audio/wav"}

event: done
data: {"turn_id": "trn_…", "usage": {"audio_seconds": 2.1, "image_count": 1}}

event: error
data: {"code": "model_timeout", "message": "The assistant could not answer. Try again."}
```

Rules the app relies on: unknown event names are ignored; a single event stays
under 1 MB; the stream must end with `done`, otherwise the turn fails with
`stream_incomplete`; the whole connection has a 30 s idle timeout. Answers are
written for listening: two sentences, no lists, no markdown.

## GET /v1/usage

```json
{
  "requests": 128, "audio_seconds": 640.5, "image_count": 42,
  "estimated_cost_usd": 1.87,
  "period_start": "2026-12-01T00:00:00Z", "period_end": "2026-12-31T23:59:59Z"
}
```

## Server-side requirements the app assumes

1. Rate limiting per account and per device, with `429` and `Retry-After`.
2. Idempotency on `/v1/images` by content hash, so a retried upload does not
   cost twice.
3. Media retention: an uploaded image is deleted within 24 hours unless the
   person saved it to their gallery.
4. Model choice is server-side. Swapping Qwen2.5-VL for another VLM, Whisper for
   another STT, or Kokoro/Piper for another TTS changes nothing in the app.
5. The service may run on serverless inference at first; the contract does not
   change when it moves to a dedicated GPU.
