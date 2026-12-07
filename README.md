# Spentry

A native iOS expense tracker that turns Maldivian bank SMS (BML, MIB) into expenses.

## Layout

- `apple/project.yml`: XcodeGen spec for the app, the TransferReply notification extension and the app tests.
- `apple/SpentryCore`: Swift package with the parsers, database and stores, plus the `spentry-verify` CLI.
- `apple/App`: the SwiftUI app.

## Develop

```bash
cd apple
xcodegen generate                      # creates Spentry.xcodeproj (not checked in)
open Spentry.xcodeproj
(cd SpentryCore && swift test)         # core tests on macOS
```
