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
  - **Strict Anomaly-Only Glow**: Only confirmed anomalies are highlighted (`NearSound` ambient/pen-click sounds never auto-glow unless confirmed by a real anomaly signature).
  - **Decompiled-Module Detectors (67 Lobby `Anomalies.*` modules + `AnomalyUtil`)**:
    - `ACT_ANIM_TO_CODEX`: Detects all 12 `Act_*` Animation IDs (`Act_LongNeck`, `Act_Folded`, `Act_ArmBend`, `Act_HeadTurnL`/`R`, `Act_Lunge`, `Act_Stand`, `Act_Stretch`, `Act_FaintL`/`R`, `Act_LeanR`/`L`) while whitelisting all 27 normal `Idle_*` IDs.
    - Direct rig/prop signatures: `CupFlip`, `NoReflection`, `ReflectFace`, `ReflectLook`, `ReflectAnim`, `SipForever`, `YearHat.Year >= 2028`, `NoWatch`, `BackPlate`, `FaceShell`, `BagHand`, `FrostFX`, `WrapArm`/`WrapHand`, `GlowEye`, `AfterglowShell`, `Third*`, `WideMouth`, `WhisperMouth`, `Breath.BreathFX`, `Whisper`, `ReflectFaceDecal`, `Flash`, `ScaryFace`, `TallFace`, `BagBreath`, `HeadphoneHorror`, `PageSet`/`Turning`/`Turned`, `LiveFeed`, `Phone.Screen` Decal, `Cocoa` bubbles/`BaseC0`, `Snowman` `EyeGlow`/Head rotation, and exact `Weld.C0` orientation checks (`UpsideCall`, `BackwardPhone`, `UpsidePaper`, `UpsideCoffee`, `ReversedPen`).
    - `checkLimbStretch`: Compares `RArmLo`/`LArmLo` and `RLegLo`/`LLegLo` `.Size.Y` delta (`> 0.25`) for `LongLimbs`, `LongArm`, `DeepBag`, and `HandsStretch`.
    - `analyzePassengerGroup` & `LatchedRigAnomalies`: Tracks `Translucent`, `Head.Mesh.Scale` (`TallHead`/`BalloonHead`), `Backwards`, `Hover`, per-rig `RigBaselines` (`Motor6D.C0` delta with `Watch` joint exemption, `DarkPose`, `Pale`, `FloatBook`, `PenSpin`, `BreathingBag`, `Teleport`, `Stutter`, `StandDark`), and latches confirmed alerts until `Idle == "Dead"` or destroyed.
  - **In-Game Event & Runtime Sensors (`PlaceId: 108355946845857`)**:
    - `CollectionService` `"CandleFlame"` (`Red == true`) -> `Ev_Candlelight` (highlights the passenger holding the red flame).
    - `CollectionService` `"FrostPole"` (`Frost == true`) -> `FrostTouch` (`Pole` Frost).
    - `Coffee` / `Cocoa` (`Boiling == true`) -> `BoilingCup`; passenger `NoFaceMirror` attribute -> `Mirror`.
    - `Chaser` (`Ev_Run`) & `Crawler` (`Ev_Empty`) non-dead models in `workspace.Runs`.
    - `Remotes.Parasite.OnClientEvent` (`"Hop"` / `"Die"` / `"Off"`) tracks the live `Ev_Parasite` host in real time; `Remotes.Scanner.OnClientEvent` (`"Result", "Detected"`) latches server-confirmed scans; `Remotes.EventFX`, `Remotes.RunEvent`, and `Remotes.Hint` log events & discoveries; `Remotes.WagonReset` clears stale latches between cars.
    - `Runs.Notebook` (`NameWrite` -> `NameNotebook`), `CollectionService` `"LiveFeed"` / `"NearSound"` (kept silent & unlit by default), and ambient `Workspace.NightmareDust` ignored to prevent false positives.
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
