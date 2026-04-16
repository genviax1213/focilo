# Focilo Mobile

Flutter/Dart mobile app for Focilo.

## Scope

- Android and iOS
- Material 3 UI
- Local SQLite persistence with Drift
- Task board, task composer, and focus timer

## Run

```bash
cd /mnt/rll/projects/focilo/flutter_app
flutter pub get
flutter run
```

## Notes

- The app is branded as Focilo, but the repository still also contains the original Tauri desktop prototype under `tauri-app/`.
- The mobile app stores tasks, buckets, and focus sessions locally on device through Drift over SQLite.
