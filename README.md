# Makeitisie

A local-only iOS app for gym sessions (strength + cardio) and daily macros, built for
training in a calorie deficit. Swift 6, SwiftUI, SwiftData, iOS 17+. No account, no
backend, no network calls, no third-party dependencies.

## Status

Built in phases; each phase is a working, testable build.

| Phase | Scope | State |
|---|---|---|
| 1 | Project setup, data model, seed program, program JSON import/export, 3-tab shell | **Done** |
| 2 | Lift mode: logging, set/rest timer flow, finish summary, session restore, program editor | Next |
| 3 | Live Activity + Dynamic Island, notifications, App Intents buttons | |
| 4 | Adaptive rest ranges + Duo mode | |
| 5 | Progression engine (unit-tested, rest-aware) + hints | |
| 6 | Progress tab: attendance, streaks, exercise charts, body weight | |
| 7 | Nutrition tab: remaining macros, quick add, saved foods, target calculator | |
| 8 | Cardio mode, intervals, cardio Live Activity, nutrition link, cardio charts | |
| 9 | Polish: haptics, empty states, accessibility, light/dark check | |

## Requirements

- Xcode 16 or later (Swift 6 language mode, Swift Testing, synchronized folders)
- iOS 17.0+ (iPhone)
- An Apple ID in Xcode for signing (a free account works for running on your own iPhone)

## Xcode setup

