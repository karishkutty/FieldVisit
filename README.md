# FieldVisit

Field agents need to log visits where mobile coverage is unreliable. FieldVisit saves visits on Android first and shows today's work. **Sync uses a local simulation. No visit data or photos leave the app through sync.**

## Screen recording

[Watch the FieldVisit demo on a Samsung Galaxy M36 (MP4, 40 seconds)](docs/demo.mp4)

The demo saves a visit in airplane mode and reopens the app offline to show that the visit is still pending. After reconnection, the mock upload fails once. Tapping Retry syncs the same visit.

## Features

- Today's visits in local time, newest first, with outcome, note, optional photo and sync state.
- Required trimmed shop name and preselected outcome. Notes and photos are optional.
- Offline saving, foreground retry and manual queue retry.

## Run

Use Flutter stable (tested with 3.50.3 and Dart 3.14.3), Android Studio with Android SDK and bundled Java, and a connected Android device or accelerated emulator. The lockfile requires Flutter 3.47+ and Dart 3.14+. From the project root run

```sh
flutter doctor -v
flutter pub get
flutter devices
flutter run
```

Choose Android. Platform files are included. Avoid simultaneous builds or cleaning during a build. Run `flutter build apk --debug` for a debug APK.

## Architecture and stack

Lightweight MVVM keeps form state in the view. Provider owns the list ViewModel. SQLite doubles as the durable queue.

| Path | Responsibility |
|---|---|
| lib/main.dart | Material UI, validation, UUID creation, image_picker and photo copy |
| lib/visits_view_model.dart | ChangeNotifier, connectivity_plus events, lifecycle and refresh |
| lib/visit.dart | Immutable model and SQLite mapping |
| lib/visit_store.dart | sqflite, date filter and outbox |
| lib/sync_service.dart | Sequential uploads, timeout, retries and fake endpoint |
| test/ | In-memory fixtures, unit and widget tests |
| android/ | Android host and Gradle configuration |

## Storage and sync

Save inserts a pending UUID row in the app documents database `visits.db` before returning to the list. Photos are copied to `visit_photos/<uuid>.jpg` under documents and stay local. An empty path represents no photo, preserving the existing schema. Normal restart keeps the files. Uninstalling or clearing data can remove them.

Startup, resume, save, reconnect, pull-to-refresh and Retry scan all unsynced dates. Retry includes other failed rows. A network interface is a prerequisite, not proof of internet access. The mock can acknowledge on Wi-Fi without internet. Transport is checked again before marking synced. Errors or a ten-second timeout mark the row failed. Other rows continue while connected. Overlapping triggers share one run and request another scan. Each ID is attempted once per run. A timeout cannot cancel an underlying Future, so a retry joins any still-active request.

## Tests and demo

```sh
flutter analyze
flutter test
flutter test test/sync_service_test.dart
flutter test test/widget_test.dart
```

1. Online, save without a photo. Verify local confirmation then Synced.
2. Use USB or an installed APK. Enable airplane mode and turn Wi-Fi off too. Save two shops. Expect Waiting to sync. Close and reopen offline, verify both records and tap Retry. Restore connectivity with the app open and verify both sync.
3. To simulate API failures, stop the app and launch one configuration below.

```sh
flutter run --dart-define=MOCK_SYNC=fail-once
flutter run --dart-define=MOCK_SYNC=fail
```

With a connection, save a new shop. In fail-once mode each UUID fails its first attempt per process. Tap Retry in the same session to succeed. In fail mode retries keep failing. Rebuild normally to restore success. Synced rows are skipped.

4. Cancel or deny camera access and save without a photo. Capture another photo offline and verify it after restarting.

## Limitations and next steps

No real server, scheduled background worker, cross-device backup or iOS target. Local timestamps preserve wall time without timezone offsets. A process kill during capture can lose an unsaved form. A failed insert after photo copy may leave an unreferenced file. A production transport should support cancellation, bounded backoff and server-side idempotency using the visit UUID. If an acknowledgement is lost, the server should return the original result on retry instead of inserting a duplicate.
