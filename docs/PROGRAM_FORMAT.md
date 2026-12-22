# Program format (schemaVersion 1)

Makeitisie imports and exports training programs as JSON. Programs written by hand
or designed with an AI assistant are first-class: if a file follows this format, the
app imports it.

- Machine-readable schema: [`program.schema.json`](program.schema.json) (JSON Schema 2020-12)
- Full example (the built-in program): [`examples/upper-lower-4-day.json`](examples/upper-lower-4-day.json)
- Second built-in program, vi.01: [`examples/vi-01-4-day.json`](examples/vi-01-4-day.json)
- Minimal example (optional fields omitted): [`examples/full-body-2-day-minimal.json`](examples/full-body-2-day-minimal.json)
- Source of truth in code: `Packages/MakeitisieCore/Sources/MakeitisieCore/ProgramTransfer/`

## Structure

```json
{
  "format": "makeitisie.program",
  "schemaVersion": 1,
  "name": "Upper/Lower 4-Day",
  "notes": "Optional free text.",
  "days": [
    {
      "name": "Upper A",
      "muscleGroups": ["chest", "back", "shoulders"],
      "exercises": [
        {
          "name": "Barbell Bench Press",
          "primaryMuscle": "chest",
          "equipment": "barbell",
          "category": "heavyCompound",
          "sets": 3,
          "repRange": { "min": 6, "max": 10 },
          "restSeconds": { "min": 120, "target": 180, "max": 240 },
          "loadIncrementKg": 2.5
        }
      ]
    }
  ]
}
```

### Program

| Field | Required | Rules |
|---|---|---|
| `format` | yes | Always `"makeitisie.program"`. |
| `schemaVersion` | yes | `1`. |
| `name` | yes | 1–80 characters. |
| `notes` | no | Up to 2,000 characters. |
| `days` | yes | 1–14 days, trained in this order as a rotation. At least one exercise overall. |

### Day

| Field | Required | Rules |
|---|---|---|
| `name` | yes | 1–80 characters, e.g. `"Push"`, `"Upper A"`. |
| `muscleGroups` | no | Muscle group values (below). Omitted or empty: derived from the exercises. |
| `exercises` | yes | 0–30 exercises, in order. |

### Exercise

| Field | Required | Rules |
|---|---|---|
| `name` | yes | 1–80 characters. Matched to your exercise library by name (case, accents and spacing ignored), so history carries over between programs. |
| `primaryMuscle` | yes | A muscle group value. |
| `category` | yes | `heavyCompound`, `accessoryCompound` or `isolation`. |
| `sets` | yes | 1–12 working sets. |
| `repRange` | yes | `{ "min", "max" }`, 1 ≤ min ≤ max ≤ 100. |
| `equipment` | no | Equipment value. Default `other`. |
| `restSeconds` | no | `{ "min", "target", "max" }` in seconds, 15 ≤ min ≤ target ≤ max ≤ 900. Default: by category (below). |
| `loadIncrementKg` | no | 0.25–50. Load added when progressing. Default: by category and muscle (below). |

An exercise name that appears more than once must keep the same `primaryMuscle`,
`category` and `equipment` everywhere in the file.

### Values

- **Muscle groups:** `chest`, `back`, `shoulders`, `biceps`, `triceps`, `forearms`, `quads`, `hamstrings`, `glutes`, `calves`, `core`, `fullBody`
- **Equipment:** `barbell`, `dumbbell`, `machine`, `cable`, `smithMachine`, `kettlebell`, `bodyweight`, `band`, `other`
- **Category:**
  - `heavyCompound`: squat, bench, deadlift, rows, presses
  - `accessoryCompound`: lunges, pulldowns, machine presses
  - `isolation`: curls, raises, extensions

### Defaults for omitted fields

| Category | Rest min / target / max |
|---|---|
| `heavyCompound` | 2:00 / 3:00 / 4:00 |
| `accessoryCompound` | 1:30 / 2:00 / 3:00 |
| `isolation` | 1:00 / 1:30 / 2:00 |

Load increment: **+5 kg** for compound exercises whose primary muscle is lower body
(quads, hamstrings, glutes, calves), **+2.5 kg** for everything else. These defaults
come from Settings → Training, so you can change them before importing.

Exports always write every field explicitly, with keys sorted, so an exported file is
self-contained and diffs cleanly.

## Importing

Programs → Import (↓ icon):

- **From Files:** `.json` or `.txt`.
- **Paste:** paste the JSON. Text copied from an AI chat works as is: surrounding prose,
  Markdown code fences and typographic quotes (“ ”) are cleaned up.
- **Copy AI prompt:** copies a description of this format, ready to paste into an AI
  assistant together with your goals. Paste its reply back into the import screen.

Every import shows a preview (days, exercises, resolved rest ranges and increments, new
vs. existing exercises) and saves nothing until you confirm. Errors name the exact field,
for example `days[1].exercises[0].repRange: Needs 1 ≤ min ≤ max ≤ 100 (got 12–8).`

## Versioning

`schemaVersion` changes only for breaking changes. The importer rejects files from a
newer version with a clear message, and will migrate files from older versions when a
new version ships. Adding optional fields does not change the version.
