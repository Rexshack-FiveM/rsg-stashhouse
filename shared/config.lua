Config = {}

-- Which houses can be raided. A few of the 25 are open at a time; when one is robbed another one opens somewhere else.
Config.OpenHouses = 6        -- how many are open at once (25: all of them)
Config.ReopenMinutes = 10    -- minutes after a robbed house closed before the next one opens
Config.BlipRange = 800.0     -- an open house shows on the map within this many metres (false: never, players have to find them)
Config.Blip = { sprite = 40, colour = 47, scale = 0.8 }

Config.BlockedJobs = { 'police', 'ambulance' } -- whoever is working one of these cannot start a raid or take the package; they can go into one that is going on
Config.PlayerCooldown = 30   -- minutes before the same character can start another raid. Helping in someone else's is always possible
Config.RaidMinutes = 30      -- after this long everybody is put outside and the house closes
Config.EmptySeconds = 300    -- a raid nobody is inside of any more ends after this long

Config.UseTarget = true      -- rsg-target for the door, the note, the safe and the way out; without it a prompt and the E key are used
Config.DoorDistance = 2.5    -- metres from the door to break in
Config.Reach = 2.0           -- metres from the note, the safe and the way out

-- The dealers inside. The game gives some of them rifles and shotguns; these are milder, because players only have pistols.
Config.Guards = {
    count = 4,               -- 1 to 5
    health = 160,            -- 100 is dead, 200 is a normal player at full health
    accuracy = 12,           -- percent
    weapons = { 'WEAPON_PISTOL', 'WEAPON_PISTOL', 'WEAPON_MICROSMG' },
    seconds = 2.5,           -- after somebody comes in before they attack
}

-- The gang comes after whoever carries the package.
Config.Chase = {
    enabled = true,
    cars = 2,                -- 1 or 2, with two people in each (one on a bike)
    health = 150,
    accuracy = 8,
    weapons = { 'WEAPON_PISTOL', 'WEAPON_MICROSMG' },
    delay = 6,               -- seconds after leaving the house
}

Config.EscapeDistance = 300.0 -- get the package this far from the house to be paid
Config.EscapeMinutes = 15     -- or it is lost

-- What the package is worth, in dollars. rsg-economy's fare multiplier is applied on top.
Config.Pay = { min = 350, max = 650 }
Config.PayTo = 'cash'        -- 'cash' or 'bank'
-- Items that come with it (rsg-inventory; {} for none). chance is in percent. What does not fit is left behind.
Config.Items = {
    { name = 'ammo_9', min = 10, max = 24, chance = 100 },
    { name = 'at_suppressor', min = 1, max = 1, chance = 10 },
}
-- Drugs for the street dealers: every package holds one kind, picked at random. rsg-streetdealer adds these items; without it there are none.
Config.Goods = {
    { name = 'weed_bag', min = 8, max = 14 },
    { name = 'acid_tabs', min = 8, max = 14 },
    { name = 'meth_bag', min = 5, max = 8 },
    { name = 'coke_bag', min = 4, max = 6 },
}

-- Reputation for a finished raid (needs rsg-reputation): points per track. Negative numbers take reputation away. false for none.
Config.Reputation = { street = 5, citizen = -5 }

-- Tells everybody working as police where a break-in happens.
Config.PoliceAlert = true
Config.PoliceJob = 'police'

Config.Ace = 'rsg.admin'     -- permission for the staff command
Config.TestCommand = 'stashhouse' -- /stashhouse <1-25>: opens that house, clears your cooldown and sets a waypoint (false for none)

Config.PanelPosition = 'right' -- the on-screen panel: 'right', 'left', 'top-left' or 'top'

-- Discord log (rsg-core webhook channel "stashhouse").
Config.LogBreakIn = true
Config.LogPaid = true
Config.LogLost = false       -- a package that was lost on the way
Config.LogAdmin = true       -- the staff command
