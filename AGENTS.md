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
- The database lives in `Application Support/Database`, settings in the protected `Application Support/Settings.json`. Moving or reshaping either needs a migration; never wipe the user's data.
- `DatabaseFolder.swift` and `LegacySettings.swift` migrate the earlier build's layout on first launch. Delete them once the owner's phone has run a build that includes them.
- The app-group JSON files, notification ids and the App Intent's type and parameter names are read by the extension, the system and Shortcuts automations. Keep them stable.
