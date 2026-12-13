# SaveMate

SaveMate is an offline-first personal savings tracker. It stores Plans, Occurrences, Savings, Goals, and Reminder Configuration locally with SQLite and Drift.

## Features

- Create fixed-amount and target-based Saving Plans; pause, resume, archive, restore, and manually complete them.
- Track scheduled Occurrences and derive Pending, Saved, and Missed status from Saving records and local calendar dates.
- Create, edit, and delete Savings; see currency-separated totals, plan totals, and recent activity.
- Configure one optional local reminder per Plan.
- Use the Dashboard for active Plans, today's progress, missed Occurrences, total savings, and recent activity.
- Work offline; SQLite remains the source of truth.

Goals are represented in the database and Savings can link to a currency-compatible Goal. A standalone Goals Management UI is not currently available.

## Technology

- Flutter 3.47.8 / Dart 3.13.7
- Riverpod 3.5.0 and GoRouter 18.1.3
- Drift 2.35.4 and `drift_flutter` 0.3.1
- `flutter_local_notifications` 22.3.3, `flutter_timezone` 5.1.1, and `timezone` 0.11.2
- Android compile/target SDK 36, minimum SDK 24; Android Gradle Plugin 9.1.0, Gradle 9.3.1, Java/Kotlin JVM target 17
- iOS Bundle Identifier `com.savemate.app.ios`, deployment target 15.0

## Prerequisites and setup

Install Flutter 3.47.8 (which includes Dart 3.13.7), Android Studio with Android SDK 36, and Java 17 for Android builds.

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

## Architecture

The code follows a feature-based layered structure:

- `lib/core/`: database, routing, platform events, and shared utilities/widgets.
- `lib/features/<feature>/domain/`: entities, repository contracts, and business rules.
- `lib/features/<feature>/data/`: Drift data sources, models, and repository implementations.
- `lib/features/<feature>/presentation/`: screens and Riverpod providers.

Presentation code uses providers and repository/domain APIs; screens do not query SQLite directly. The Drift schema is currently version 3:

- v1 → v2 adds `status_before_archive` so Restore can return a Plan to its prior status.
- v2 → v3 adds a unique index on `notifications.plan_id` to enforce one Reminder Configuration per Plan.
- If v3 migration encounters legacy duplicate Reminder rows, it stops and preserves those rows for manual resolution.

## Money and local data

Amounts are stored as integer minor units and currencies are kept separate. SaveMate's local SQLite database is **not encrypted by an application-level encryption layer**. Android backup rules exclude the database and SQLite sidecars from cloud backup and device transfer. On iOS, the database is stored in a dedicated Application Support directory excluded from backup; existing databases are moved from the previous Documents location without changing the Drift schema. These rules have been source-checked but require device-level backup validation.

## Reminders

Reminders use inexact local notifications with generic content. Permission is requested only when a user enables a reminder for the first time, not at app startup or resume. SaveMate schedules reminders by local calendar date and wall-clock time, handles DST gaps/overlaps, skips past reminder times, and keeps up to 60 SaveMate notifications pending. Paused, archived, completed, disabled, or already-saved Occurrences are not scheduled. Android reboot restoration uses the notification plugin's receiver; startup, resume, and timezone reconciliation rebuild OS state from SQLite.

## Android signing

Android identity is `com.savemate.app`, display name `SaveMate`, version `1.0.0+1`.

Debug builds use standard Android debug signing and do not require the owner's production key. Release builds require `key.properties` and the production keystore under the user's `.android-signing` directory. Keep credentials and keystores outside the repository. Release signing fails with an actionable error when those files are unavailable; it never falls back to debug signing.

```sh
flutter build apk --debug
```

For a signed release, provide `storeFile`, `keyAlias`, `storePassword`, and `keyPassword` in the external `key.properties` file. Never commit that file or a keystore.

## iOS Simulator build

The `savemate-ios-simulator` Codemagic workflow pins Flutter 3.47.8 and Xcode 26.1.1. It resolves packages, checks formatting, analyzes and tests the project, then runs:

```sh
flutter build ios --simulator --no-codesign
```

The expected artifact is `build/ios/iphonesimulator/Runner.app`. It is an unsigned Simulator app and cannot be installed on an iPhone. This workflow still needs a successful macOS/Xcode run.

## Validation and limitations

Verified locally with Flutter 3.47.8 / Dart 3.13.7: formatting check passed, `flutter analyze` reported no issues, all 174 tests passed, the Debug APK built with Android debug signing, and the Release APK built with the production signing configuration. These results do not include an iOS/Xcode build.

The project owner reports 13/13 physical-device cases passing on vivo 1938 / Android 12 (API 31), including notification delivery, app lifecycle, reboot, and data migration. That result has not been independently repeated here. Android 13+ permission behavior and iOS Simulator/iPhone behavior still require validation. No backend synchronization is included.

## Contributions

This public repository is intended for viewing and learning. Only the owner and explicitly authorized collaborators should have write access. External contributors may propose changes through Pull Requests; the owner reviews and approves changes before merging into `main`. Branch protection and GitHub access settings must be verified in GitHub and are not asserted by this README.

## License

SaveMate is released under the MIT License. See [LICENSE](LICENSE).
