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

Makes AI traffic feel like a real robotaxi network instead of a van that just drives around.
This is the live server build: a van already in traffic can be "booked", or a fresh one
joins out of sight and drives like normal traffic before it picks anyone up. Scenes are
not spawned on the curb next to the player.

- **Unstealable.** Ambient and service robotaxis are locked for players, flagged not-hotwirable, and a thief who tries to get in is ejected. During the board/exit window doors are unlocked for NPCs only; the local player stays barred. A decorator (`knoway_svc`) tells other clients when that window is open. Player-driven copies (spawned via a menu) stay normal.
- **Invisible, silent AI driver** (no pain/ambient speech, no gestures) so it reads as autonomous.
- **Rear passengers** already seated in ~55% of ambient vans.
- **Cleanup of parked spawns:** empty, nearly-stationary ambient vans are deleted so they only ever appear driving on roads.
- **Gentle hazard pull-over.** Hazards come on first and stay on for a moment, then the van glides to a **city curb with a sidewalk** 30–80 m ahead (node flags *and* a street-name highway filter). Cruise speed is bled off at about 2.5 m/s² — no hard `SetVehicleForwardSpeed(0)` stop and no `TaskVehiclePark`. If the next curb is a highway or has no sidewalk, it keeps driving and tries again.
- **Walk-in boarding, no teleport.** 1–2 riders spawn along the sidewalk and use `TaskEnterVehicle` only (they open the rear door and climb in). Anyone who cannot board walks back to the sidewalk; nobody is warped into a seat.
- **Doors close before it leaves.** After riders are seated the script waits for their own close-door animation, then shuts any door that is still open. The van signals left, waits a beat, and merges back into traffic.
- **Trip + drop-off.** The van drives 300–1100 m with normal, light-obeying driving. Near the destination it repeats the same hazards-first gentle pull-over, comes to a full stop, then riders exit normally, close the door, walk onto the sidewalk on the curb side (`TaskFollowNavMeshToCoord` + `GetSafeCoordForPed`) and wander off as regular pedestrians (`TaskWanderStandard`, then handed back to the game). The van locks again and drives away.
- Capped concurrency, cooldowns and a streamed-van cap keep it cheap.

```mermaid
stateDiagram-v2
    [*] --> Scheduler
    Scheduler --> BookAmbient: book a van already in traffic
    Scheduler --> FreshJoin: spawn out of sight and wander first
    BookAmbient --> DropOff: already has riders
    BookAmbient --> Pickup
    FreshJoin --> Pickup
    Pickup --> Signal: hazards ON first
    Signal --> GentlePullOver: glide to a city curb\n(never a highway; needs a sidewalk)
    GentlePullOver --> Boarding: riders walk from the sidewalk\nTaskEnterVehicle only, no warp
    Boarding --> Missed: no-shows walk back to the sidewalk
    Missed --> Merge: left blinker, back into traffic
    Boarding --> Merge: wait for doors to close, left blinker
    Merge --> Trip: 300-1100 m, obey lights
    Trip --> DropOff: hazards first, gentle pull-over, full stop
    DropOff --> WalkAway: exit, close the door,\nsidewalk navmesh, wander as a pedestrian
    WalkAway --> Merge
    DropOff --> Pickup: sometimes book another pickup after a drop
    Merge --> Scheduler: scene released
```

Natives used (client only): `CreateVehicle`, `CreatePedInsideVehicle`, `SetVehicleDoorsLocked*`,
`SetVehicleIndicatorLights`, `SetVehicleDoorShut`, `TaskEnterVehicle`, `TaskLeaveVehicle`,
`TaskVehicleDriveToCoord`, `TaskVehicleDriveToCoordLongrange`, `TaskVehicleDriveWander`,
`SetDriveTaskCruiseSpeed`, `GetNthClosestVehicleNodeWithHeading`, `GetVehicleNodeProperties`,
`GetStreetNameAtCoord`, `GetRoadBoundaryUsingHeading`, `GetSafeCoordForPed`,
`TaskFollowNavMeshToCoord`, `TaskWanderStandard`, `DecorSetInt` / `DecorGetInt`, plus ped
speech/animation suppression natives. Ped and vehicle scenes are owned by the nearby client
(OneSync-compatible); there is no server code.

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
