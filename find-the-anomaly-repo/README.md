# Find The Anomaly — Codex, Live Sensor & Telemetry Suite

Single-file Luau tool built from verified client structures (`workspace.Runs`, `CollectionService` tags, `ReplicatedStorage.Remotes.Hint`, and the 83-entry anomaly index).

## Quick Usage (GitHub Raw)

Run directly via `loadstring`:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Kurumitokis/miraya/refs/heads/main/find-the-anomaly-repo/Main.lua"))()
```

Or run with the loading overlay via [Loader.lua](Loader.lua):

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Kurumitokis/miraya/refs/heads/main/find-the-anomaly-repo/Loader.lua"))()
```

## Features

- **83-Entry Anomaly Codex (`ANOMALY_DB`)**:
  - Searchable by `Name`, `Id`, `Clue`, or `Tip`.
  - Filterable by category (`Distorted Limb` (19), `Illogical Motion` (17), `Supernatural` (31), `Event` (16)).
  - Automatically marks anomalies `[FOUND]` when discovered during the current session.
- **Live Runtime Sensors (`workspace.Runs` & `CollectionService`)**:
  - **Strict Anomaly-Only Glow**: Only confirmed anomalies are highlighted (`NearSound` ambient/pen-click sounds never auto-glow unless the object or parent model carries a confirmed anomaly indicator).
  - `Runs.Notebook` (`NameWrite` attribute) -> flags `NameNotebook` (*Familiar Handwriting*).
  - `CollectionService` tag `"LiveFeed"` -> flags phone screens showing live camera feeds (`LiveFeed`).
  - `CollectionService` tag `"NearSound"` -> kept silent & unlit by default (optional `NearSound: LIST` toggle in Monitor for audio inspection without glow).
  - Explicit `Anomaly` / `IsAnomaly` / `AnomalyId` attributes and exact Codex tags on non-player `Model`s inside `workspace.Runs`.
  - `Workspace.NightmareDust` (`ParticleEmitter`) -> alerts Nightmare mode and highlights the nearest passenger if localized (`<= 4` studs).
  - **Passenger Rig & Visual Outlier Scanner** (scoped to `workspace.Runs`, calibrated with `ReplicatedStorage.Preload.Passenger.Passenger`): compares passengers in the active car to detect `Translucent`, `ThirdArm`, `LongArm` / `LongLimbs`, `TallHead`, `BalloonHead`, `LongNeck`, `HeadTurn`, `CeilingBend`, `Backwards`, `Hover`, and `Motor6D` `C0`/`Transform` pose outliers.
  - **Safe UI Mounting & Debug**: tries `gethui` -> `CoreGui` -> `PlayerGui` cleanly without stalling; includes `Dump Runs` in Telemetry & Tools (`FTA_RunsDebug.txt` or F9 Console).
  - Live camera distance (`m`) and toggleable `Highlight` + `BillboardGui` markers.
- **Passive Hint Telemetry (`ReplicatedStorage.Remotes.Hint`)**:
  - Listens to `Hint.OnClientEvent` without interfering with game listeners.
  - Parses discovery hits (`+coins`), missed reload hints, and wrong-passenger messages.
  - Exports session stats, active signals, and logs to `FTA_Telemetry.json` (when `writefile` is available).
- **Idempotent Lifecycle**:
  - Re-executing automatically cleans up the previous GUI, highlights, and event connections.
  - Toggle UI visibility with `RightShift` or `getgenv().FTA_Hub.ToggleUI()`.

## Runtime API (`getgenv().FTA_Hub`)

| Method | Description |
| :--- | :--- |
| `FTA_Hub.ToggleUI()` | Show/hide the interface (default key: `RightShift`). |
| `FTA_Hub.Rescan()` | Re-scan `workspace.Runs` and `CollectionService` tags. |
| `FTA_Hub.ClearHighlights()` | Remove all active `Highlight` and `BillboardGui` markers. |
| `FTA_Hub.LookupAnomaly(query)` | Look up an entry from the 83-item Codex by `Id`, `Name`, or partial match. |
| `FTA_Hub.GetStats()` | Return current session hits, misses, coins parsed, and signal counts. |
| `FTA_Hub.ExportJSON()` | Write telemetry snapshot to `FTA_Telemetry.json` (requires `writefile`). |
| `FTA_Hub.ReplayLocalHint(preset)` | Local-only `Hint.OnClientEvent` test (`"Hit"`, `"Miss"`, `"Wrong"`). |
| `FTA_Hub.Unload()` | Disconnect all listeners, remove markers, and destroy the GUI. |

## Repository Structure

```text
.
├── Loader.lua    # Lightweight loader with progress UI & error reporting
├── Main.lua      # Self-contained Luau script (Codex + Sensors + UI + Telemetry)
├── README.md     # Documentation and loadstring usage
└── .gitignore    # Ignores exported telemetry JSON and OS artifacts
```
