--!strict

--[[
	TimelinesServer.new(options):Start() runs the timelines found in options.container.
		container                 instance holding a "Timelines" folder and the touch trigger parts
		getPlayers                players that count as "everyone"; defaults to Players:GetPlayers()
		canTrigger                optional gate for touch triggers, for example "player is in the round"
		buttonExists              optional check that a Trigger_Button number has a real button
		onValidationIssues        receives every validation issue; defaults to warn

	Host calls
		PressButton(buttonNumber)
		Pause / Resume (timelineInstance, player?), PauseAll, ResumeAll
		StopAll, Destroy

	Create one per round or map and Destroy the previous one first.
]]

--< IMPORTS / SERVICES >--
local Players = game:GetService("Players")

local AdditiveTween = require("../Util/AdditiveTween")
local ConfigParser = require("../Config/ConfigParser")
local Janitor = require("../Util/Janitor")
local ServerBridge = require("./ServerBridge")
local TimelineRegistry = require("../Core/TimelineRegistry")
local TimelineRunner = require("../Core/TimelineRunner")
local TriggerManager = require("../Triggers/TriggerManager")
local Types = require("../Types")
local Validator = require("../Config/Validator")
local XFrameDispatcher = require("../Core/XFrameDispatcher")

--< TYPES / INTERFACES >--
export type TimelinesServerOptions = {
	container: Instance,
	getPlayers: (() -> { Player })?,
	canTrigger: ((player: Player) -> boolean)?,
	buttonExists: ((buttonNumber: number) -> boolean)?,
	onValidationIssues: ((issues: { Types.ValidationIssue }) -> ())?,
}

type ServerFields = {
	_options: TimelinesServerOptions,
	_janitor: Janitor.Janitor,
	_registry: TimelineRegistry.TimelineRegistry,
	_additiveTween: AdditiveTween.AdditiveTween,
	_runner: TimelineRunner.TimelineRunner?,
	_manager: TriggerManager.TriggerManager?,
	_started: boolean,
	_destroyed: boolean,
}

--< STATE / VARIABLES >--
local TimelinesServer = {}
TimelinesServer.__index = TimelinesServer

export type TimelinesServer = typeof(setmetatable({} :: ServerFields, TimelinesServer))

--< CORE LOGIC / FUNCTIONS >--
local function reportIssues(options: TimelinesServerOptions, issues: { Types.ValidationIssue })
	if #issues == 0 then
		return
	end

	local handler = options.onValidationIssues
	if handler then
		handler(issues)
		return
	end

	for _, issue in issues do
		warn(`[OpenTimelines] {issue.severity} at {issue.instance:GetFullName()}: {issue.message}`)
	end
end

function TimelinesServer.new(options: TimelinesServerOptions): TimelinesServer
	local fields: ServerFields = {
		_options = options,
		_janitor = Janitor.new(),
		_registry = TimelineRegistry.new(),
		_additiveTween = AdditiveTween.new(),
		_runner = nil,
		_manager = nil,
		_started = false,
		_destroyed = false,
	}
	return setmetatable(fields, TimelinesServer)
end

function TimelinesServer.Start(self: TimelinesServer)
	if self._started or self._destroyed then
		return
	end
	self._started = true

	local options = self._options
	local timelinesFolder = ConfigParser.findTimelinesFolder(options.container)
	if not timelinesFolder then
		warn(`[OpenTimelines] No Timelines folder found in {options.container:GetFullName()}`)
	else
		reportIssues(options, Validator.validateFolder(timelinesFolder, { buttonExists = options.buttonExists }))
		for _, timeline in ConfigParser.parseFolder(timelinesFolder) do
			self._registry:Add(timeline)
		end
	end

	local manager: TriggerManager.TriggerManager? = nil
	local bridge = ServerBridge.new({
		onTouchReport = function(player: Player, part: unknown)
			if manager then
				manager:HandleTouchReport(player, part)
			end
		end,
	})
	self._janitor:Give(function()
		bridge:ClearActiveMap(options.container)
		bridge:Destroy()
	end)
	bridge:SetActiveMap(options.container)

	local additiveTween = self._additiveTween
	self._janitor:Give(function()
		additiveTween:Destroy()
	end)

	local runner = TimelineRunner.new({
		registry = self._registry,
		dispatch = XFrameDispatcher.create({
			registry = self._registry,
			additiveTween = additiveTween,
			getPlayers = options.getPlayers,
			sendToClient = function(player: Player, functionName: string, payload: { [string]: any })
				bridge:SendKeyframe(player, functionName, payload)
			end,
		}),
		onStopped = function()
			additiveTween:CancelAll()
			bridge:ResetClients()
		end,
	})
	self._janitor:Give(function()
		runner:Destroy()
	end)
	self._runner = runner

	local triggerManager = TriggerManager.new({
		registry = self._registry,
		runner = runner,
		container = options.container,
		canTrigger = options.canTrigger,
	})
	manager = triggerManager
	self._manager = triggerManager
	self._janitor:Give(function()
		triggerManager:Destroy()
	end)

	self._janitor:Give(Players.PlayerRemoving:Connect(function(player: Player)
		triggerManager:RemovePlayer(player)
	end))

	triggerManager:Start()
end

function TimelinesServer.PressButton(self: TimelinesServer, buttonNumber: number)
	local manager = self._manager
	if manager then
		manager:PressButton(buttonNumber)
	end
end

function TimelinesServer.Pause(self: TimelinesServer, timeline: Configuration, player: Player?)
	local runner = self._runner
	local config = self._registry:GetByInstance(timeline)
	if runner and config then
		runner:Pause(config, player)
	end
end

function TimelinesServer.Resume(self: TimelinesServer, timeline: Configuration, player: Player?)
	local runner = self._runner
	local config = self._registry:GetByInstance(timeline)
	if runner and config then
		runner:Resume(config, player)
	end
end

function TimelinesServer.PauseAll(self: TimelinesServer)
	local runner = self._runner
	if runner then
		runner:PauseAll()
	end
end

function TimelinesServer.ResumeAll(self: TimelinesServer)
	local runner = self._runner
	if runner then
		runner:ResumeAll()
	end
end

function TimelinesServer.StopAll(self: TimelinesServer)
	local runner = self._runner
	if runner then
		runner:StopAll()
	end
end

function TimelinesServer.Destroy(self: TimelinesServer)
	if self._destroyed then
		return
	end
	self._destroyed = true

	-- Destroying the runner stops every timeline and resets clients exactly once
	self._janitor:Destroy()
	self._registry:Clear()
end

--< EXPORTS >--
return TimelinesServer
