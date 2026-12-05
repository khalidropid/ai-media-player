# AI Media Player

A Flutter Android media player with AI transcription, multilingual translation, synchronized subtitles, and an existing remote AI backend.

## Current client features
- Play local audio/video files and resolve online media URLs.
- Extract audio locally from video files to mono Opus before upload.
- Transcribe standalone local audio files and online media URLs through the backend.
- Translate timestamped segments in batches with selectable target language.
- Display original and translated subtitles over the video, synchronized to playback.
- Search transcripts and seek directly to a segment.
- Store up to 20 transcripts in a local SQLite database.
- Download supported direct media streams into app-private storage for offline playback.
- Browse, play, and delete downloaded offline media.
- Export and share SRT, VTT, and TXT files.
- Receive shared text/URLs and shared media files from Android apps through native Android intents.
- Configure backend URL/API key and test backend connectivity.
- Riverpod service registration and a repository abstraction separate UI from backend transport.
- Arabic RTL interface and dark Material theme.

## Backend
The backend is deployed separately and is not built by this repository.

Default API base URL: https://ai-media-backend-ifyy.onrender.com

The app sends the API key using the `X-API-Key` header. Configure it in **Settings**.

## Android compatibility and APK size
The GitHub Actions workflow builds release APKs separately for:
- `armeabi-v7a` — 32-bit ARM devices.
- `arm64-v8a` — most modern Android phones.
- `x86_64` — compatible x86-64 devices and emulators.

Download the artifact named `ai-media-player-all-architectures-release-apks` from a successful workflow run and install the APK matching the device architecture. Separate APKs avoid bundling native libraries for other architectures into each download.

The Android project is generated during CI. The tracked `android-src/MainActivity.kt` is copied into the generated project to implement lightweight share-intent handling without adding another Flutter plugin or native media library.

## Build locally
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

## API contract used
- `GET /health`
- `POST /api/v1/resolve-url` with JSON `{ "url": "..." }`
- `GET /api/v1/proxy-stream` with a public HTTP(S) media URL (Range requests supported; redirect destinations are revalidated)
- `POST /api/v1/transcribe` with multipart file upload or multipart `url` form field
- `POST /api/v1/translate-chunk` with JSON `{ "segments": [...], "target_lang": "..." }`
- `POST /api/v1/export` for SRT/VTT/TXT

## Known limitations before a production release
- Offline media download currently targets direct downloadable media URLs. Adaptive HLS/DASH playlists may require server-side packaging and are not guaranteed to be saved as a single playable file.
- Video audio is extracted locally to mono Opus before upload. Standalone local audio files currently use the selected source file format.
- Android sharing currently opens the first shared file when multiple files are selected.
- Final APK sizes, native player availability, and playback behavior must be verified on physical devices across all three ABIs.
- The current app is a functional development build, not yet a fully release-certified product.
