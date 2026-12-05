# knoway_robotaxi

Client script that turns an addon electric van (spawn name `knowayest`) into a
Waymo-style robotaxi service on a FiveM server. The vehicle model itself is
third-party and **not** included; stream it from another resource.

See the top-level README for the behaviour overview and state-machine diagram.

Tunables live in the `SERVICE` table near the top of `client.lua`
(spawn chance, distances, cooldowns, timeouts, trip length, deceleration).
