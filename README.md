# Makeitisie

A local-only iOS app for gym sessions (strength + cardio) and daily macros, built for
training in a calorie deficit. Swift 6, SwiftUI, SwiftData, iOS 17+. No account, no
backend, no network calls, no third-party dependencies.

## Status

Built in phases; each phase is a working, testable build.

| Phase | Scope | State |
|---|---|---|
| 1 | Project setup, data model, seed program, program JSON import/export, 3-tab shell | **Done** |
| 2 | Lift mode: logging, set/rest timer flow, finish summary, session restore, program editor | **Done** |
| 3 | Live Activity + Dynamic Island, notifications, App Intents buttons | Next |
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

- **⌘U** in Xcode runs both suites: `MakeitisieTests` (SwiftData services against an
  in-memory store: import/export, seeding, workouts, program editing) and
  `MakeitisieCoreTests` (domain logic).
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
  Repositories/   data access: programs, exercises, sessions, attendance, settings
  Services/       workouts + timer, program editing, import/export, seeding
  Features/       Workout (+ Session), Programs (+ Editor), Exercises, Progress,
                  Nutrition, Settings (view + view model)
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
- **Every change is one atomic save.** Services wrap each operation in
  `ModelContext.saveChanges`, which rolls everything back if any step fails, so "swap
  in this workout *and* the program" can't half-apply.

### Lift mode

- **One focused set at a time.** It shows big steppers (weight, reps), optional RIR and
  **Log set**. Rows are pre-filled from the last finished workout, so a set that went
  as planned is one tap. Logging moves focus to the next set; tap any row to edit it.
- **Weight steps on the display unit's grid** (`WeightStepper`): + on 135 lb gives
  140 lb even though kg is stored. Changing the weight while logging carries it forward
  to the next planned rows that still had the old weight.
- **Rest is measured, not just timed.** Each logged set stores `restBefore` and
  `restStatus` (under / in range / over the exercise's range). If you tap **Start set**
  the rest end and set length are exact; otherwise the set length is estimated at
  4 s per rep (15–90 s). Gaps under 10 s (several sets logged at once) or over 15 min
  (a break) aren't recorded as rest, so they can't skew later rest suggestions.
- **The rest timer is derived from stored dates**, kept in the App Group defaults
  (`WorkoutTimerStore`), so it survives the app being killed and the Live Activity can
  read it in Phase 3. It counts down to the target, then up; red before the minimum,
  green in range, orange past the maximum. **+15 s** moves the countdown, not the range.
- **Workout vs program changes.** Swap, add, remove and reorder change only the current
  workout unless you turn on the "also change the program" option. Swapped-in planned
  rows are re-filled from the new exercise's history; sets already logged keep the
  exercise they were done with.
- **Finishing** drops unlogged rows and untouched exercises, moves the program to the
  day after the one trained (so "Train another day" keeps the rotation sensible), and
  marks the day as a lift day for attendance. A workout with nothing logged can only
  be discarded.
- **Program editor.** Rename, add, reorder and delete days; add, remove, reorder and
  replace exercises; edit sets, reps, rest range and load increment. It uses the same
  limits as import, so an edited program always exports. A day's focus follows its
  exercises unless it was customised (e.g. by an imported file).

### Program import/export

See [docs/PROGRAM_FORMAT.md](docs/PROGRAM_FORMAT.md). Programs → Import accepts a
`.json` file or pasted text (AI chat replies included), shows a preview, and saves
only on confirmation. A program's Export menu shares a `.json` file or copies the JSON.
**Copy AI prompt** puts a description of the format on the clipboard, ready to paste
into an AI assistant along with your goals.

## Testing Phase 2

Start from a fresh install, or delete the app first, so the seed program is on Day 1.

1. **Start.** Workout tab → **Start workout**. Upper A opens with a running clock,
   0/18 sets, and the first set of Barbell Bench Press expanded.
2. **Log with steppers.** Tap + on Weight a few times (hold to repeat), set reps, tap
   **Log set**. You feel a success haptic, the row collapses with a green check, and
   focus jumps to set 2, which now has the same weight.
3. **Rest timer.** The bar at the bottom counts down from 3:00, red (*Recovering*)
   until 2:00, then green (*Good to go*); past 3:00 it counts up (+0:05); past 4:00 it
   turns orange. Try **+15 s** and the ✕.
4. **Measured rest.** Wait about 2:30, tap **Start set**, wait ~30 s, log set 2. The
   row shows the rest you took (≈ 2:30) in green. Log set 3 immediately: no rest is
   shown (logged too quickly to count).
5. **Edit and undo.** Tap a logged row → change reps → **Save changes**. Use the row's
   ⋯ → **Undo log**, and ⋯ → **Remove set**. **Add set** under the card adds a row.
6. **Swap.** Card ⋯ → **Swap exercise** → pick *Incline Dumbbell Press*: the card
   shows "Swapped". Repeat with **Also swap it in the program** on, then check
   Programs → the program → Upper A.
7. **Add, remove, reorder.** Toolbar ⋯ → **Add exercise** → search "curl" or create a
   new one. Card ⋯ → **Remove exercise**. Toolbar ⋯ → **Reorder exercises**.
8. **Restore.** Log a set so the rest timer runs, then force-quit the app and reopen
   it. The workout reopens with the same sets and the timer still counting correctly.
9. **Finish.** **Finish workout** → the dialog says how many unlogged sets are dropped
   → the summary shows duration, sets, reps, volume and each exercise's best set.
   **Done** returns to the Workout tab, now on **Day 2 / 4 · Lower A**.
10. **Next time.** Train Upper A again (**Train another day** → Upper A): bench rows
    are pre-filled with last time's weights and reps, and the card shows
    "Last · <date>: …".
11. **Discard.** Start a workout, toolbar ⋯ → **Discard workout**: nothing is saved
    and the program stays on the same day.
12. **Program editor.** Workout tab → **Edit program** (or a program → **Edit**):
    rename the program, add a day, drag days, open a day, add/reorder/delete
    exercises, open an exercise and change sets, reps, rest (15 s steps) and the
    increment. Deleting the last day or the program's last exercise is refused.
    Export the program afterwards: the JSON reflects your edits.

Nothing in Phase 2 needs a real device, but haptics only play on an iPhone.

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
