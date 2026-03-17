# Face Recognition Web Dashboard (`face_rec_web`)

Flutter (Web) admin dashboard for the Face Recognition Attendance system.

## How it works

- The backend is a Python/Flask app in `face_rec_system` running on `http://127.0.0.1:8000`.
- This Flutter web UI calls the backend REST APIs (`/login`, `/stats`, `/employees`, `/attendance`, etc.).
- Live camera view uses the backend MJPEG stream at `/video_feed`.

## Run (recommended)

From repo root, just run:

- `start_system.bat`

This will:

- Build the Flutter web app (only if needed)
- Start the backend (`python face_rec_system/main.py`)
- Open the dashboard in your browser at `http://localhost:8000`

## Develop the UI (Flutter)

```bash
cd face_rec_web
flutter pub get
flutter run -d chrome
```

Make sure the backend is running on port `8000`.
