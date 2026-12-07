This is a native iOS app (Swift, SwiftUI) in `apple/`. iPhone only, iOS 26+.

## Commands

```bash
cd apple && xcodegen generate                 # regenerate Spentry.xcodeproj after changing project.yml or adding files
cd apple/SpentryCore && swift test            # core logic tests
xcodebuild -project apple/Spentry.xcodeproj -scheme spentry -destination 'generic/platform=iOS Simulator' build
```

Run the core tests and an app build before declaring any task done.

## Rules

- `apple/Spentry.xcodeproj` is generated. Change `apple/project.yml`, never the project file.
- Keep app logic in SpentryCore where it doesn't need UIKit/SwiftUI, so it stays testable with `swift test`.
- Database migrations in `Migrations.swift` are append only. The phone's database already ran every existing one.
- On-disk paths and formats inherited from the old Expo build (`Documents/SQLite`, `ExpoSQLiteStorage`, the app-group JSON files, notification ids) hold the user's real data. Don't rename or reshape them without a migration.
