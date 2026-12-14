# Agent guide

This project is a multiplayer-first 3D physics combat sandbox in Godot 4.8, GDScript, and Jolt Physics. It is developed mostly by coding agents, often two at once. Prefer small changes that can be hosted and joined quickly.

## Goals for changes

- Shortest path from a mechanical change to a live multiplayer check.
- Modular files, text assets (`.tscn`, `.tres`, scripts), minimal dependencies.
- Scenes and the arena are generated in code. Keep `scenes/main.tscn` as a thin bootstrap.
- Primitive visuals only: built-in meshes and flat colors. No art pipeline.
- Each player is a human model holding a lightsaber. First person hides the local body and name label, and shows two hands with the lightsaber in the right hand. The first-person blade points where the player is looking. Holding left click swings the blade with mouse movement, and releasing left click snaps it back to screen center quickly. Sword aim offsets and look pitch are sent with input and replicated in snapshots. Right click throws the held sword and pulls nearby loose objects toward the player. Right click again pulls back the last thrown object with a strong pull that accelerates. A thrown blade stays lit for 10 seconds. Loose crates near spawn are the nearby objects. Thrown swords and crate transforms are replicated in the world snapshot.
- The arena is a floating space station in a black void, with two large tilted rings, boxy rim modules, thin spokes, and rust-red accents. The station is four times its earlier size. A spherical death border of radius 900 respawns a player who leaves it.
- Do not add progression, matchmaking, inventory, cosmetics, or production UI unless asked.

## Architecture

Boot flow:

1. `scripts/boot/main.gd` reads CLI flags or shows the lobby.
2. `scripts/arena/arena_builder.gd` builds the same greybox world on every peer.
3. `scripts/net/net_session.gd` hosts or joins over ENet and owns spawn, input, and snapshots.
4. `scripts/player/player.gd` is the RigidBody3D player. The server simulates it. Clients display snapshots.

Movement uses RigidBody3D so momentum and grappling can add forces and impulses to `linear_velocity`. Tunables live in `config/default_movement.tres` (`MovementConfig`). Grapple tunables live in `config/default_grapple.tres` (`GrappleConfig`).

`PlayerMotor.simulate()` is the movement step. It does not read the keyboard or send RPCs. Client prediction should call this same function, then reconcile using snapshot `seq` (last processed input). Do not fork a second movement implementation for prediction.

Movement input adds acceleration along the requested direction. Moving against current momentum first cancels that speed, then builds speed the other way. This applies on the ground, in the air, during a swing, and after a web release. With no input, `air_drag` reduces horizontal speed, except right after a web release, where that speed is held until landing. On the ground, speed above `move_speed` decays by `ground_overspeed_friction` instead of snapping to walk speed.

Web swinging is owned by `scripts/player/grapple_controller.gd`. The server decides attach, swing, and release from the `grapple` input and aim (`yaw`, `pitch`). Attach hits arena geometry except the floor. The aim ray is a hitscan limited by `max_range`, which the F1 menu can change. The local camera shows a small crosshair at the aim point. The web stays taut, with no elastic stretch, and the player swings as a pendulum: tangential speed is kept, outward motion is removed, and gravity carries the arc. `player.gd` applies that constraint in `_integrate_forces`. Holding the web pulls along the line to the attach point, so a diagonal shot travels diagonally, and an overhead attach lifts the player. Movement input pumps the swing along the tangent. Release keeps the swing tangent. Air acceleration can still change that velocity, and the carried horizontal speed stays until the player lands. Snapshots carry `grapple_active`, `grapple_anchor`, and `grapple_length` so other players see the web and swing. `scripts/player/grapple_harness.gd` drives the headless grapple and momentum checks. Do not put grapple numbers in the motor.

## Networking requirements

- Direct IP over ENet. Default port 7777. Host and client bind `0.0.0.0` so Tailscale IPv4 addresses can connect.
- Server authoritative. Clients send input only. Never accept client transforms as truth.
- The server simulates. Clients receive replicated state and display it.
- RPCs stay on `NetSession` at `/root/Main/NetSession`. The path must match on every peer.
- Spawn a joining player only after that client sends `client_ready`, then send existing players to the new peer.
- On leave, the server despawns the player and tells remaining peers.
- New actions belong in the input packet and are simulated on the server.
- Keep `seq` on inputs and snapshots so prediction can be added without rewriting movement.
- Host is peer 1 and is also a player.
- A client join keeps the lobby visible until `connected_to_server`. If the host does not answer within 8 seconds, the client logs `join_timeout` and returns to the lobby with `could not reach <ip>:<port>`.

CLI after `--`:

```bash
godot --path . -- --host --port 7777
godot --path . -- --join 127.0.0.1 --port 7777
```

