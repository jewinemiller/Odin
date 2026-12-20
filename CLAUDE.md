# Odin

Odin is a native iOS app for generating and editing fantasy worlds and the stories set in them. It will grow into a suite of world-building and story-writing tools, built out incrementally.

## Tech Stack

- **Language / UI:** Swift, SwiftUI
- **Project:** `Odin.xcodeproj` (scheme `Odin`); sources live in `Odin/` (file-system synchronized group, so new files in `Odin/` are picked up automatically)
- **Development device:** the physical iPhone Duo connected to this Mac (devicectl name `RHA`, identifier `00008160-000A035134C00036`). All builds are installed and tested there.

## Immutable Guidelines

### Data
- Local-first: everything is stored on the device, and the app works fully offline.
- Every file and project the user creates is saved to the user's iCloud, so nothing is lost if the device is lost. New data types must be included in iCloud backup from the start.
- iCloud is the only remote storage. No custom servers, third-party backends, or other cloud services.

### Testing
- Do not write unit tests or integration tests.
- Every change is built and installed on the iPhone Duo, where the user tests it by hand. Spend tokens and context on development, not testing.

### Scope
- Work only inside this directory. Never read or explore directories above it.

### Code Organization
- Keep code organized and files focused.
- Move logic into helper functions when it is used more than once.
- Avoid nesting unless strictly necessary; prefer early returns and small functions.

## Git Workflow

- Commit and push every change.
- Do work on a feature branch (e.g. `feature/<name>`), not directly on `main`.
- When a feature is finished, merge its branch into `main` and push `main`. No manual review is needed; branches exist to keep work isolated.
- If a push fails (e.g. SSH key unavailable), continue working locally and tell the user. They will ask for a re-push when they are available.

## Build & Install

Build for the connected device and install it:

```sh
xcodebuild -project Odin.xcodeproj -scheme Odin -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath build \
  -allowProvisioningUpdates build

xcrun devicectl list devices            # find the physical iPhone's identifier
xcrun devicectl device install app --device 00008160-000A035134C00036 \
  build/Build/Products/Debug-iphoneos/Odin.app
```

Signing uses the paid Apple Developer team `UFE3UFZK58` (identity "Apple Development: Josh Winemiller (2F8TXNLZGQ)", wildcard profile "iOS Team Provisioning Profile: *"). Do not use the free Personal Team (`DA5H8W2E6J`).
