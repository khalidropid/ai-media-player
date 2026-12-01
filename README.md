# AI Media Player

Flutter Android client for the deployed AI Media backend.

## Current scope
- Resolve online media URLs through the backend.
- Play resolved audio/video streams with MediaKit.
- Upload local audio/video files for transcription.
- Translate timestamped transcript segments in chunks.
- Display searchable, seekable transcript and subtitle overlay.
- Export SRT, VTT, or TXT.
- Store backend URL and API key locally on device.

## Backend
Default API base URL: https://ai-media-backend-ifyy.onrender.com

The app sends the API key using the `X-API-Key` header. Configure it in **Settings** in the app.

## Build APK
The GitHub Actions workflow **Android APK** builds a debug APK on pushes and manual dispatch. Download the artifact named `ai-media-player-debug-apk` from the workflow run.

## API contract used
- `GET /health`
- `POST /api/v1/resolve-url` with `{ "url": "..." }`
- `GET /api/v1/proxy-stream` (Range requests supported)
- `POST /api/v1/transcribe` (multipart file or JSON online URL)
- `POST /api/v1/translate-chunk` with `{ "segments": [...], "target_lang": "..." }`
- `POST /api/v1/export` for SRT/VTT/TXT

The app is an MVP client; backend response variations are handled defensively where possible.
