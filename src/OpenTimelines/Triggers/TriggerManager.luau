--!strict

--[[
	TriggerManager options
		registry     TimelineRegistry holding every parsed timeline
		runner       TimelineRunner that starts the timelines
		container    instance searched for touch trigger parts (usually the map)
		touchTag     CollectionService tag clients use to find trigger parts
		canTrigger   optional host gate, for example "player is in the round"

	Touches are detected three independent ways and every one funnels into the same cooldown locks:
		server sweep   every Heartbeat each character's path since the last frame is queried against the trigger parts
		Touched        the engine event on each trigger part
		client report  the client's own overlap query, accepted unconditionally

	A trigger part whose CanTouch is false is switched off, so timelines can enable a trigger by setting CanTouch.

	Host calls
		PressButton(buttonNumber)   a button was pressed
		HandleTouchReport(player, part)   a client reported touching a trigger part
		RemovePlayer(player)        a player left
]]

--< IMPORTS / SERVICES >--
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Constants = require("../Constants")
local Janitor = require("../Util/Janitor")
local TimelineRegistry = require("../Core/TimelineRegistry")
local TimelineRunner = require("../Core/TimelineRunner")
local TouchProbe = require("../Util/TouchProbe")
local Types = require("../Types")

--< TYPES / INTERFACES >--
export type TriggerManagerOptions = {
	registry: TimelineRegistry.TimelineRegistry,
	runner: TimelineRunner.TimelineRunner,
	container: Instance,
	touchTag: string?,
	canTrigger: ((player: Player) -> boolean)?,
}

type TouchEntry = {
	timeline: Types.TimelineConfig,
	isLocal: boolean,
	cooldown: number,
	isGloballyLocked: boolean,
	lockedPlayers: { [Player]: boolean },
}

type TouchTrigger = {
	part: BasePart,
	entries: { TouchEntry },
	originalCanQuery: boolean,
}

type PositionSample = {
	root: BasePart,
	position: Vector3,
}

type ManagerFields = {
	_registry: TimelineRegistry.TimelineRegistry,
	_runner: TimelineRunner.TimelineRunner,
	_container: Instance,
	_touchTag: string,
	_canTrigger: ((player: Player) -> boolean)?,
	_janitor: Janitor.Janitor,
	_overlapParams: OverlapParams,
	_buttonTimelines: { [number]: { Types.TimelineConfig } },
	_touchTriggers: { [BasePart]: TouchTrigger },
	_samples: { [Player]: PositionSample },
	_started: boolean,
	_destroyed: boolean,
}

--< STATE / VARIABLES >--
local TriggerManager = {}
TriggerManager.__index = TriggerManager

export type TriggerManager = typeof(setmetatable({} :: ManagerFields, TriggerManager))

--< CORE LOGIC / FUNCTIONS >--
local function indexButtons(self: TriggerManager)
	for _, timeline in self._registry:GetAll() do
		local button = timeline.button
		if button then
			local list = self._buttonTimelines[button]
			if not list then
				list = {}
				self._buttonTimelines[button] = list
			end
			table.insert(list, timeline)
		end
	end
end

local function fireEntry(self: TriggerManager, entry: TouchEntry, player: Player): boolean
	if entry.isLocal then
		if entry.lockedPlayers[player] then
			return false
		end
		entry.lockedPlayers[player] = true
		self._runner:Start(entry.timeline, player)

		if entry.cooldown < math.huge then
			task.delay(entry.cooldown, function()
				entry.lockedPlayers[player] = nil
			end)
		end
		return true
	end

	if entry.isGloballyLocked then
		return false
	end
	entry.isGloballyLocked = true
	self._runner:Start(entry.timeline, nil)

	if entry.cooldown < math.huge then
		task.delay(entry.cooldown, function()
			entry.isGloballyLocked = false
		end)
	end
	return true
end

local function fireTrigger(self: TriggerManager, trigger: TouchTrigger, player: Player): boolean
	-- Maps switch a trigger on and off by toggling CanTouch, exactly as the Touched event would honour
	if not trigger.part.CanTouch then
		return false
	end

	local canTrigger: ((player: Player) -> boolean)? = self._canTrigger
	if canTrigger ~= nil and not canTrigger(player) then
		return false
	end

	local fired = false
	for _, entry in trigger.entries do
		if fireEntry(self, entry, player) then
			fired = true
		end
	end
	return fired
end

