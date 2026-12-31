# rsg-stashhouse

> **For FiveM for GTA V Enhanced only.** Not tested on a live server.

Stash house raids: an illegal way to make money, alone or with friends. The 25 houses, the basement with its five looks, the furniture in it, the dealers, the places of the note and the ten combinations are the ones GTA Online uses.

1. Six houses are open at a time. An open one shows on the map when you are within 800 metres. When one has been robbed, another opens somewhere else 10 minutes after it closes.
2. **Kick in the door.** Friends can follow through the same door while the raid is on.
3. **Take out the dealers** in the basement. They attack after a moment.
4. **Find the note** with the combination. It hangs or lies in one of three places.
5. **Crack the safe.** `W` and `S` turn (hold to go faster), `A` and `D` choose the number, `Enter` or the left mouse button tries, `Backspace` or the right mouse button stops.
6. **Get out and get away.** The gang comes after whoever has the package. Get it 300 metres from the house and you are paid.

The package is worth $350 to $650 in cash, some 9 mm ammo, now and then a suppressor, and, when rsg-streetdealer runs, 4 to 14 bags of one drug to sell to a street dealer. Whoever carries it gets all of it, so agree on the split first. If you are knocked out outside, it is gone. If you are knocked out inside, a friend can pick it up at the safe.

## Install
1. Requires rsg-core 2.11.8 or newer (it adds the Discord channel). rsg-target, rsg-inventory, rsg-economy, rsg-reputation (1.2.3 adds the text) and rsg-anticheat are used when they run. Add `ensure rsg-stashhouse` to server.cfg after rsg-core.
2. No database tables and nothing to import.

Settings: `shared/config.lua`. The houses are in `shared/locations.lua`, their furniture in `client/props.lua`. Language: `setr rsg_locale "en"` (en, de, el, es, fr, ja, nl, pl, pt-br, ro).

To try it: `/stashhouse 1` (up to 25, permission `rsg.admin`) opens that house, clears your cooldown and sets a waypoint.

See DOCS.md for details.

## Police and reputation
- **On duty:** police and medics cannot start a raid or take the package (`Config.BlockedJobs`). They can go into a raid that is going on.
- **Police alert:** everybody working as police is told which area a break-in happens in. Turn it off with `Config.PoliceAlert = false`.
- **Reputation:** a finished raid gives the one who brings the package away 5 Street points and takes 5 Citizen points, when rsg-reputation is running. Change it with `Config.Reputation`, or set it to `false`.

## Discord log
Uses the shared webhook system of rsg-core, channel `stashhouse`. Set `set rsg_webhook_stashhouse "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Logged: break-ins (`Config.LogBreakIn`), finished raids with pay and items (`Config.LogPaid`), the staff command (`Config.LogAdmin`) and, off by default, packages lost on the way (`Config.LogLost`).

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store

## 1.1.0: goods for the street dealers
Every package also holds one kind of drug: 8 to 14 weed or acid, 5 to 8 meth, or 4 to 6 cocaine (`Config.Goods`, `{}` for none). The items come from rsg-streetdealer. Without that resource nothing changes.

## 1.2.1: fixes
- Somebody in handcuffs (rsg-police) cannot walk out of or into a stash house. When an officer leaves, whoever is cuffed and within 5 metres comes along; a package they carried stays in the house.

## License
Copyright (C) 2026 RexShack. Released under the [GNU General Public License v3.0](LICENSE) (GPLv3).
