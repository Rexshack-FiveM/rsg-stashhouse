# rsg-stashhouse documentation

> **For FiveM for GTA V Enhanced only.**

## Overview
Raids on 25 stash houses. The server decides which houses are open, who is inside, whether the dealers are dead, what the combination is, who has the package and what it pays. The client shows the basement, the animations and the panel, and one player's game runs the dealers.

## Requirements
rsg-core 2.11.8 or newer (Discord channel `stashhouse`). Optional: rsg-ipl (loads the basement; this resource also asks for it), rsg-target (without it a prompt and the E key are used), rsg-inventory (items), rsg-streetdealer (buys the drugs), rsg-economy, rsg-reputation, rsg-anticheat.

## A raid
| Stage | What happens |
|---|---|
| `guards` | Dealers are alive. The note and the safe cannot be used |
| `search` | All dealers are down. The note is in one of three places |
| `safe` | The combination is known and shown on the panel of everybody inside |
| `leave` | Somebody has the package |

- All houses use the same basement. Every raid has its own routing bucket (7000 plus the number of the house), so raids never see each other.
- A raid ends when the house was robbed and everybody has left (after about 25 seconds), when nobody has been inside for `EmptySeconds`, or after `RaidMinutes`, when everybody is put outside. A house that was not robbed stays open.
- If the last player leaves while dealers are alive, those dealers are made again for the next visitor. Dead ones stay dead.
- Somebody who respawns at the hospital has left the raid. A package dropped inside goes back to the safe.
- A player who logs out inside is back where they last stood outside.

## Getting away
The carrier has to be `EscapeDistance` metres from the house within `EscapeMinutes`. `Chase.delay` seconds after leaving, up to two cars with two gang members each start on a road out of sight. They are the game's own cars and people for that house. They are removed about 20 seconds after the package is paid, or 15 after it is lost. Being knocked out, logging out or running out of time loses the package.

## Pay
- A random amount from `Config.Pay`, times rsg-economy's fare multiplier, to `Config.PayTo`. Ledger reason: `crime:stashhouse`.
- `Config.Items`: `chance` is in percent. No new items are added; the defaults are the existing `ammo_9` and `at_suppressor`.
- `Config.Goods`: one entry is picked at random for every package. The items are added by rsg-streetdealer and sold there; when they do not exist, nothing is given.
- `PlayerCooldown` counts from the break-in, for the character who starts a raid. Joining is always possible.

## Configuration
`shared/config.lua`:
| Option | Purpose |
|---|---|
| `OpenHouses`, `ReopenMinutes` | How many houses are open at once and how soon the next one opens |
| `BlipRange`, `Blip` | Map icon of open houses. `false`: never shown |
| `BlockedJobs` | Who works one of these jobs (police and ambulance) cannot start a raid, open the safe or take the package. They can still go into a raid that is going on |
| `PlayerCooldown`, `RaidMinutes`, `EmptySeconds` | Timers |
| `UseTarget`, `DoorDistance`, `Reach` | rsg-target or prompts, and distances in metres |
| `Guards` | Dealers: number (1 to 5), health, accuracy, weapons, seconds before they attack |
| `Chase` | The gang: on or off, cars (1 or 2), health, accuracy, weapons, delay |
| `EscapeDistance`, `EscapeMinutes` | Getting away |
| `Pay`, `PayTo`, `Items`, `Goods` | What the package is worth |
| `Reputation` | Points per track for whoever is paid, negative to take them (`{ street = 5, citizen = -5 }`), or `false`. Needs rsg-reputation 1.2.3 |
| `PoliceAlert`, `PoliceJob` | Tell everybody working that job which area a break-in happens in (on) |
| `Ace`, `TestCommand` | Staff command and its permission |
| `PanelPosition` | `right`, `left`, `top-left` or `top` |
| `LogBreakIn`, `LogPaid`, `LogLost`, `LogAdmin` | Discord log switches |

`shared/locations.lua` holds the houses: door, look of the basement (1 to 5), safe, dealers, places of the note, and cars and model of the gang. Models and weapons that rsg-anticheat blocks cannot be used. It also limits how many people and cars one player's game may make a minute; the defaults stay below that.

## Commands
`/stashhouse <1-25>` (`Config.TestCommand`, permission `Config.Ace`): opens a house, clears your cooldown and sets a waypoint.

## Exports
Server: `IsInside(src)` (number of the house, or nil), `IsCarrying(src)` (has a package outside), `GetOpenHouses()` (list of numbers).

## Database
None. Nothing to import. Raids and cooldowns are not kept after a restart.

## Security
- Distance, routing bucket, stage and being alive are checked on the server for every step, and all callbacks are rate limited.
- The combination is only sent for display after the note was read. The number of the note is sent earlier, because it decides which model hangs on the wall. A modified client could work out the combination from it, but cannot open the safe before all dealers are down.
- Dealers and gang members are made by one player's game. The server only accepts entities that player owns, of the right model and kind, in the right bucket and near the place. The server watches their health and removes them.
- A package is taken off the player before it is paid, and getting away faster than 70 m/s on average is not paid until that time has passed.
- rsg-anticheat is told before the resource moves a player.

## Notes
- Check in game: the doors and which way the kick faces, the look and furniture of the basement, the reach of notes and safe, the safe animation, camera and display, how hard the dealers are, and where the gang cars start.
- The panel shows the numbers of the safe too, so it can be cracked when the display on the safe does not draw. Push-to-talk works while cracking.
- Languages: en, de, el, es, fr, ja, nl, pl, pt-br, ro.

## Discord log
Uses the shared webhook system of rsg-core, channel `stashhouse`. Set `set rsg_webhook_stashhouse "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Events: `breakin`, `paid`, `lost`, `admin` (`Config.LogBreakIn`, `LogPaid`, `LogLost`, `LogAdmin`). Use `/webhooktest stashhouse` to check it.

## Support
https://buymeacoffee.com/rexshack · https://rexshack.tebex.store

## 1.2.1: fixes
- Somebody in handcuffs (rsg-police) cannot walk out of or into a stash house. When an officer leaves, whoever is cuffed and within 5 metres comes along; a package they carried stays in the house.
