# What is OpenTimelines?

OpenTimelines lets your map makers build fully scripted maps without writing a single line of code. It's an open-source version of the FE2CM Timelines system, written in strict Luau, and you can drop it into any Roblox game.

Map makers build events out of objects in Studio: a **Configuration** is a timeline, and **ObjectValues** inside it are XFrames, each one a step at a set time. Attributes say what happens and when.

## Why use OpenTimelines?

* **No code for map makers.** Everything is objects and attributes in Explorer and Properties.
* **No scripts inside maps.** Every map runs through one trusted system, so a submitted map can't carry exploits.
* **Familiar to FE2 creators.** It uses the FE2CM format, so existing maps should run as-is.
* **Mistakes get caught early.** A built-in validator reports broken timelines, wrong attributes and missing targets.
* **Server-authoritative.** The server owns all scheduling, and touches and alerts are verified and filtered.

## What can map makers do?

* **Triggers:** button presses, map start, delays, chained and repeating timelines, touch triggers, and per-player local timelines.
* **Actions:** tween any property, move models, raise water, change player stats, teleport players, control the camera, show alerts, and branch with conditionals.
* **Lighting and UI:** each map can bring its own lighting, sky, effects and on-screen UI.

For example, this slides a door up 10 studs over 2 seconds when button 1 is pressed:

```
Timelines (Folder)
└── OpenDoor (Configuration)       Trigger_Button = 1
    └── Raise (ObjectValue)        Value = Door
                                   XFrame_Function = "SetProperties"
                                   XFrame_Timestamp = 0
                                   XFrame_Length = 2
                                   Property_Origin = 0, 10, 0
                                   Operator = "+"
```

## Get started

Copy `OpenTimelines` into ReplicatedStorage, then add these lines where applicable:

```lua
-- Somewhere on the Server
TimelinesServer.new({ container = workspace.Map }):Start()

-- Somewhere on the Client
TimelinesClient.new({ mapEnvironment = true }):Start()
```

Create one server per map or round, and call `Destroy()` on the old one before starting the next. Your round system stays in control with `PressButton`, `Pause`, `Resume`, `StopAll`, `canTrigger(player)` and `onValidationIssues(issues)`.

A companion Studio plugin lets map makers edit and preview timelines in Edit mode: [Open Timelines SUITE](https://create.roblox.com/store/asset/82816569220294/Open-Timelines-SUITE)

## Links

* GitHub: https://github.com/myralune/Open-Timelines
* Discord support server: https://discord.gg/75QSV6D2TQ
* Demo place (use "Open in Studio" to get the source): [Open Timelines: Demo Place](https://www.roblox.com/games/106977903480843/Open-Timelines-Demo-Place)
