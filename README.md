# CODE 0 – FiveM scripts

Custom FiveM scripts I wrote for **CODE 0**, my casual "Code Zero"-style chase-and-joke
FiveM server: a police-chase playground with extra traffic, silly callouts and a lot of
quality-of-life tweaks. This repo contains only code I wrote or meaningfully modified.
Server config, keys, third-party/paid assets (maps, car models, texture packs, EUP) are **not** included.

| Path | What it is |
|---|---|
| [`resources/knoway_robotaxi`](resources/knoway_robotaxi) | Waymo-style robotaxi service for an addon electric van (flagship) |
| [`resources/crash_restore`](resources/crash_restore) | Per-player snapshot + `/restore` after a crash |
| [`resources/radio_auto_channel`](resources/radio_auto_channel) | Auto emergency radio channel + `/radio` on top of pma-voice |
| [`patches/chat-suggestion-cycling`](patches/chat-suggestion-cycling) | Patch for the stock `chat` resource: arrow/Tab/Enter suggestion autocomplete |
| [`tools/mole_overlay_generator`](tools/mole_overlay_generator) | Python generator for solid beauty-mark face-overlay textures (DDS) |

## Highlight: KnoWay robotaxi (`knoway_robotaxi`)

Makes AI traffic feel like a real robotaxi network instead of a van that just drives around:

- **Unstealable.** Ambient robotaxis are locked for players, flagged not-hotwirable, and a thief who gets into one is ejected. Doors are only unlocked briefly for NPC riders. Player-driven copies (spawned via a menu) stay normal.
- **Invisible, silent AI driver** (no pain/ambient speech, no gestures) so it reads as autonomous.
- **Rear passengers** already seated in ~55% of ambient vans.
- **Cleanup of parked spawns:** empty, nearly-stationary ambient vans are deleted so they only ever appear driving on roads.
- **Curb pickup scenes:** periodically a van is placed at a safe curb 50–150 m from a player on a **non-highway** street (checked with node flags *and* a street-name filter), hazards on and handbrake held, while 1–2 NPC riders **walk up** to it and enter the rear seats with a real enter-vehicle task (force-seat fallback only if they get stuck).
- **Trip + drop-off:** the van drives 200–700 m to a destination with normal, light-obeying driving, stops with hazards, riders get out and walk away, then the van drives off and despawns. If nobody shows up it cancels like a missed pickup.
- Capped concurrency, cooldowns and "don't spam if 3 vans are nearby" guards keep it cheap.

```mermaid
stateDiagram-v2
    [*] --> Scheduler
    Scheduler --> FindCurb: chance roll passes\n(cooldown ok, < max scenes, player not on highway)
    FindCurb --> Scheduler: no safe non-highway curb
    FindCurb --> Waiting: spawn locked van + hidden driver\nhazards ON, handbrake
    Waiting --> Boarding: riders walk up\n(door unlocked for NPCs)
    Waiting --> Cancelled: timeout / no riders
    Boarding --> Riding: riders seated in rear\n(force-seat if stuck)
    Riding --> Arriving: drive to destination (200-700 m)\nobeying traffic lights
    Arriving --> DropOff: hazards ON, stop
    DropOff --> WalkAway: riders exit and walk off
    WalkAway --> Despawn: van wanders off, scene cleaned up
    Cancelled --> Despawn
    Despawn --> Scheduler
```

**Status:** this is the walk-in-boarding build as saved on my dev box. Later polish
(gentler pull-over at drop-off, riders closing the door and joining the sidewalk NPC
flow) was iterated live on the server and is not in this snapshot.

Natives used (client only): `CreateVehicle`, `CreatePedInsideVehicle`, `SetVehicleDoorsLocked*`,
`SetVehicleIndicatorLights`, `TaskGoToEntity`, `TaskEnterVehicle`, `TaskLeaveVehicle`,
`TaskVehicleDriveToCoordLongrange`, `TaskVehicleDriveWander`, `GetNthClosestVehicleNodeWithHeading`,
`GetVehicleNodeProperties`, `GetStreetNameAtCoord`, `SetPedIntoVehicle`, plus ped speech/animation
suppression natives. Ped and vehicle scenes are owned by the nearby client (OneSync-compatible);
there is no server code.

## Other resources

**crash_restore** – the client sends a snapshot every 30 s and on disconnect; the server validates/clamps
every field, rate-limits, expires after 2 h, keys by the player's license identifier and optionally persists
to a JSON file. `/restore` rebuilds ped appearance, weapons, position and the vehicle the player was in.
Server-authoritative validation was the main goal (never trust client-sent tables).

**radio_auto_channel** – joins radio channel 1 when you sit in an emergency-class vehicle, restores your
previous channel afterwards, adds `/radio`, and respects a manual "leave radio" while still in the car.
Needs `pma-voice` running as `pma`.

**chat-suggestion-cycling** – see its README. Diff-only; the upstream `chat` resource is by Cfx.re (MIT).

**mole_overlay_generator** – pure Python/Pillow DDS generator with a hand-rolled mip-chain writer.

## Install (resources)

1. Copy the folder(s) from `resources/` into your server's `resources/`.
2. Add `ensure knoway_robotaxi`, `ensure crash_restore`, `ensure radio_auto_channel` to `server.cfg`.
3. `knoway_robotaxi` needs an addon vehicle with spawn name `knowayest` streamed by another resource.
   `radio_auto_channel` needs `pma-voice`.
4. Do a **full server restart** (restarting a single resource is not enough on my setup when vehicle metas or dependencies are involved).

Requires a recent FXServer artifact with `lua54` and OneSync enabled.

## License

MIT for my original code (see [LICENSE](LICENSE)), © 2026 Vincent Binimelis.
The chat patch is a derivative of Cfx.re's MIT-licensed `chat` resource; only the diff is included.
