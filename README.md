# OpenTimelines: build scripted events and maps without writing code

**OpenTimelines lets your map makers build fully scripted maps without writing a single line of code.** It's an open-source version of the FE2CM Timelines system, written in strict Luau, and you can drop it into any Roblox game.

Instead of scripts, map makers build events out of objects in Studio: a **Configuration** is a timeline, and **ObjectValues** inside it are XFrames, each one a step at a set time. Attributes on those objects say what happens and when. Doors open, walls collapse, water rises, the camera pans, players get teleported, all set up in Explorer and Properties.

## Why use it

* **Map makers never touch code.** Each map ships as a model with its timelines inside, and your game just runs it.
* **No scripts inside maps.** Your game runs every map through one trusted system, so a submitted map can't carry exploits or broken code.
* **Familiar to FE2 creators.** It uses the same format as FE2CM, so anyone who has made an FE2 map already knows how to use it.
* **Mistakes get caught early.** A built-in validator reports broken timelines, wrong attributes and missing targets.

## What it looks like

Say a map maker wants button 1 to slide a door up 10 studs over 2 seconds. In Explorer:

```
Map (Model)
├── Settings
├── Door (Model)
└── Timelines (Folder)
    └── OpenDoor (Configuration)       Trigger_Button = 1
        └── Raise (ObjectValue)        Value = Door
                                       XFrame_Function = "SetProperties"
                                       XFrame_Timestamp = 0
                                       XFrame_Length = 2
                                       Property_Origin = 0, 10, 0
                                       Operator = "+"

```

That's the whole thing. When button 1 is pressed, the server runs `OpenDoor` and the door tweens up. Add more XFrames for more steps, chain timelines together, or branch on a condition, all without code.

## What map makers can do

**Triggers:** button presses, map start, delays, timelines that start when another finishes, repeating timelines, touch triggers with cooldowns, and per-player local timelines that only the triggering player sees.

**Actions:** tween or change any property or attribute, move models, raise water or switch it between water, acid and lava, change player speed, jump and health, teleport players, control and shake the camera, show alerts, and branch with conditionals. Older maps' `MovePart`, `Tween` and `Sound` functions still work.

**Lighting and UI:** each map can bring its own lighting, sky, effects and on-screen UI through `Settings.Lighting` and `Settings.MapUI`.

## For developers: setup

Copy `OpenTimelines` into ReplicatedStorage, then add these lines where applicable:

```
-- Somewhere on the Server
TimelinesServer.new({ container = workspace.Map }):Start()

-- Somewhere on the Client
TimelinesClient.new({ mapEnvironment = true }):Start()

```

Create one server per map or round, and call `Destroy()` on the old one before starting the next. Your round system stays in control:

* `PressButton(number)` connects your own button system to `Trigger_Button` timelines.
* `Pause` / `Resume` work for everyone or for a single player.
* `PauseAll`, `ResumeAll` and `StopAll` give you round-level control.
* `canTrigger(player)` limits touch triggers to, for example, players who are in the round.
* `onValidationIssues(issues)` hands you the validator's report, so you can reject or flag a submitted map.

## Under the hood

* **Server-authoritative.** The server owns all scheduling. Every timeline steps on one Heartbeat connection, so conditionals, chains and repeats can't be tampered with by clients.
* **Verified touches.** Clients only report that they touched something. The server checks the trigger part, the distance, a per-player rate limit and that the character is alive before running anything.
* **Filtered alerts.** Alert text goes through the chat filter for each player before it's shown.
* **Strict Luau throughout.** The whole library is fully typed and modular, with one module per action, so it's easy to read and extend.

## Editor plugin

A companion Studio plugin lets map makers edit timelines on a visual timeline and preview them right in Edit mode, with no Play test needed. It scrubs back and forth, plays sounds and camera moves, and includes map tools and auto backups. It expects the FE2 map format.

Get the plugin here: https://create.roblox.com/store/asset/82816569220294/Open-Timelines-SUITE

## FAQ

**Do map makers need to know Luau?** No. Everything is objects and attributes in Studio. Only the developer adding OpenTimelines to the game writes the setup lines above.

**Will my existing FE2CM maps work?** They use the same format, so they should run as-is.

**Is it only for flood escape games?** No. Anything that needs scripted events built by non-programmers works: obbies, story games, round-based maps, showcases.

Game Link (use the "Open in Studio" button on the game to get the source code): [Open Timelines: Demo Place | Play on Roblox](https://www.roblox.com/games/106977903480843/Open-Timelines-Demo-Place)
