# AI Media Player

Flutter Android media player with AI transcription and multilingual translation, powered by the existing deployed backend.

## Implemented in the Flutter client
- Resolve online media URLs and play audio/video streams with MediaKit.
- Open local audio/video files for playback.
- Transcribe online URLs and local audio files through the backend.
- Translate timestamped segments in batches, with language selection.
- Show synchronized original and translated subtitles over the video.
- Search transcript text and jump to a segment's timestamp.
- Save the latest 20 transcripts locally for offline transcript access.
- Export and share SRT, VTT, and TXT transcript files.
- Configure the backend URL/API key and test backend connectivity.
- Arabic RTL interface and dark Material theme.

## Backend
The backend is already deployed and is not built by this repository.

Default API base URL: https://ai-media-backend-ifyy.onrender.com

The app sends the API key using the `X-API-Key` header. Configure it in **Settings** in the app.

## Android compatibility and APK size
The **Android APK** workflow builds separate optimized release APKs for:
- `armeabi-v7a` — 32-bit ARM devices.
- `arm64-v8a` — most modern Android phones.
- `x86_64` — compatible x86-64 devices and emulators.

Download the artifact named `ai-media-player-all-architectures-release-apks` from the successful GitHub Actions run. Install the APK matching the device architecture; separate APKs avoid bundling every native ABI into each download.

## Build locally
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

## API contract used
- `GET /health`
- `POST /api/v1/resolve-url` with `{ "url": "..." }`
- `GET /api/v1/proxy-stream` (Range requests supported)
- `POST /api/v1/transcribe` (multipart file or JSON online URL)
- `POST /api/v1/translate-chunk` with `{ "segments": [...], "target_lang": "..." }`
- `POST /api/v1/export` for SRT/VTT/TXT

## Current limitations
- Transcript history is stored locally; media files themselves are not downloaded for offline playback.
- Audio normalization/transcoding to 16 kHz mono Opus is not yet included in the Android client.
- Receiving media directly from Android's Share menu is not yet wired.
- The player uses MediaKit's native libraries; final APK sizes and ABI availability must be confirmed from the CI artifacts on real devices.
