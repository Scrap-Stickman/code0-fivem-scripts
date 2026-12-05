# crash_restore

Keeps one snapshot per player (keyed by their `license:` identifier) and puts it
back with `/restore` after a game crash or reconnect.

- Client sends a snapshot every 30 s (`INTERVAL_MS`) and once more on disconnect.
- Snapshot covers: ped model, position/heading, clothing components and props, head blend,
  face features, overlays, hair, eye colour, weapons + attachments, selected weapon,
  radio, and the vehicle the player was in (model, colours, mods, extras, neon, plate).
- Server **validates and clamps every field** (types, ranges, finite numbers, list sizes)
  before storing, rate-limits saves, expires snapshots after 2 hours, and has a grace window after join.
- Latest snapshots are persisted to `snapshots.json` (inside the resource folder, git-ignored)
  so a server restart does not lose them.

Install: drop into `resources/`, `ensure crash_restore`, full server restart.
