# Spidey Arena

Multiplayer-first 3D physics combat sandbox. This increment is a two-player greybox arena: host or join over ENet, move around, and see the other player.

Godot 4.8 with the built-in Jolt Physics backend. Visuals are generated in code from built-in meshes and flat colors.

The arena is a floating space station in a black void, with two large tilted rings, boxy rim modules, thin spokes, and rust-red accents. The station is four times its earlier size. A spherical death border of radius 900 surrounds the station. Leaving that border respawns the player. Each player is a human model holding a lightsaber. First person shows two hands and the lightsaber in the right hand, without the local body. The blade points where you look. Hold left click to swing it with the mouse, and release left click to snap it back to screen center. Right click throws the sword and pulls nearby crates toward you. Right click again pulls back the last thrown object with a strong pull that accelerates. A thrown sword stays lit for 10 seconds.

## Requirements

- Godot 4.8 or newer on `PATH` as `godot`, or set `GODOT` to the binary.
- The project setting `physics/3d/physics_engine` is `Jolt Physics`. Godot 4.8 ships Jolt and uses it by default for new projects. The godot-jolt GDExtension is not used.

## Run

From the project root:

```bash
godot --path . 
```

That opens the host/join screen. Default port is 7777.

Host:

```bash
godot --path . -- --host --port 7777
```

Join:

```bash
godot --path . -- --join 127.0.0.1 --port 7777
```

To play from another computer, the host stays in the session and the other player joins the host's Tailscale address, the `100.x.x.x` value from `tailscale ip -4` on the host. Port stays 7777. Both machines need the same game commit.

After Host is clicked, the host window shows the Tailscale address to join. The other player enters that address, not their own and not `127.0.0.1`.

The host listens on IPv4 so a Tailscale `100.x` address can reach it. While hosting, `Get-NetUDPEndpoint -LocalPort 7777` should show local address `0.0.0.0`.

The host must allow inbound UDP 7777. On Windows, an Administrator PowerShell can add that rule:

```powershell
New-NetFirewallRule -DisplayName "Spidey Arena" -Direction Inbound -Protocol UDP -LocalPort 7777 -Action Allow -Profile Any
```

Join keeps the lobby visible and shows `Connecting to ...` until the host answers. If nothing answers within 8 seconds, the lobby returns with `could not reach <ip>:7777`. That usually means the host is not listening, the address is wrong, or the host firewall dropped the UDP packets.

Both computers must be signed into the same Tailscale network, or the host machine must be shared with the other account. A Tailscale address from a different network will time out. The firewall rule has to be added on the computer that clicked Host, and it has to cover the network profile Windows assigned to Tailscale. `-Profile Any` does that.

Useful flags after `--`:

- `--auto-move` walks forward without keyboard input
- `--camera first` or `--camera third`
- `--yaw <radians>` sets the initial look direction
- `--quit-after <seconds>`
- `--log-file <path>`
- `--log-level debug|info|warn|error`

Controls: WASD or arrows to move, Space to jump, mouse to look, hold left click to swing the lightsaber with the mouse, release left click to snap the blade back to center, right click to throw the sword and pull nearby objects or pull back the last thrown object, hold F to grapple toward the aim point, release F to let go and keep velocity, V to toggle first-person and third-person, F1 to open the developer tuning menu, Escape to release the mouse, click to capture it again.

The web is a hitscan limited by `max_range`, which the F1 menu can change. A small crosshair marks the aim point. Hold F to attach a taut web and swing, then release F to launch with the current speed.

`--set-tune movement.move_speed=12` changes a tuning value on the host and replicates it. `--dev-menu` opens the menu at start.

Grapple values are in `config/default_grapple.tres`. Momentum values are in `config/default_movement.tres`.

The web stays taut, with no elastic stretch, and swings the player like a pendulum. Tangential speed is kept, gravity carries the arc, and movement input pumps the swing. Holding the web shortens it. Releasing keeps the swing velocity, and that horizontal speed stays until landing. Movement input adds acceleration. Moving against current momentum first cancels that speed, then builds speed the other way, on the ground and in the air. `reel_speed`, `swing_accel`, `pull_accel`, and `max_range` can be changed from F1.

## Tests

```bash
bash tests/run_all.sh
```

Individual checks:

```bash
bash tests/test_host.sh
bash tests/test_join.sh
bash tests/test_join_timeout.sh
bash tests/test_sync.sh
bash tests/test_two_instance.sh
bash tests/test_grapple.sh
bash tests/test_grapple_ceiling.sh
bash tests/test_grapple_elastic.sh
bash tests/test_grapple_range.sh
bash tests/test_momentum.sh
bash tests/test_grapple_sync.sh
bash tests/test_tune.sh
```

Tests run Godot headless, start a local host, join from a second process, and check spawn, movement replication, and leave.

## Logs

Each process writes structured JSON lines.

- `--log-file <path>` writes exactly there. Tests use this.
- Otherwise the game writes `logs/runtime-<pid>.log` under the project directory.
- A copy of the latest session is also written to `user://logs/game.log`, which on Linux is usually `~/.local/share/godot/app_userdata/Spidey Arena/logs/game.log`.

The absolute path is printed at startup as `LOG_FILE=...`.

## Notes for agents

See `AGENTS.md` for architecture, subsystem ownership, and networking rules.
