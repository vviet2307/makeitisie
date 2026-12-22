# Makeitisie

A local-only iOS app for gym sessions (strength + cardio) and daily macros, built for
training in a calorie deficit. Swift 6, SwiftUI, SwiftData, iOS 17+. No account, no
backend, no network calls, no third-party dependencies.

**To install it on your iPhone, follow [Install on your iPhone](#install-on-your-iphone).**

## Status

Built in phases; each phase is a working, testable build.

| Phase | Scope | State |
|---|---|---|
| 1 | Project setup, data model, seed program, program JSON import/export, 3-tab shell | **Done** |
| 2 | Lift mode: logging, set/rest timer flow, finish summary, session restore, program editor | **Done** |
| 3 | Live Activity + Dynamic Island, notifications, App Intents buttons | **Done** |
| 4 | Adaptive rest ranges + Duo mode | **Done** |
| 5 | Progression engine (unit-tested, rest-aware) + hints | **Done** |
| 6 | Progress tab: attendance, streaks, exercise charts, body weight | **Done** |
| 7 | Nutrition tab: remaining macros, quick add, saved foods, target calculator | **Done** |
| 8 | Cardio mode, intervals, cardio Live Activity, nutrition link, cardio charts | **Done** |
| 9 | Polish: haptics, empty states, accessibility, light/dark check | **Done** |
| 10 | Workout history with corrections, backup and restore, gym reminders, first-run setup, typed weights | **Built and unit-tested**; go through [Testing Phase 10](#testing-phase-10) before relying on it |

## Install on your iPhone

Makeitisie isn't on the App Store. You build it from this repo with Xcode and install
it on your own iPhone. A free Apple ID is enough. It takes about 15 minutes the
first time.

### What you need

- **A Mac** with **Xcode 16 or later** (free on the Mac App Store), opened once so it
  can install its components.
- **An iPhone on iOS 17 or later**, and a USB cable for the first install.
- **An Apple ID.** A free one works; a paid Apple Developer account removes the
  7-day limit described in step 9.
- **About 10 GB of free disk space** for Xcode's build files. Builds fail with odd
  errors when the disk is full.

### 1. Download the project

With Git:

```bash
git clone https://github.com/vviet2307/makeitisie.git
```

Or, without Git, click **Code → Download ZIP** on the
[GitHub page](https://github.com/vviet2307/makeitisie) and unzip it.

### 2. Use your own identifiers

Skip this step if you are vviet2307. Everyone else needs it.

Bundle identifiers are unique across all Apple accounts. The project's
`com.vviet2307…` identifiers are already taken, so Xcode would refuse them with
"Failed Registering Bundle Identifier". Pick a prefix of your own, usually `com.`
followed by your name with no spaces. Then, in the project folder, run:

```bash
./scripts/set-bundle-prefix.sh com.yourname
```

This sets the app to `com.yourname.makeitisie`, the widget to
`com.yourname.makeitisie.widgets`, the tests to `com.yourname.makeitisie.tests`, and
the App Group to `group.com.yourname.makeitisie`. Run it again to choose another
prefix.

### 3. Open the project and sign in

1. Double-click **`Makeitisie.xcodeproj`**. The core package resolves by itself; it
   is a local folder, so nothing is downloaded.
2. In Xcode → **Settings… → Accounts**, click **+** → **Apple ID**, and sign in.

### 4. Choose your team

Click the blue **Makeitisie** project icon at the top of the left sidebar. Then, for
each of the three targets (**Makeitisie**, **MakeitisieWidgets** and
**MakeitisieTests**):

1. Select the target, then open the **Signing & Capabilities** tab.
2. Leave **Automatically manage signing** ticked.
3. Under **Team**, pick your name. With a free Apple ID it says "(Personal Team)".

On **Makeitisie** and **MakeitisieWidgets**, also check:

- **Bundle Identifier** is the app's identifier: `com.….makeitisie` on the app and
  `com.….makeitisie.widgets` on the widget. Don't type the App Group (the
  `group.…` name) here.
- Further down, **App Groups** lists `group.com.….makeitisie` with its box ticked.
  This is the only place the `group.` name goes; Xcode registers it on your account.

The Status line shows no errors once all of this is right.

### 5. Turn on Developer Mode on the iPhone

1. Connect the iPhone to the Mac with the cable and unlock it. Tap **Trust** if it
   asks whether to trust this computer.
2. On the iPhone, open **Settings → Privacy & Security → Developer Mode**, turn it on
   and let the phone restart. Confirm **Turn On** when it comes back.

If **Developer Mode** isn't listed yet, pick the iPhone in Xcode once (step 6); the
setting appears after that.

### 6. Build and run

1. In the bar at the top of Xcode, check that the scheme is **Makeitisie**.
2. In the device menu next to it, choose your iPhone.
3. Press **⌘R** (or the ▶ button).

The first build takes a few minutes. Xcode may also spend a while "preparing" the
iPhone the first time you connect it.

### 7. Trust the developer on the iPhone

The first launch is blocked with "Untrusted Developer". On the iPhone, open
**Settings → General → VPN & Device Management**, tap your Apple ID under
**Developer App**, then tap **Trust**. Open Makeitisie from the home screen.

### 8. First run

- Pick your units and training days, or restore a backup from another iPhone.
- The app asks for notification permission the first time a rest timer starts.
  Allow it to get the rest alert and the Live Activity alerts.
- Everything stays on the phone. There's no account, no network and no data
  collection.

### 9. Keeping it installed and up to date

- **With a free Apple ID the app expires after 7 days.** It then won't open, but your
  data stays. Connect the iPhone and press **⌘R** again to renew it for 7 days.
  A paid Apple Developer account extends this to a year.
- A free Apple ID can have up to 3 apps installed this way at a time.
- **To update:** run `git pull` in the project folder (or download the ZIP again), then
  press **⌘R** with the iPhone connected. Your workouts and food logs are kept.
  If you downloaded a fresh copy, run the prefix script again first (step 2).
- Deleting the app from the iPhone deletes all its data. Save a backup first:
  **Settings → Backup → Back up now**. To keep or share only a program, export it: the
  **Programs** button at the top of the Workout tab → open the program → **Export**.

### Troubleshooting

| What you see | What to do |
|---|---|
| **Failed Registering Bundle Identifier** … "is not available" | The identifier is taken. Run the prefix script (step 2) with a prefix of your own, then click **Try Again**. Also check the **Bundle Identifier** field doesn't contain the `group.…` App Group name. |
| **No profiles for '…' were found** | Follows from the error above. Fix that one, and check a **Team** is picked on every target. |
| **Communication with Apple failed** / no devices registered | Connect and unlock the iPhone, pick it in the device menu, then click **Try Again**. A free team can only sign for a device that's connected. |
| **Developer Mode disabled** | Step 5. |
| **Untrusted Developer** on the iPhone | Step 7. |
| The app opens then closes at once | Usually the App Group: on both targets, check **App Groups** lists the same `group.…` identifier with its box ticked, then run again. |
| **The maximum number of apps for free development profiles has been reached** | A free Apple ID allows 3 sideloaded apps. Delete one you installed from Xcode, then run again. |
| The app won't open after a week | The free 7-day signature expired. Connect the iPhone and press **⌘R**. |
| Build fails with "No space left on device" or similar | Free up disk space; deleting `~/Library/Developer/Xcode/DerivedData` is safe and Xcode rebuilds it. |
| The iPhone isn't in the device menu | Unlock it, tap **Trust**, try another cable or port, and wait for Xcode to finish preparing it (Window → Devices and Simulators shows the progress). |
| Xcode says the iPhone's iOS version isn't supported | Update Xcode from the Mac App Store. |

### Try it in the Simulator instead

No iPhone needed: pick any iPhone simulator in the device menu and press **⌘R**. You
still need a **Team** on the app and widget targets, because the App Group needs
signing. Live Activities, the Dynamic Island and haptics only fully work on a real
iPhone.

## Developer setup

The project is generated from [`project.yml`](project.yml) with
[XcodeGen](https://github.com/yonaskolb/XcodeGen), and the generated
`Makeitisie.xcodeproj` is committed, so you don't need XcodeGen to build. Requirements:
Xcode 16 or later (Swift 6 language mode, Swift Testing, synchronized folders),
iOS 17.0+ (iPhone).

`scripts/set-bundle-prefix.sh` changes the identifiers in `project.yml`, the Xcode
project, both `.entitlements` files in `Config/` and `Shared/AppGroup.swift`
(`AppGroup.identifier`). To change them by hand instead, edit the same places. The
widget's identifier must start with the app's (`<app id>.widgets`).

**Optional: Time Sensitive Notifications.** With this capability the rest alert
breaks through Focus modes. It isn't on by default because some Apple accounts can't
sign it. To add it: **Makeitisie** target → **Signing & Capabilities** → **+ Capability**
→ **Time Sensitive Notifications** (or add
`com.apple.developer.usernotifications.time-sensitive: true` under the app's
`entitlements` → `properties` in `project.yml` and regenerate). If signing then fails,
remove it again; alerts still arrive as normal notifications.

What's configured:

| Item | Value | Why |
|---|---|---|
| Deployment target | iOS 17.0 | SwiftData, `@Observable`, `sensoryFeedback` |
| Swift | 6.0, complete concurrency checking | Required stack |
| Capability | App Groups `group.com.vviet2307.makeitisie` (app and widget extension) | The SwiftData store and the rest timer state live in the shared container |
| Info.plist | `Config/Makeitisie-Info.plist` | Display name, portrait only, launch screen, `ITSAppUsesNonExemptEncryption = NO`, `NSSupportsLiveActivities = YES` |
| Widget extension | `MakeitisieWidgets` (`com.vviet2307.makeitisie.widgets`), `Config/MakeitisieWidgets-Info.plist` | The rest timer Live Activity (Lock Screen + Dynamic Island) |
| Not needed | Push Notifications, Background Modes | Live Activities count down with `Text(timerInterval:)` and change only when you act; notifications are local |

### Tests

- **⌘U** in Xcode runs both suites: `MakeitisieTests` (SwiftData services against an
  in-memory store: import/export, seeding, workouts and their timer, program editing,
  Duo mode, rest suggestions, progression pre-fill, hints, records, the deload
  banner, attendance marks, weigh-ins, exercise history, food logging, saved foods,
  targets, the protein reminder's inputs, the Nutrition screens' view models, cardio
  sessions (one at a time, finishing, past sessions, deleting, start options, the
  nutrition link, the deficit check, the HIIT guard), the Cardio screens' view
  models, correcting and deleting finished workouts, a backup restored onto a second
  store, gym reminders, who sees the first-run setup, and the design system's rules: which haptic each event plays, when layouts
  switch for accessibility text sizes, rest notes and chart axis ranges) and
  `MakeitisieCoreTests`
  (domain logic, including what the Live Activity and the rest alerts show, rest advice
  and suggestions, the progression engine, personal records, the strength trend, the
  attendance calendar and streaks, exercise progress, the body-weight trend, the macro
  budget, the target calculator, food entry rules, protein reminder timing, cardio
  calorie estimates, heart-rate zones, interval schedules and cues, the cardio Live
  Activity state, weekly cardio stats, the HIIT guard, the backup file format and its
  validation, gym reminder timing, typed weights and forgotten workouts). Tests never
  start Live Activities or notifications.
- The core package also runs without a simulator:
  `cd Packages/MakeitisieCore && swift test`.

### Regenerating the project

Source folders are Xcode 16 *synchronized folders*: files you add to `Makeitisie/`,
`MakeitisieWidgets/`, `Shared/` or `MakeitisieTests/` appear in Xcode automatically
(`Shared/` belongs to both the app and the widget extension). Regenerate only after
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
  Repositories/   data access: programs, exercises, sessions, partners, attendance,
                  body weight, nutrition, cardio, settings
  Services/       workouts + Duo mode + timer, Live Activity + rest alerts, rest
                  suggestions, progression, progress, nutrition + protein reminder,
                  cardio + its Live Activity and interval cues, program editing,
                  import/export, workout history, backup + restore, gym
                  reminders, first-run state, seeding
  Features/       Welcome, Workout (+ Session, Duo), Cardio, Programs (+ Editor),
                  Exercises, Progress, History, Nutrition, Settings (view + view
                  model)
  DesignSystem/   theme tokens, shared components, haptics, motion, adaptive
                  layout, error alerts (+ a preview catalog)
MakeitisieWidgets/ the rest timer and cardio Live Activities (Lock Screen + Dynamic
                  Island)
Shared/           compiled into app and extension: App Group id, Live Activity
                  attributes, the Skip rest / +15 s intents, the privacy manifest
Packages/MakeitisieCore/  domain logic + tests, no UI or persistence imports
Config/           Info.plist and entitlements
docs/             program format, JSON Schema, examples
promo/            the guide video and the scripts that render it
```

### Decisions worth knowing

- **Pure logic lives in a local Swift package (`MakeitisieCore`).** It can't import
  SwiftUI or SwiftData, so rules (rest ranges, defaults, program format, the
  progression engine, the nutrition and cardio calculators) stay testable in milliseconds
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
- **Seeding uses the import path.** The built-in programs (*Upper/Lower 4-Day* and
  *vi.01*) are `ProgramDocument`s that go through the same validation as user files. A
  stored `seedVersion` adds each one once, also to existing installs. A deleted program
  is never re-created, and an update never changes which program is active.
- **Nutrition targets are versioned** (`effectiveFrom`), so past days are judged
  against the targets that applied then.
- **Planned weekdays** are stored in settings (default Mon/Tue/Thu/Fri, editable under
  Settings → Training → Planned days). Attendance needs them to mark "planned but
  missed" days, and gym reminders need them to fire on planned days.
- **A store that can't be opened shows an error screen** instead of crashing, and is
  never deleted automatically.
- **Every change is one atomic save.** Services wrap each operation in
  `ModelContext.saveChanges`, which rolls everything back if any step fails, so "swap
  in this workout *and* the program" can't half-apply.

### Lift mode

- **One focused set at a time.** It shows big steppers (weight, reps), optional RIR and
  **Log set**. Your rows are pre-filled from the progression suggestion (see
  Progression), so a set that goes as planned is one tap. Logging moves focus to the next set; tap any row to edit it.
- **Weight steps on the display unit's grid** (`WeightStepper`): + on 135 lb gives
  140 lb even though kg is stored. Changing the weight while logging carries it forward
  to the next planned rows that still had the old weight.
- **Rest is measured, not just timed.** Each logged set stores `restBefore` and
  `restStatus` (under / in range / over the exercise's range). If you tap **Start set**
  the rest end and set length are exact; otherwise the set length is estimated at
  4 s per rep (15–90 s). Gaps under 10 s (several sets logged at once) or over 15 min
  (a break) aren't recorded as rest, so they can't skew later rest suggestions.
- **The rest timer is derived from stored dates**, kept in the App Group defaults
  (`WorkoutTimerStore`), so it survives the app being killed. It counts down to the
  target, then up; red before the minimum, green in range, orange past the maximum.
  **+15 s** and **−15 s** move the countdown, not the range. Reaching the target plays
  a haptic and the rest alert's sound.
- **Workout vs program changes.** Swap, add, remove and reorder change only the current
  workout unless you turn on the "also change the program" option. Swapped-in planned
  rows are re-filled from the new exercise's history; sets already logged keep the
  exercise they were done with.
- **Finishing** drops unlogged rows and untouched exercises, moves the program to the
  day after the one trained (so "Train another day" keeps the rotation sensible), and
  marks the day as a lift day for attendance. A workout with nothing logged can only
  be discarded.
- **Forgot to finish?** When the last set is at least 30 minutes old, Finish also
  offers to end the workout at that set, so idle hours don't count as training.
- **Tap the weight to type it**, in kg or lb, with a comma or a point.
- **Program editor.** Rename, add, reorder and delete days; add, remove, reorder and
  replace exercises; edit sets, reps, rest range and load increment. It uses the same
  limits as import, so an edited program always exports. A day's focus follows its
  exercises unless it was customised (e.g. by an imported file).

### Cardio mode

- **Workout → Cardio** (the segment is remembered). Starting takes two taps: a type,
  then **Start** in a sheet already filled from your last session of that type.
  **Start <type> again** does it in one. Types: incline walk, outdoor walk, bike,
  stair climber, rower, elliptical, run, intervals (HIIT) and other.
- **Only one session runs at a time**, lift or cardio: starting either while the
  other runs is refused with a message, and the cardio screen says a lift workout is
  in progress. An unfinished session reopens when the app relaunches.
- **Live screen.** A big elapsed clock, or for intervals the phase (**Work** in
  orange with a flame, **Rest** in green), its countdown, the round and what comes
  next. A haptic marks each change (heavy for work, light for rest). Speed, incline
  or level can be changed mid-session with steppers (saved after a short pause). The
  screen stays awake. **End session** opens the finish sheet; **Discard** (… menu) asks
  first. There is no pause: the finish sheet fixes the time instead.
- **Intervals.** Work 5 s–10 min, rest 0–10 min (5 s steps), 1–30 rounds. Phases are
  computed from the start time, so they never drift and survive the app being
  suspended. While the phone is locked, a time-sensitive notification announces each
  change ("Work · round 2 of 8"), then **Intervals done**.
- **Live Activity.** The Lock Screen and Dynamic Island show the type and elapsed
  time, or the phase with its countdown. It's display-only and ends when the session
  does.
- **Finish sheet** (also **Log a past session**): duration ±1 min or ±10 min
  (1 min–6 h, which also fixes a forgotten stop), then optional distance (km or mi,
  following your weight unit), average heart rate (with its zone once your age is
  known), effort (RPE 1–10) and machine settings. Any of them can be left out.
- **Calories** are estimated as MET × body weight × hours: walking and running with a
  known speed use the ACSM treadmill equations (speed and incline); everything else
  uses typical values for the type at the effort given by RPE, else heart rate, else
  moderate. The sheet says which method was used, which body weight (your latest
  weigh-in, or 80 kg until you log one) and that estimates are often off by 20–40 %.
- **HIIT guard.** From the 3rd interval session in 7 days while you're in a calorie
  deficit, a note suggests swapping one for Zone 2. It never blocks starting.
- **Attendance.** A finished session marks the day as a cardio day (lift + cardio
  with a workout). Deleting a day's last cardio session (touch and hold it under
  **Recent**) takes the mark back.
- **Weekly goal**: 150 min by default, Settings → Cardio. No schema change: Phase 8
  uses the `CardioSession` and `CardioIntervalPlan` models defined in Phase 1.

### Rest timer outside the app

- **One source of truth.** Every timer change, from the workout screen or a Lock Screen
  button, goes through `WorkoutTimerStore`. `RestTimerCoordinator` mirrors each change
  on the Live Activity and the rest notification, so they can't drift apart.
- **The Live Activity is drawn from dates.** `Text(timerInterval:)` and
  `ProgressView(timerInterval:)` tick without updates; the app updates the activity only
  when something changes (+15 s, Skip rest, a new rest, an edit to the next set). Its
  content goes *stale* at the rest target, which is when iOS redraws it green with
  "Rest over" and a count-up, with no app running.
- **What it shows** comes from `RestActivityState` in the core package (tested): the
  next exercise and set ("Set 2 of 3 · 80 kg × 8"), the countdown, a bar with the rest
  range's green zone and the target, and whether +15 s is still allowed. The icon is a
  pause sign while resting and a dumbbell during a set, which shows "Set in progress"
  counting up, without buttons.
- **Buttons run in the app.** *Skip rest* and *+15 s* are `LiveActivityIntent`s: iOS
  runs them in the app's process, launching it in the background if it was closed, and
  the app waits for the Live Activity and notification updates before returning.
  *Skip rest* only acts during a rest, so an outdated button can't start a set.
- **Lifetime.** A Live Activity starts with each new rest logged in the app, follows
  the rest into the set, and ends when the timer closes or the workout ends. A rest you
  swipe away on the Lock Screen stays away. At launch, leftovers from a previous run
  are closed or brought up to date.
- **Rest alerts.** One local notification at the rest target ("Time for your next set ·
  Bench Press · Set 2 of 3 · 80 kg × 8"), rescheduled on +15 s and removed when the
  set starts or the timer closes, plus a gentle nudge at the range maximum (see
  Adaptive rest). While the app is open the target alert only plays its sound, with
  no banner, since the timer is on screen. Permission is asked the first time a rest
  starts; Settings → **Rest alerts** turns both off, and links to iOS Settings if
  notifications are blocked.

### Adaptive rest

- **Advice under the countdown** (`RestAdvice`, tested): green "Good to go" inside the
  range; orange "Rest is long, start your next set" past the maximum, with a light
  warning haptic. Nothing ever blocks a set.
- **Short rest on a compound.** Tapping **Start set** before the range minimum on a
  compound lift shows "Short rest, expect fewer reps" for a few seconds, with a warning
  haptic. The set starts anyway; its `restStatus` is recorded as *under*, which the
  progression engine uses to tell a rest-caused miss from a strength failure.
- **Long-rest nudge outside the app.** A second notification fires at the range
  maximum ("Rest is long · Start your next set: …") when the maximum is later than the
  countdown target. While the app is open it stays silent: the timer already says it.
- **Learned targets** (`RestTargetSuggestion`, tested). After a workout, each program
  exercise with at least 3 sessions of history is checked. Per session, the median of
  the rests *between* its sets (the rest before its first set includes moving stations,
  so it is left out); then the median over the last 5 sessions. A suggestion appears
  only when that differs from the target by 15 s or more **and** at least three
  quarters of those sessions sit 15 s or more on the same side. The value is rounded to
  15 s and kept inside the exercise's range: "You usually rest 3:20 on Squat. Set
  target to 3:15?" in the finish summary, with **Set 3:15** and **Dismiss**.
- **Never silent.** Accepting changes the program slot's target (the range stays).
  Dismissing remembers that exact suggestion (exercise, current target, suggested
  value), so it returns only if your habit moves to a different value or the target
  changes. Dismissals live in `UserDefaults` rather than SwiftData: they are small
  preferences, and keeping them out of the model avoids a schema migration.
- **Finish summary** shows "Rested in range: 83 % · 10 of 12 sets", counting your sets
  that had a measured rest.

### Duo mode

- **Turn it on** from the workout's **⋯** menu → **Train with a partner**: pick a
  partner or add one (a name only). **Save Alex's progress** links their sets to their
  own profile; you can change it later by swiping the partner in the list.
- **Their rows sit next to yours**, in purple, with their own weight and reps (same
  steppers, same one-tap logging). They are pre-filled from the partner's own history
  when they keep one, otherwise from your planned rows. Your weight changes carry over
  only to your rows, theirs only to theirs.
- **Turns.** The bar above the timer shows whose turn it is (**You** / **Alex**, with
  their set clock) and one big **Swap** button. Logging your set starts your rest *and*
  their set at the same moment, and moves focus to their row; logging theirs hands the
  turn back and focuses your next set. Your rest is therefore their set plus the
  hand-over, measured for real from your last log to your next set.
- **Sync.** If they finish before your minimum rest, the timer says "Wait 0:40 more".
  If they are still lifting past your maximum, it says "Alex, time to wrap up your set",
  and outside the app the long-rest notification becomes "Alex, time to wrap up". Both
  cases are logged: your next set's `restBefore` / `restStatus`, and each partner set's
  completion time, which the summary turns into "Alex finished early: once · ran long:
  twice" (`DuoSyncTally`).
- **Your numbers stay yours.** Partner sets never feed your pre-fill, rest data,
  summary totals, rest suggestions or progression; tests cover this.
- **Lock Screen.** In Duo mode the Live Activity header says whose turn it is, and the
  second line reads "Alex's set · 0:42" while they lift, or "Your rest · 1:15 / 2:00"
  on your turn.
- **Turning it off** (**⋯** → **Train alone**) deletes the partner's planned rows and
  keeps the sets they logged. Adding a set in Duo mode adds one for each of you;
  removing one of yours also removes their matching planned row.

### Progression

Double progression, rest-aware, for training in a calorie deficit
(`ProgressionEngine`, pure and tested). It reads your working sets of the exercise
from your last finished workouts (warm-ups and partner sets never count) and returns
a suggestion, a one-line reason and the rows to pre-fill. The first matching rule wins:

| Last workout | Tag | Next workout |
|---|---|---|
| A set under the range minimum after a normal rest, in this **and** the previous workout | ⬇️ Drop to 55 kg | −10%, rounded to the load increment and at least one increment lighter; reps reset to the bottom |
| The same, but only once | ➡️ Same weight, aim for more reps | Same weight, +1 rep per set |
| A set missed its rep target right after a rest under the minimum | ⏱️ Rest longer next set | Same weight and targets; the miss never counts toward a drop |
| Every planned set at the top of the range, RIR ≥ 1 or not logged | ⬆️ Increase to 62.5 kg | Each set + the load increment; reps reset to the bottom |
| The top on fewer sets than planned, or at RIR 0 | ➡️ Same weight, finish every set / own these reps | Same weight, top of the range |
| Anything else inside the range | ➡️ Same weight, aim for more reps | Same weight, +1 rep per set (capped at the top) |

- **Rounding drops to what the plates allow** is a deliberate change from the spec's
  example: −10% of 60 kg is 54 kg, which 2.5 kg steps can't load, so the suggestion
  is 55 kg (54 kg with a 1 kg increment).
- **Short-rest workouts.** A workout whose every set followed a short rest says nothing
  about strength: it neither counts as a miss nor breaks a run of misses. If the sets
  with normal rest all reached the minimum, the run resets.
- **Unloaded exercises** (0 kg) never get load changes: the top of the range says "Add
  weight or a harder variation"; two misses say "Try an easier variation".
- **On the card**, a small tag under "Last …". Tap it for the reason and a **Why?**
  link to a short explainer (also in the workout's **⋯** menu). During a workout, a set
  that misses its target right after a short rest switches the tag to "⏱️ Rest longer
  next set" until the next set is logged.
- **Pre-fill.** Your rows start with the suggestion's weight and target reps; without
  history (or a valid plan) they fall back to last time's sets, or empty at the bottom
  of the range. Partner rows always repeat the partner's own last workout.
- **Finish summary.** "PRs hit" with the list (heaviest weight; most reps at that
  weight or heavier; best e1RM by Epley), measured against all earlier finished
  workouts, so an exercise's first workout sets the baseline. "Increase next time"
  lists the exercises the engine would load heavier, counting this workout.
- **Deload week.** When the best e1RM fell in each of the last 3 workouts (dips under
  0.5% are noise) on more than half of the lifts trained in the last 28 days (at least
  3 of them), the Workout tab suggests a lighter week and mentions fatigue or too steep
  a deficit. **Dismiss** hides it until your next finished workout (stored in
  `UserDefaults`, no schema change).

### Progress tab

- **Attendance calendar**, one month at a time, weeks starting on your locale's first
  weekday. The arrows go back to the first month with a mark or with tracking, never
  past the current month. Icons: dumbbell = lift, runner = cardio, heart bolt = both,
  moon = rest or skipped, red ✕ = missed, small ring = planned. Today is outlined.
- **"Missed" is derived, never stored**: a planned weekday in the past with no
  training and no rest mark. Days before the app's first launch are never missed, and
  today stays pending until it ends. Changing your planned days re-reads every day.
- **Marking.** Tap any day up to today: **Went: lift / cardio / lift + cardio**,
  **Rest or skipped**, or **Clear mark**. A day with a logged workout stays a gym day:
  it can't become a rest day or be cleared, and the only option is **Also did
  cardio**. Future days can't be tapped.
- **Streak** counts gym days in a row; only a missed planned day breaks it (rest days
  and unplanned days are skipped, and today never breaks it). **Best** is the longest
  run ever. **This week** is gym days against your weekly target.
- **Exercises**: every exercise with a finished workout, most recent first, with the
  latest best e1RM (or the most reps in a set for bodyweight work). The detail screen
  charts **e1RM**, **Top set** (line) and **Volume** (bars) per workout, or **Reps**
  for exercises logged at 0 kg; touch and drag for a read-out. Below: best e1RM,
  average rest between sets and the share of rests inside the range (the rest before a
  workout's first set is left out: it includes moving stations), then every workout
  with its sets and PR badges. Only your own finished working sets count.
- **Body weight**: latest, 7-day average, change of the average since the first
  weigh-in, and weekly rate (least-squares slope over the last 4 weeks; needs a week of
  weigh-ins). The detail chart (1M / 3M / 6M / All) shows daily weigh-ins as grey dots
  under the 7-day average in blue, with the full list below (swipe to delete).
  **Log weight** uses steppers, never the keyboard: ±0.1 kg / ±0.2 lb (hold to
  repeat) and ±1 kg / ±2 lb, pre-filled with the last weigh-in, with a date up to
  today. One weigh-in per day: logging a day again replaces it. Valid range 20–400 kg.
- Charts need two points; with one, the value shows with a "log one more" note.
  Single-series charts use one blue (its own lighter step in dark mode); the
  two-series body-weight chart has a legend.
- Weigh-ins go through a `BodyWeightSource` protocol, so a HealthKit source can
  replace manual entry later without touching the screens. No schema change: Phase 6
  reads the existing `AttendanceDay`, `BodyWeightEntry` and workout records.
- **Cardio** card: this week's minutes against the weekly goal and the 12-week
  average. It opens three charts over the last 12 weeks: **minutes per week** (bars,
  with the goal as a dashed line), **distance per week** and **average heart rate**
  per session. Touch a chart to read a week or a session.

### Workout history

- **Progress → Workouts** shows the last three finished workouts; **See all** lists
  every one by month.
- **Tap a set to correct it** (weight, reps, RIR), swipe to delete it, add notes, or
  delete the workout. Records, charts, the pre-fill and progression are computed from
  the stored sets, so one correction fixes them all.
- **Deleting a workout** also clears its lift day, unless another workout is on that
  day. The program keeps its place in the rotation. A workout's last set can't be
  deleted on its own.
- Screens hold `WorkoutRecord` values, not SwiftData models: reading a deleted model
  crashes, a value can't.

### Backup and restore

- **Settings → Backup → Back up now** saves one JSON file with everything: workouts,
  cardio, food, weigh-ins, attendance, programs, exercises, partners, targets and
  settings. The app has no server, so without a backup, deleting the app deletes your
  history. The file is read back before it is saved.
- **The file is not encrypted** and holds health data. Keep it somewhere private.
- **Restore** checks the whole file first, shows its date and contents, and asks before
  replacing everything. It is one atomic save, so it applies completely or not at all,
  and it is refused during a workout or cardio session. An unfinished session is never
  part of a backup.
- The tabs leave the screen during a restore (`RestoreCoordinator`) and are rebuilt
  from the restored data.
- **Format:** `BackupDocument` in the core package, with a version number. Add optional
  fields for additions; raise `currentVersion` and convert older files in
  `BackupCodec` for anything else. Files from a newer app version are refused with a
  message to update.

### Gym reminders and first launch

- **Gym reminder** (Settings, off by default, 17:00): "Gym day", on planned days only,
  and not once you trained or marked the day as rest. The next two weeks are
  rescheduled whenever the app opens or closes, so they stop after two weeks without
  opening it.
- **First launch** asks for units, planned days and the reminder, or restores a
  backup. It is skipped for anyone who already trained with the app.

### Privacy

- `Shared/PrivacyInfo.xcprivacy` is the App Store privacy manifest for the app and the
  widget: no tracking, no collected data, and `UserDefaults` as the only API that needs
  a stated reason. Update it if you add such an API or a network call.

### Nutrition tab

- **One day at a time.** The arrows reach back to your first launch (or your first
  entry), never past today; tap the date to jump back to today. It moves on to the new
  day by itself when the app comes back after midnight.
- **What's left.** A ring for calories (**1,240 kcal left**, or **120 kcal over** in
  orange with a warning icon) and bars for protein (**85 g protein to go**, then
  **Protein goal hit** with a green check) and fat (**22 g fat left** / **5 g fat
  over**). Calories and fat are caps; protein is a minimum to reach. Without targets,
  a **Set your targets** row takes their place and the day's totals still show.
- **My foods.** Foods you save appear as chips, last used first: **one tap adds it**
  to the day on screen (two taps from launch), with a 4-second **Undo**. Touch and
  hold a chip to remove it from the list; entries already logged keep their values.
  Re-adding copies the values, so editing a saved food never changes past entries.
- **Add food** (quick add) uses the number pad: calories, protein and fat (a dot or a
  comma for decimals), an optional name, and **Save to My foods** once there is a
  name. Saving a name you already have updates that food instead of adding a second
  one (names match ignoring case, accents and spacing). Limits: 0–5,000 kcal and
  0–500 g per entry. Protein and fat worth clearly more calories than typed get a
  hint, never a block (labels round). Food for an earlier day is logged at midday.
- **Logged** lists the day's entries with their time; swipe to delete.
- **Targets** (target icon): **Manual** steppers (±50 kcal, ±5 g, hold to repeat) or
  the **Calculator**: Mifflin-St Jeor BMR × activity level − a deficit (250–1,000 kcal,
  default 500), protein 1.6–2.4 g per kg (default 2.0), fat 20–35 % of calories with a
  floor of 0.6 g per kg. From BMI 30, set a goal weight and base protein on it: per kg
  of body weight would ask for an unrealistic amount. It warns under 1,500 kcal (men) or
  1,200 kcal (women), when fat was raised to its floor and when protein and fat alone
  exceed the calories. Body weight starts from your latest weigh-in; height, age and
  sex are kept in your profile.
- **Targets are versioned.** New targets apply from today; earlier days keep the ones
  they had, so past days still read correctly. Changing targets twice in a day keeps
  the last.
- **Protein reminder** (Settings → Nutrition, off by default, 20:00): "You still need
  X g protein today." It is rescheduled after every food or target change and when the
  app opens, so the number is current; nothing is sent once you hit the target or
  without targets. Tomorrow's reminder is queued with the full target in case the app
  isn't opened before then. Turning it on asks for notification permission once.
- **Cardio** row: the day's estimated cardio calories, kept apart from the target.
  Settings → Cardio → **Add back to calorie target** (0 / 50 / 100 %, default 0 %)
  adds that share to the day's calories ("incl. +160 cardio" under the ring); protein
  never changes. Burn estimates are often off by 20–40 %, so 0–50 % is safer when
  cutting.
- No schema change: Phase 7 uses the `FoodEntry`, `SavedFood` and `NutritionTargets`
  models defined in Phase 1.

### Program import/export

See [docs/PROGRAM_FORMAT.md](docs/PROGRAM_FORMAT.md). Programs → Import accepts a
`.json` file or pasted text (AI chat replies included), shows a preview, and saves
only on confirmation. A program's Export menu shares a `.json` file or copies the JSON.
**Copy AI prompt** puts a description of the format on the clipboard, ready to paste
into an AI assistant along with your goals.

### The vi.01 program

A 4-day Upper/Lower rotation (`Vi01Program`), added next to the default program. To
train it: Workout → Programs → swipe right on **vi.01** → **Make active**. The same
program as a file: [docs/examples/vi-01-4-day.json](docs/examples/vi-01-4-day.json).

| Upper A | Lower A | Upper B | Lower B |
|---|---|---|---|
| Flat Dumbbell Press 3 × 6–10 | Hack Squat 3 × 6–10 | Incline Dumbbell Press 3 × 8–12 | Leg Press 3 × 10–15 |
| Chest-Supported Row (Close Grip) 3 × 8–12 | Romanian Deadlift 3 × 6–10 | Lat Pulldown 3 × 8–12 | Seated Leg Curl 3 × 10–15 |
| Lat Pulldown 3 × 8–12 | Seated Leg Curl 3 × 10–15 | Chest-Supported Row (Wide Grip) 3 × 8–12 | Leg Extension 3 × 12–15 |
| Pec Fly 2 × 10–15 | Leg Extension 3 × 12–15 | Pec Fly 2 × 10–15 | Standing Calf Raise 3 × 10–15 |
| Lateral Raise 3 × 12–15 | Standing Calf Raise 3 × 10–15 | Lateral Raise 3 × 12–15 | |
| Overhead Triceps Extension 3 × 10–15 | | Triceps Pushdown 3 × 10–15 | |
| Single-Arm Preacher Curl 3 × 8–12 | | Hammer Curl 3 × 10–15 | |

Weekly direct sets: back 12, quads 12, chest 10, hamstrings 9, and 6 each for side
delts, triceps, biceps and calves. Counting presses and rows as half a set for the arms
adds 3 for triceps and 6 for biceps.

Why it looks like this (checked December 2026, mostly from abstracts; many of the
exercise comparisons are small, short studies):

- **About 10–12 weekly sets for the big muscles.** More sets give more growth with
  diminishing returns, and indirect sets count for about half
  ([Pelland et al. 2025](https://link.springer.com/article/10.1007/s40279-025-02344-w)).
  In a deficit the evidence for higher volume is mixed: a
  [2022 review](https://pmc.ncbi.nlm.nih.gov/articles/PMC9012799/) leans towards 10 or
  more sets but calls the data limited.
- **Each muscle twice a week** mainly keeps sessions short. Frequency clearly helps
  strength; its effect on size may be negligible (Pelland et al.).
- **1–2 reps in reserve.** Growth improves closer to failure, while strength gains are
  similar across a wide range
  ([Robinson et al. 2024](https://link.springer.com/article/10.1007/s40279-024-02069-2)). Leaving a rep also
  lets the progression engine add weight.
- **Overhead extensions as well as pushdowns.** Overhead work grew the whole triceps more
  (+19.9% vs +13.9%, [Maeo et al. 2022](https://pubmed.ncbi.nlm.nih.gov/35819335/)).
- **Leg curls and Romanian deadlifts next to hack squat and leg press.** Ten weeks of
  squats didn't grow the hamstrings or the rectus femoris
  ([Kubo et al. 2019](https://link.springer.com/article/10.1007/s00421-019-04181-y)), so
  leg extensions are in too. Seated curls beat lying ones (+14% vs +9%,
  [Maeo et al. 2021](https://pubmed.ncbi.nlm.nih.gov/33009197/)).
- **Both rows.** In an EMG study the narrow grip worked the lats more and the wide grip
  the trapezius more
  ([Padovan et al. 2025](https://jhk.termedia.pl/High-Density-Surface-Electromyography-Excitation-of-Prime-Movers-in-the-Narrow-vs,209550,0,2.html)).
- **Flat and incline presses.** Incline added more thickness at one upper-chest site,
  with similar strength gains
  ([Chaves et al. 2020](https://pmc.ncbi.nlm.nih.gov/articles/PMC7449336)).
- **Preacher curls** favoured growth near the elbow in
  [one trial](https://pubmed.ncbi.nlm.nih.gov/39809454/); other trials found no regional
  difference. Training one arm at a time grows muscle about as well as both together
  ([2025 meta-analysis](https://pubmed.ncbi.nlm.nih.gov/39794667/)).
- **Lateral raises** cover the side delts; dumbbells and cables work equally well
  ([Larsen et al. 2025](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC12277279/)).

### Design system

- **Colours.** `Theme.Palette` names each state (rest in range, over, PR, partner,
  error, …) and maps it to one of six hues. Each hue has a darker light-mode shade, so
  text passes 4.5:1 contrast on white, grouped backgrounds and its own tinted tag, and
  the vivid shade in dark mode. The accent is dark red: #8B0000 (RGB 139, 0, 0) for text
  and icons in light mode and #FF4D4D in dark mode, where the deep red is too dim on
  black. Filled buttons use `AccentFill`, #8B0000 in both modes with white text.
  Increase Contrast darkens them to #6E0000 and lightens dark-mode text to #FF7A7A. Status is never colour alone: rest rows say
  **short** / **long**, tags carry an icon or a word.
- **Buttons.** `.primary` (filled, 56 pt) for the one main action, `.secondary` for
  the rest, `.compactPrimary` / `.compactSecondary` (44 pt) inside lists and empty
  states. Set logging and start/stop are 56 pt.
- **Haptics** (`Haptic`): one rulebook — **success** for something saved or reached
  (set logged, rest in range, records), **selection** for steppers and pickers,
  **delete** for removals, **warning** for rest going over, **error** whenever an
  error alert appears, and strong/soft cues for interval phases. Views use
  `.haptic(_:trigger:)`; nothing calls `sensoryFeedback` directly.
- **Motion.** `withMotion`, `.motionAnimation` and `.slideTransition` drop movement
  when Reduce Motion is on (fades stay); button press scaling is skipped too.
- **Text size.** `Layout` decides one rule for accessibility text sizes: rows
  (`AdaptiveStack`) stack vertically, grids (`AdaptiveGrid`) drop to one column,
  line limits are lifted and steppers put their buttons under the value.
- **Empty and error states** always offer the fix: `LoadFailedView` has **Try again**,
  an empty program list offers **Import program**, a program with no days links to
  **Open programs**, an empty exercise library offers **New exercise**.
- **Charts** describe themselves to VoiceOver (`DateChartDescriptor`): title, summary,
  axes with units, and each series, so Audio Graphs work.
- `DesignSystemPreviews.swift` shows every component in dark, light and the largest
  text size in Xcode's canvas.

## Testing Phase 10

All of this works in the simulator.

1. **First launch.** Delete the app and run it again. The welcome screen appears once.
   Pick units and days, tap **Start training**; Settings shows the same choices.
2. **Type a weight.** Start a workout and tap the weight. Type `82,5` or `82.5`,
   then log the set: the next planned rows take the weight too. An empty field changes
   nothing.
3. **Correct a workout.** Finish the workout. In **Progress → Workouts**, open it, tap a
   set, change the weight and save. The volume, the exercise's chart and the next
   workout's pre-fill follow.
4. **Delete.** Swipe a set away, then delete the workout. The day is no longer marked in
   the calendar.
5. **Back up and restore.** Settings → Backup → **Back up now**, save to Files. Log
   something new, then **Restore a backup** with that file. The confirmation shows its
   date and contents; afterwards the new entry is gone and all tabs work.
6. **Wrong file.** Restore any other `.json` file: a message says it isn't a backup and
   nothing changes.
7. **Gym reminder.** Turn it on for today, two minutes ahead, and leave the app. The
   notification names the next workout.
8. **Forgotten workout.** Log a set, wait 30 minutes, then tap Finish: it offers to end
   at the last set.
9. **Largest text and VoiceOver** on the new screens, as in Phase 9.

## Testing Phase 9

Haptics need a real iPhone; everything else works in the simulator. In the simulator,
**Features → Toggle Appearance** switches light/dark, and Xcode's **Environment
Overrides** (the button in the debug bar) sets text size, Increase Contrast and Reduce
Motion without leaving the app. On a phone these live in Settings → Accessibility.

1. **Light and dark.** Go through each tab in both modes: every coloured word (rest
   status, **kcal over**, progression tags, partner names, errors) is readable on its
   background, and filled buttons have readable labels. Repeat with **Increase
   Contrast** on: the accent gets darker in light mode and lighter in dark mode.
2. **Largest text.** Set the largest accessibility size. Then check:
   - **Workout:** the header stacks; set rows and exercise cards wrap, nothing is cut off.
   - **Rest bar:** −15 s, +15 s and ✕ sit on one row, **Start set** on its own row.
   - **Steppers:** the value sits above full-width − and + buttons.
   - **Progress:** stat tiles and the attendance numbers are one per row.
   - **Nutrition:** the ring grows with the text and the macro bars sit under it.
   - **Cardio:** the type grid becomes one column.
3. **Reduce Motion.** Turn it on, then log a set, open the rest bar, switch Nutrition
   days and finish a workout: things fade instead of sliding, and buttons don't shrink
   when pressed.
4. **VoiceOver charts.** Turn on VoiceOver, open Progress → an exercise chart (or body
   weight, or Cardio), focus the chart, then swipe up or down to **Audio Graph** and
   double-tap. Play the graph; **Chart Details** reads the title, the summary and both
   axes with units.
5. **Haptics.** Each removal taps the delete haptic:
   - swipe-delete a food;
   - remove a set or an exercise mid-workout;
   - delete a program, a day, a weigh-in or a cardio session;
   - discard a workout or a cardio session.

   Steppers tick. Error alerts are hard to trigger on purpose in a local-only app; when
   one appears it plays the error haptic (the rule is unit-tested in
   `DesignSystemTests`).
6. **Empty states.** Try each of these:
   - **Programs:** delete every program. Workout shows **No active program** with
     **Choose a program**; Programs offers **Import program**.
   - **Program editor:** a program with no days, and a new day, each say what to add.
   - **Nutrition:** an empty day says how to add the first food.
   - **Body weight:** with no weigh-ins it says how to log one.
7. **Previews.** Open `Makeitisie/DesignSystem/DesignSystemPreviews.swift` in Xcode:
   the canvas shows **Dark**, **Light** and **Largest text**.

The app icon (a dumbbell on dark) has been in the asset catalog since Phase 1.

## Testing Phase 8

The haptics, the Live Activity and the locked-phone cues need a real iPhone; the rest
works in the simulator.

1. **Start in two taps.** Workout → **Cardio** → **Incline walk**: the sheet shows
   speed 5.0 km/h and incline 10 %. **Start**: the live screen opens with the clock
   running and the screen stays on. Change incline with the steppers.
2. **Only one at a time.** Go back: the card says **Cardio in progress** with
   **Resume**. Switch to **Lift** and tap **Start workout**: "A cardio session is in
   progress."
3. **Finish.** Resume → **End session**. Set the duration with −/+ (hold to repeat, or
   ±10 min), add distance (it starts from speed × time), heart rate and RPE: the
   **≈ kcal** estimate updates and says it came from speed and incline. **Save
   session**: back on Cardio the session is under **Recent**, and **Start Incline walk
   again** shows your last settings.
4. **Relaunch.** Start a session, force-quit the app and open it again: the live
   screen reopens with the clock still right.
5. **Intervals.** **Intervals (HIIT)** → set work 20 s, rest 10 s, 3 rounds → Start.
   Watch the phase card switch between **Work** and **Rest** with a haptic each time.
   Lock the phone: notifications announce each change, and the Lock Screen shows the
   phase countdown. After the last round: **Intervals done**.
6. **Discard.** Start any type → … → **Discard session** → confirm: nothing is saved.
7. **Past session.** **Log a past session** → pick **Run**, set the start time to this
   morning, 30 min, add distance → **Save session**.
8. **Nutrition.** Nutrition shows **Cardio ≈ X kcal burned**, not added to the target.
   Settings → Cardio → **Add back to calorie target** → **50 %**: the ring's total grows
   by half the burn ("incl. +X cardio"); protein stays the same.
9. **Attendance.** Progress shows a runner on today. Touch and hold the session under
   Cardio → **Recent** → **Delete**: the mark goes (unless another session or a
   workout is logged that day).
10. **Charts.** Progress → **Cardio**: weekly minutes with the dashed goal, weekly
    distance and heart rate per session (log two sessions with heart rate). Touch a
    bar to read its week.
11. **HIIT guard.** With calculator targets (a deficit), log two interval sessions in
    the past week, then tap **Intervals (HIIT)**: the sheet suggests swapping one for
    Zone 2, and **Start** still works.
12. **Miles.** Settings → Units → **lb**: speed shows mph and distance mi.

## Testing Phase 7

All of this works in the simulator except the reminder's delivery, which needs
notifications allowed (the simulator shows them too).

1. **No targets yet.** Nutrition shows **Today**, a **Set your targets** row and
   "Nothing logged today yet."
2. **Calculator.** Tap **Set your targets** (or the target icon): **Calculator** is
   selected. Body weight shows 80.0 kg, or your latest weigh-in from Progress. Change
   sex, height, age, activity and the deficit: **Suggested targets** update as you
   tap. Raise the deficit to 1,000 kcal: with the defaults this lands under 1,500 kcal
   and a warning appears (1,200 kcal for women). Tap **Use these targets**.
3. **Goal weight.** Set body weight to 120 kg and height to 175 cm: a BMI note appears.
   Turn on **Goal weight**: protein switches to **Goal weight** and drops.
4. **Manual.** Targets → **Manual**: step calories by 50 and grams by 5 (hold to
   repeat), **Save targets**. Push protein and fat past the calories to see the warning.
5. **Quick add.** **Add food** → calories `320`, protein `30`, fat `12,5`, name
   `Chicken wrap`, **Save to My foods** on → **Add**. The ring and bars update with
   a success haptic: **kcal left**, **g protein to go**, **g fat left**.
6. **Typos.** Quick add with calories `100` and protein `40`: a hint says it's worth a
   second look, and **Add** still works. Type `3a0`: **Add** turns off with a message.
7. **One tap.** **Chicken wrap** now sits under **My foods**. Tap it: it's added with
   an **Undo** toast; tap **Undo** to take it back. Log `Chicken wrap` again in quick
   add with other numbers: the chip updates rather than duplicating.
8. **Over and goal hit.** Add food until protein passes its target (**Protein goal
   hit**, green check) and calories pass theirs (**kcal over**, orange with an icon).
9. **Delete.** Swipe an entry → **Delete**. Touch and hold a chip → **Remove from My
   foods**: earlier entries keep their values.
10. **Earlier days.** Tap the left arrow: **Yesterday**. Add food there (it's logged at
    12:00) and tap the title to get back to today. The right arrow stops at today.
11. **Targets history.** Change targets today: yesterday keeps the old ones.
12. **Protein reminder.** Settings (gear) → Nutrition → **Protein reminder** on
    (allow notifications) and set the time a minute or two ahead while still short of
    protein: "You still need X g protein today." Log enough protein before the time:
    no reminder. With notifications denied, the section offers **Allow notifications
    in iOS Settings**.

## Testing Phase 6

All of this works in the simulator.

1. **Planned days.** Progress → gear → Training → **Planned days**: Mon, Tue, Thu and
   Fri are on (in your locale's week order). Tap a day to toggle it.
2. **Fresh calendar.** Progress shows this month. Days before your first launch are
   dimmed (not tracked, never missed), today is outlined, and planned days ahead show
   a small ring. **Exercises** asks you to finish a workout; **Body weight** has no
   weigh-ins yet.
3. **A workout makes a gym day.** Finish any workout, open Progress: today shows the
   dumbbell, **Streak 1 day**, **This week 1 / 4**.
4. **Logged days stay gym days.** Tap today: the dialog says it has a logged workout
   and offers only **Also did cardio**. Tap it: the icon changes to lift + cardio.
5. **Manual marks.** Tap an earlier day (one before your first launch works too: the
   left arrow then reaches its month) → **Went: lift**. Tap it again → **Rest or
   skipped** (moon), then **Clear mark**. Days after today don't respond.
6. **Missed days and streaks.** Missed days appear from the day after your first
   launch: a planned day that passes without training or a rest mark turns red ✕ and
   resets the streak; marking it as rest joins the runs again. To check without
   waiting, run `ProgressTests` and `AttendanceStatsTests` (⌘U), or on an iPhone move
   the date forward in iOS Settings → General → Date & Time.
7. **Exercise charts.** After one Bench Press workout, Progress → Exercises → Barbell
   Bench Press shows the value and "Log another workout to see a trend". After a
   second one: an e1RM line, **Top set** and **Volume** (bars); drag across the chart
   for a read-out. History shows each workout with **Weight PR** / **e1RM PR** badges
   when it beat everything before, plus average rest and **Rested in range**.
8. **Bodyweight exercises.** Log an exercise at 0 kg twice: its screen charts
   **Reps** only and the list shows "12 reps" instead of an e1RM.
9. **Log weight.** Body weight → **Log weight**: the stepper starts at 80.0 kg (later:
   your last weigh-in); tap or hold ±, or jump ±1 kg, then **Save** (two taps from the
   tab). Log today again with another value: the list keeps one entry for today.
10. **Trend.** Log weigh-ins on earlier dates (date picker) across more than a week:
    the card shows the 7-day average, change and **Weekly rate**; the detail chart
    shows grey dots under the blue average line with a legend. Switch 1M / 3M / 6M /
    All, and swipe an entry to delete it.
11. **Pounds.** Settings → Units → lb: body weight shows pounds and steps by 0.2 lb
    (±2 lb jumps); strength charts and badges switch too.
12. **Light and dark.** Settings → Appearance: the chart blue switches to its own
    step for each mode, and the calendar colours stay readable.

## Testing Phase 5

All of this works in the simulator. Bench Press on Upper A is 3 × 6–10 with a
2:00–4:00 rest; tip from Phase 4: shorten its rest range in the program editor to
test faster.

1. **First workout = baseline.** Start Upper A, log Bench Press 60 kg × 10, 10, 10.
   Finish:
   the summary shows **PRs hit 0** and, under **Increase next time**, "Barbell Bench
   Press → 62.5 kg". Tap **Why?** for the explainer.
2. **Increase.** Start Upper A again (Workout → **Train another day** → Upper A). Bench
   Press rows are 62.5 kg × 6 and the card shows **⬆️ Increase to 62.5 kg**; tap it for
   "Every set reached 10 reps with reps in reserve…".
3. **Personal records.** Log 62.5 kg × 8, 8, 7 and finish: the summary lists
   **Heaviest weight · 62.5 kg × 8** and **Best e1RM**, and Increase next time is empty.
4. **Same weight, more reps.** Next Upper A: the tag is **➡️ Same weight, aim for more
   reps** and the targets are one rep higher than last time (9, 9, 8).
5. **Live short-rest hint.** Log the first set, wait about 20 seconds (gaps under 10 s
   don't count as rest), tap **Start set** on the next one (you'll see "Short rest,
   expect fewer reps") and log fewer reps than the target. The tag switches to **⏱️ Rest longer next set**; tap it for "Missed reps
   after a short rest. Rest longer next set." Log the next set after a normal rest and
   it switches back.
6. **No drop for short rests.** Finish that workout. The next Upper A shows **⏱️ Rest
   longer next set** with the same weight, not a drop.
7. **Drop.** In two Upper A workouts in a row, log Bench Press under 6 reps after
   normal rests. After the first, the tag is ➡️; after the second, **⬇️ Drop to 57.5
   kg** (−10% of 62.5 kg, rounded to 2.5 kg) and the rows are pre-filled with it.
8. **Fewer sets or RIR 0.** Log only one set at the top of the range: next time says
   **Same weight, finish every set**. Log every set at the top with RIR 0: **Same
   weight, own these reps**.
9. **Duo.** In a Duo workout, Alex's sets (even at the top of the range) never change
   your tag or pre-fill, and Alex's rows still repeat Alex's last workout.
10. **Deload banner.** Hard to reach by hand (four declining workouts on three lifts
    within 28 days); `ProgressionServiceTests.deloadWeek` covers it. If you do reach
    it, **Dismiss** hides it until the next finished workout.
11. **Pounds.** Settings → Units → lb: tags and the summary show pounds (62.5 kg →
    137.79 lb).

## Testing Phase 4

All of this works in the simulator; haptics need an iPhone.

1. **Rest advice.** Log a set and wait: the timer turns green with **Good to go**
   inside the range, then orange with "Rest is long, start your next set" past the
   maximum (on Bench Press, 4:00). Tip: open Programs → the program → Bench Press and set
   the rest range to 0:15–0:30 to test faster.
2. **Long-rest notification.** Log a set, go to the Home Screen and wait past the
   range maximum: after "Time for your next set" at the target, a second notification
   "Rest is long" arrives at the maximum. With the app open, neither shows a banner.
3. **Short rest.** Log a Bench Press set, then tap **Start set** right away: "Short
   rest, expect fewer reps" appears at the top for 3 s and the set starts anyway. Do the
   same on an isolation exercise (e.g. Dumbbell Curl): no warning. After logging, the
   row shows the rest in red.
4. **Rested in range.** Finish a workout with several sets: the summary shows
   **Rested in range** as a percentage and a count.
5. **Rest suggestion.** Do 3 workouts of the same day resting about 3:20 between Bench
   Press sets (tap **Start set** at 3:20; to go faster, set the range to 0:15–1:00 with
   a 0:30 target and rest 0:50 instead). After the third, the summary offers
   "You usually rest … Set target to …?". **Dismiss** it: it doesn't come back after
   the next workout. Then change the target in the program editor: it can come back.
   **Accept** another one: the program editor shows the new target, inside the range.
6. **Duo on.** Start a workout → **⋯** → **Train with a partner** → type "Alex", keep
   **Save Alex's progress** on → **Add and train together**. Purple "Alex" rows appear
   next to yours, and the turn bar shows **You** with **Swap to Alex**.
7. **Hand-over.** Log your set: the bar switches to **Alex** with a running clock, the
   focus jumps to Alex's row, and your rest timer starts at the same moment. Change
   Alex's weight and log: the turn comes back to you and focus moves to your next set.
8. **Wait.** Do step 7 quickly (Alex logs within a few seconds): the timer says "Wait
   m:ss more" until your minimum rest.
9. **Nudge.** Log your set and let Alex's set run past your maximum: the timer says
   "Alex, time to wrap up your set"; with the app in the background the notification
   reads "Alex, time to wrap up".
10. **Lock Screen.** Lock the phone during step 7: the Live Activity says **ALEX'S
    TURN** and "Alex's set · 0:12". After Alex logs, it says **YOUR TURN** and "Your
    rest · 1:15 / 3:00".
11. **Swap.** Tap the big **Swap** button: the turn changes without logging anything.
12. **Separate numbers.** Finish: the totals count only your sets, and the **Duo**
    section shows how often Alex finished early or ran long. Start the same day again
    and turn on Duo with Alex: Alex's rows are pre-filled from Alex's last workout, and
    yours from yours.
13. **Duo off.** **⋯** → **Train alone**: Alex's planned rows disappear, logged ones
    stay. Relaunch the app mid-workout in Duo mode: rows, turn and clocks come back.

## Testing Phase 3

A simulator shows most of this (pick an iPhone 15 or later for the Dynamic Island;
**⌘L** locks it). Use a real iPhone for the final check: see the list at the end.

1. **Permission.** Start a workout and log the first set. iOS asks once to allow
   notifications: tap **Allow**.
2. **Lock Screen.** Lock the phone during the rest. The Live Activity shows **REST**
   with a pause icon, the next exercise, "Set 2 of 3 · <weight> × <reps>", the
   countdown, a filling bar with the green "good to go" zone under it and a tick at the
   target, **+15 s** and **Skip rest**.
3. **+15 s.** Tap it on the Lock Screen: the countdown gains 15 s. Unlock: the
   in-app timer shows the same time.
4. **Rest over.** Let the countdown reach 0:00. The notification "Time for your next
   set" arrives, and the Live Activity turns green: **REST OVER**, counting up (+0:05),
   with **Start set**.
5. **Skip rest.** Log another set, lock, tap **Skip rest**. The Live Activity switches to
   **SET IN PROGRESS** with a dumbbell, counting up, and no rest notification arrives.
   Unlock and log the set: its row shows the exact rest.
6. **Dynamic Island.** Go to the Home Screen during a rest: the island shows a pause
   icon and the countdown. Touch and hold it to expand: exercise, set, range bar and
   both buttons.
7. **Edits follow.** During a rest, add a set to the current exercise or swap the next
   one: the Lock Screen shows the new set count or exercise name. Switching Settings →
   Units mid-rest changes the weight shown.
8. **App closed.** During a rest, force-quit the app, then tap **+15 s** on the Lock
   Screen. It still works (iOS starts the app in the background). Reopen: the workout
   and timer match.
9. **Ending.** The in-app ✕, **Finish workout** and **Discard workout** each remove the
   Live Activity and cancel the pending notification.
10. **In the app.** Stay on the workout screen through a rest: at the target you feel a
    haptic and hear the alert sound (no banner). **−15 s** shortens the countdown.
11. **Settings.** Workout → Settings → **Rest timer** → turn **Rest alerts** off: rests
    show on the Lock Screen but no notification or sound fires. If you denied
    permission in step 1, Settings shows **Allow notifications in iOS Settings**.

**Needs a real iPhone:** the Dynamic Island on actual hardware (iPhone 14 Pro or
later), haptics, Focus modes (with the optional Time Sensitive capability the alert
breaks through Focus), and the Lock Screen buttons after the app has been closed for a
while. If no Live Activity appears, check iOS Settings → Makeitisie → **Live
Activities** is on.

## Testing Phase 2

Start from a fresh install, or delete the app first, so the seed program is on Day 1.

1. **Start.** Workout tab → **Start workout**. Upper A opens with a running clock,
   0/18 sets, and the first set of Barbell Bench Press expanded.
2. **Log with steppers.** Tap + on Weight a few times (hold to repeat), set reps, tap
   **Log set**. You feel a success haptic, the row collapses with a green check, and
   focus jumps to set 2, which now has the same weight.
3. **Rest timer.** The bar at the bottom counts down from 3:00, red (*Recovering*)
   until 2:00, then green (*Good to go*); past 3:00 it counts up (+0:05); past 4:00 it
   turns orange. Try **+15 s**, **−15 s** and the ✕.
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
   Import. Three programs now exist (*vi.01* is built in, too).
4. Programs → Import → **Copy AI prompt**, paste into an AI chat with your goals, copy
   its whole reply, paste it into the import field (or use the Paste button) →
   **Preview** → Import.
5. Paste invalid JSON (e.g. change `"sets": 3` to `"sets": 0`) → an inline error names
   the field.
6. Swipe right on a program → **Make active**; the Workout tab switches to it.
   Swipe left → Delete → confirm.
7. Workout → Settings (gear): switch Appearance (Dark is the default) and Units; the
   increments snap to the unit's plates (2.5 kg → 5 lb).
8. Force-quit and relaunch: everything persists, and the built-in programs are not
   re-created after you delete them.

Nothing in Phase 1 needs a real device.

## Roadmap ideas (not in v1)

The architecture leaves room for these without rewrites:

- **AI coach** with your own API key in the Keychain, using a compact data snapshot
  and the program JSON format, with every change confirmed by you.
- **HealthKit (read-only)** for steps, heart rate, workouts and body weight. Body metrics
  already record their `source`, and Phases 6–8 put them behind a data-source protocol.
- **Apple Watch** set logging and timer control.