local function registerTouchTriggers(self: TriggerManager)
	local timelines = self._registry:GetAll()
	local filterList: { Instance } = {}

	for _, descendant in self._container:GetDescendants() do
		if not descendant:IsA("BasePart") then
			continue
		end

		local entries: { TouchEntry } = {}
		for _, timeline in timelines do
			local matchesGlobal = timeline.touchPartName == descendant.Name
			local matchesLocal = timeline.localTouchPartName == descendant.Name

			if matchesGlobal or matchesLocal then
				local entry: TouchEntry = {
					timeline = timeline,
					isLocal = matchesLocal,
					cooldown = timeline.touchCooldown,
					isGloballyLocked = false,
					lockedPlayers = {},
				}
				table.insert(entries, entry)
			end
		end

		if #entries == 0 then
			continue
		end

		local trigger: TouchTrigger = {
			part = descendant,
			entries = entries,
			originalCanQuery = descendant.CanQuery,
		}
		self._touchTriggers[descendant] = trigger
		table.insert(filterList, descendant)

		-- Spatial queries skip parts that cannot be queried
		descendant.CanQuery = true
		CollectionService:AddTag(descendant, self._touchTag)

		self._janitor:Give(descendant.Touched:Connect(function(hit: BasePart)
			local character = hit:FindFirstAncestorOfClass("Model")
			local player = if character then Players:GetPlayerFromCharacter(character) else nil
			if player then
				fireTrigger(self, trigger, player)
			end
		end))
	end

	self._overlapParams.FilterDescendantsInstances = filterList
end

local function sweepPlayer(self: TriggerManager, player: Player)
	local root = TouchProbe.getRoot(player)
	if not root then
		self._samples[player] = nil
		return
	end

	local sample = self._samples[player]
	local previousPosition: Vector3? = if sample and sample.root == root then sample.position else nil
	local probeCFrame, probeSize = TouchProbe.getBox(root, previousPosition)

	if sample and sample.root == root then
		sample.position = root.Position
	else
		self._samples[player] = { root = root, position = root.Position }
	end

	for _, part in workspace:GetPartBoundsInBox(probeCFrame, probeSize, self._overlapParams) do
		local trigger = self._touchTriggers[part]
		if trigger then
			fireTrigger(self, trigger, player)
		end
	end
end

local function sweepAllPlayers(self: TriggerManager)
	for _, player in Players:GetPlayers() do
		sweepPlayer(self, player)
	end
end

function TriggerManager.new(options: TriggerManagerOptions): TriggerManager
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include

	local fields: ManagerFields = {
		_registry = options.registry,
		_runner = options.runner,
		_container = options.container,
		_touchTag = options.touchTag or Constants.TouchTag,
		_canTrigger = options.canTrigger,
		_janitor = Janitor.new(),
		_overlapParams = params,
		_buttonTimelines = {},
		_touchTriggers = {},
		_samples = {},
		_started = false,
		_destroyed = false,
	}
	return setmetatable(fields, TriggerManager)
end

-- Indexes buttons, registers touch parts, then starts every timeline with no trigger
function TriggerManager.Start(self: TriggerManager)
	if self._started or self._destroyed then
		return
	end
	self._started = true

	indexButtons(self)
	registerTouchTriggers(self)

	if next(self._touchTriggers) ~= nil then
		self._janitor:Give(RunService.Heartbeat:Connect(function()
			sweepAllPlayers(self)
		end))
	end

	for _, timeline in self._registry:GetAll() do
		if timeline.runsOnStart then
			self._runner:Start(timeline, nil)
		end
	end
end

function TriggerManager.PressButton(self: TriggerManager, buttonNumber: number)
	if self._destroyed then
		return
	end

	local timelines = self._buttonTimelines[buttonNumber]
	if not timelines then
		return
	end

	for _, timeline in timelines do
		self._runner:Start(timeline, nil)
	end
end

-- The part is the only thing a report must get right; its trigger lookup also guards against non-trigger instances
function TriggerManager.HandleTouchReport(self: TriggerManager, player: Player, part: unknown): boolean
	if self._destroyed or typeof(part) ~= "Instance" or not part:IsA("BasePart") then
		return false
	end

	local trigger = self._touchTriggers[part]
	if not trigger then
		return false
	end

	return fireTrigger(self, trigger, player)
end

function TriggerManager.RemovePlayer(self: TriggerManager, player: Player)
	self._samples[player] = nil
	self._runner:CancelPlayer(player)

	for _, trigger in self._touchTriggers do
		for _, entry in trigger.entries do
			entry.lockedPlayers[player] = nil
		end
	end
end

function TriggerManager.Destroy(self: TriggerManager)
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._janitor:Destroy()

	for part, trigger in self._touchTriggers do
		if part.Parent then
			part.CanQuery = trigger.originalCanQuery
			CollectionService:RemoveTag(part, self._touchTag)
		end
	end

	table.clear(self._touchTriggers)
	table.clear(self._buttonTimelines)
	table.clear(self._samples)
end

--< EXPORTS >--
return TriggerManager