The project is generated from [`project.yml`](project.yml) with
[XcodeGen](https://github.com/yonaskolb/XcodeGen), and the generated
`Makeitisie.xcodeproj` is committed, so you don't need XcodeGen to build.

1. Clone the repo and open `Makeitisie.xcodeproj`.
2. Select the **Makeitisie** target → **Signing & Capabilities**:
   - **Team:** pick your team. Keep *Automatically manage signing* on.
   - **App Groups** is already listed with `group.com.vviet2307.makeitisie`. Make sure
     its checkbox is ticked; Xcode registers the group on your account at the first build.
3. Do the same **Team** selection for the **MakeitisieTests** target.
4. Pick an iPhone simulator or your device and press **⌘R**.

If Xcode says the bundle identifier or App Group is unavailable (identifiers are
global across Apple accounts), use your own prefix in all three places:

- `project.yml`: `bundleIdPrefix`, both `PRODUCT_BUNDLE_IDENTIFIER` values and the
  `com.apple.security.application-groups` entry
- `Shared/AppGroup.swift`: `AppGroup.identifier`

then run `xcodegen generate` (`brew install xcodegen`). Without XcodeGen, change the
same values in Xcode's target settings and in `Config/Makeitisie.entitlements`.

What's configured:

| Item | Value | Why |
|---|---|---|
| Deployment target | iOS 17.0 | SwiftData, `@Observable`, `sensoryFeedback` |
| Swift | 6.0, complete concurrency checking | Required stack |
| Capability | App Groups `group.com.vviet2307.makeitisie` | The SwiftData store lives in the shared container from day one, so the widget extension can read it without a data migration later |
| Info.plist | `Config/Makeitisie-Info.plist` | Display name, portrait only, launch screen, `ITSAppUsesNonExemptEncryption = NO` |
| Not needed | Push Notifications, Background Modes | Live Activities update via `Text(timerInterval:)`; notifications are local |

Phase 3 adds a **Widget Extension** target (Live Activities, same App Group),
`NSSupportsLiveActivities = YES` in the app's Info.plist, and the App Intents. The
setup steps for that target come with that phase.

### Tests

- **⌘U** in Xcode runs both suites: `MakeitisieTests` (SwiftData import/export and
  seeding against an in-memory store) and `MakeitisieCoreTests` (domain logic).
- The core package also runs without a simulator:
  `cd Packages/MakeitisieCore && swift test`.

### Regenerating the project

Source folders are Xcode 16 *synchronized folders*: files you add to `Makeitisie/`,
`Shared/` or `MakeitisieTests/` appear in Xcode automatically. Regenerate only after
editing `project.yml`:

```bash
brew install xcodegen
```

```bash
xcodegen generate
```

## Architecture

```
SwiftUI views ── @Observable view models ── repositories / services ── SwiftData
                                   │
                                   └── MakeitisieCore (pure Swift: rules, formats, calculations)
```

```
Makeitisie/
  App/            entry point, composition root (AppServices), tab shell
  Models/         SwiftData @Model types (schema V1)
  Persistence/    versioned schema, migration plan, container (App Group store)
  Repositories/   data access: programs, exercises, settings
  Services/       program import/export, seeding
  Features/       Workout, Programs, Progress, Nutrition, Settings (view + view model)
  DesignSystem/   theme tokens and shared components
Shared/           code shared with the widget extension (App Group id)
Packages/MakeitisieCore/  domain logic + tests, no UI or persistence imports
Config/           Info.plist and entitlements
docs/             program format, JSON Schema, examples
```

### Decisions worth knowing

- **Pure logic lives in a local Swift package (`MakeitisieCore`).** It can't import
  SwiftUI or SwiftData, so rules (rest ranges, defaults, program format, and later the
  progression engine, nutrition and cardio calculators) stay testable in milliseconds
  with `swift test`, and can be swapped or tuned without touching the UI.
- **Views never touch `ModelContext`.** View models call small `@MainActor`
  repositories and services, injected through `AppServices`. No `@Query` in views.
- **Versioned schema from day one** (`SchemaV1` + `AppMigrationPlan`), so later phases
  evolve the store with explicit migration stages.
- **Enums are stored as raw strings** with typed computed accessors. This keeps
  `#Predicate` simple and means a new enum case can never make an old store unreadable.
- **Weights are stored in kilograms**; kg/lb is a display setting. Switching units
  never rewrites history.
- **Programs and history are decoupled.** A session copies its plan into
  `SessionExercise` rows (rep and rest ranges as they were that day), and sessions keep
  the program/day *name* as a snapshot. Editing or deleting a program never changes
  past workouts. Planned set rows are `LoggedSet`s with `completedAt == nil`, so an
  in-progress workout is restored on relaunch with no extra state.
- **One exercise library**, matched by name (case, accent and spacing insensitive), so
  history follows the movement across programs and imports.
- **`isCompound` is derived from `category`**, so the two can never disagree.
- **Seeding uses the import path.** The built-in program is a `ProgramDocument` that
  goes through the same validation as user files. A stored `seedVersion` makes seeding
  run once, and a deleted default program is never re-created.
- **Nutrition targets are versioned** (`effectiveFrom`), so past days are judged
  against the targets that applied then.
- **Planned weekdays** are stored in settings (default Mon/Tue/Thu/Fri). Attendance
  needs them to mark "planned but missed" days, and gym reminders need them to fire on
  planned days.
- **A store that can't be opened shows an error screen** instead of crashing, and is
  never deleted automatically.

### Program import/export

See [docs/PROGRAM_FORMAT.md](docs/PROGRAM_FORMAT.md). Programs → Import accepts a
`.json` file or pasted text (AI chat replies included), shows a preview, and saves
only on confirmation. A program's Export menu shares a `.json` file or copies the JSON.
**Copy AI prompt** puts a description of the format on the clipboard, ready to paste
into an AI assistant along with your goals.

## Testing Phase 1

1. First launch: the Workout tab shows **Day 1 / 4 · Upper A** of *Upper/Lower 4-Day*
   with 6 exercise cards (sets × reps, rest range).
2. Workout → Programs (list icon): the program is marked **Active**. Open it to see
   all 4 days.
3. Export → **Share JSON file** → Save to Files. Then Programs → Import → **Choose a
   JSON file** → pick it → the preview shows "25 already in your library, 0 new" →
   Import. Two programs now exist.
4. Programs → Import → **Copy AI prompt**, paste into an AI chat with your goals, copy
   its whole reply, paste it into the import field (or use the Paste button) →
   **Preview** → Import.
5. Paste invalid JSON (e.g. change `"sets": 3` to `"sets": 0`) → an inline error names
   the field.
6. Swipe right on a program → **Make active**; the Workout tab switches to it.
   Swipe left → Delete → confirm.
7. Workout → Settings (gear): switch Appearance (Dark is the default) and Units; the
   increments snap to the unit's plates (2.5 kg → 5 lb).
8. Force-quit and relaunch: everything persists, and the default program is not
   re-created after you delete it.

Nothing in Phase 1 needs a real device. From Phase 3, Live Activities, the Dynamic
Island, haptics and time-sensitive notifications must be tested on an iPhone.

## Roadmap ideas (not in v1)

The architecture leaves room for these without rewrites:

- **AI coach** with your own API key in the Keychain, using a compact data snapshot
  and the program JSON format, with every change confirmed by you.
- **HealthKit (read-only)** for steps, heart rate, workouts and body weight. Body metrics
  already record their `source`, and Phases 6–8 put them behind a data-source protocol.
- **Apple Watch** set logging and timer control.
