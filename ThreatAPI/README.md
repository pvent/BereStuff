# ThreatAPI 0.0.3 (pvent)

Server threat bridge for CMaNGOS-style clients. **Original author: [insuna](https://github.com/insunaa).** This tree is a compatibility fix for **Details! Tiny Threat** and **SimpleThreat** together.

## What was wrong in 0.0.2

When the server sent `SMSG_THREAT_UPDATE` before the first `SMSG_HIGHEST_THREAT_UPDATE`, or after the tank was removed, 0.0.2 could return a **non-nil status with a nil 3rd value** (percentage). Details_TinyThreat stores that value and `table.sort` compares it with `>`, which raises a Lua error. **0.0.1 always returned a number** for the percentage (placeholder `1` until the tank row was known).

0.0.2 also changed the meaning of the 3rd return (pull-scaled %) and broke SimpleThreat’s 90/100% warnings, which need scaled threat on `UnitDetailedThreatSituation`.

## What 0.0.3 does

- **`ThreatUnitDetailedThreatSituation`** (Details only): same contract as 0.0.1 — raw tank-relative % on the 3rd return, numbers whenever status is set, no nil percentages for known threat rows.
- **`UnitDetailedThreatSituation`** (SimpleThreat): 3rd return is pull-threshold scaled %; raw stays on the 4th.
- **`UnitThreatPercentageOfLead`**: ignores `scaled` like 0.0.1 (raw % with placeholders).
- Keeps 0.0.2 message validation, full threat values (no truncation), zoning clear, native fallback when there is no server table, and `/threatapi range`.

## Install

1. Exit WoW completely.
2. Copy this `ThreatAPI` folder to `Interface/AddOns/ThreatAPI` (replace the old one).
3. Enable **Threat API Classic**. Load order: ThreatAPI before Details and SimpleThreat.
4. SimpleThreat zip in BereStuff is unchanged; only replace ThreatAPI.

## Commands

`/threatapi range auto | melee | ranged` — shared pull threshold for SimpleThreat scaling.