## Subsystem ownership

Two agents should edit different rows. If a change needs another row, keep the edit inside that row's files and match the contract below.

| Subsystem | Files |
| --- | --- |
| Boot, CLI, session start | `scripts/boot/main.gd`, `scripts/boot/cli_args.gd` |
| Lobby | `scripts/ui/lobby_menu.gd` |
| Developer tuning menu | `scripts/ui/dev_menu.gd`, `scripts/core/game_config.gd` |
| Logging | `scripts/core/log.gd` |
| Config loading | `scripts/core/game_config.gd` |
| Movement tunables | `scripts/player/movement_config.gd`, `config/default_movement.tres` |
| Networking, spawn, replication | `scripts/net/net_session.gd` |
| Player body | `scripts/player/player.gd` |
| Movement simulation | `scripts/player/player_motor.gd` |
| Input sampling | `scripts/player/player_input.gd` |
| Cameras | `scripts/player/player_camera.gd` |
| Grappling and swing | `scripts/player/grapple_controller.gd`, `scripts/player/grapple_config.gd`, `config/default_grapple.tres`, `scripts/player/grapple_harness.gd` |
| Arena generation | `scripts/arena/arena_builder.gd` |
| Tests | `tests/` |
| Bootstrap scene | `scenes/main.tscn` |
| Project settings | `project.godot` |

`project.godot` is shared. Change it only when the task requires it, and keep the diff small. Physics engine must remain `Jolt Physics`.

Contracts:

- Input dictionary keys: `seq`, `move_x`, `move_z`, `jump`, `yaw`, `pitch`, `grapple`, `sword_yaw`, `sword_pitch`, `sword_throw`.
- Snapshot fields: `id`, `pos`, `vel`, `yaw`, `pitch`, `sword_yaw`, `sword_pitch`, `sword_held`, `grounded`, `seq`, `grapple_active`, `grapple_anchor`, `grapple_length`.
- Log with `Log.info(tag, msg, fields)` and include an `event` field for anything tests wait on.
- Arena collision layer is 1. Player collision layer is 2, mask 1 and 2.

## Developer tuning

Press F1 in a session to open the developer menu. It stays in the match. The menu lists every movement, momentum, and grapple float.

A change is server-authoritative. The host applies it, updates live player mass, gravity, and capsule size, and replicates the full tuning set to clients. A client edit is a request to the server. Late joiners receive the current values.

An agent can change a value without the menu:

```bash
godot --path . -- --host --port 7777 --set-tune movement.move_speed=12
godot --path . -- --host --port 7777 --set-tune grapple.max_range=20
```

`--set-tune` uses `group.key=value`, where group is `movement` or `grapple`. The same path is `NetSession.submit_tune(group, key, value)`. Do not write tuning only on a client.

`--dev-menu` opens the menu at session start. `--tune-test` is the headless replication check.

## Conventions

- Typed GDScript.
- Generate nodes in code instead of large scene files.
- Put movement numbers in the config resource, not in motor code.
- One subsystem per file where practical.
- Do not commit `.godot/` or `logs/`.
- Commit `.uid` files Godot generates next to scripts.

## How to run

Godot 4.8 is expected as `godot` on `PATH`. Override with `GODOT=/path/to/godot`.

```bash
godot --headless --path . --import
godot --path . -- --host --port 7777
godot --path . -- --join 127.0.0.1 --port 7777
```

Without a display, add `--headless` before `--path`. Headless sessions still simulate and replicate.

For a fast live check, host with `--auto-move` and join from a second process with `--auto-move`.

## How to run tests

```bash
bash tests/run_all.sh
```

Or one script:

```bash
bash tests/test_host.sh
bash tests/test_join.sh
bash tests/test_sync.sh
bash tests/test_two_instance.sh
bash tests/test_grapple.sh
bash tests/test_grapple_ceiling.sh
bash tests/test_momentum.sh
bash tests/test_grapple_sync.sh
bash tests/test_tune.sh
```

These start local Godot processes, pick a free UDP port, and write logs under `logs/tests/`. Fix failures before finishing a change that touches movement, networking, spawning, or boot.

## Logs

Structured JSON lines, leveled and tagged by subsystem.

- Override: `--log-file <path>`
- Default: `logs/runtime-<pid>.log` in the project directory
- Also: `user://logs/game.log` (latest session copy)

Startup prints `LOG_FILE=` with the absolute path. Test logs are under `logs/tests/`.

## Jolt

Godot 4.8 includes Jolt Physics and new projects use it by default. This project sets `physics/3d/physics_engine="Jolt Physics"` explicitly. Do not add the godot-jolt GDExtension unless a future engine version drops the built-in backend.
