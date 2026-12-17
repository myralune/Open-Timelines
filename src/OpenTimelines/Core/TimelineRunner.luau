--!strict

--[[
	TimelineRunner options
		registry     TimelineRegistry used to resolve Trigger_Timeline chains
		dispatch     fires one XFrame; returns the timeline to branch to when a Conditional fails
		onCompleted  called after a run ends for good (not on repeat)
		onStopped    called after StopAll so the host can reset client state and tweens
		clock        time source in seconds; defaults to os.clock
]]

--< IMPORTS / SERVICES >--
local Janitor = require("../Util/Janitor")
local Scheduler = require("./Scheduler")
local TimelineRegistry = require("./TimelineRegistry")
local Types = require("../Types")

--< TYPES / INTERFACES >--
export type RunnerOptions = {
	registry: TimelineRegistry.TimelineRegistry,
	dispatch: Types.XFrameDispatcher,
	onCompleted: ((run: Types.TimelineRun) -> ())?,
	onStopped: (() -> ())?,
	clock: (() -> number)?,
}

type RunnerFields = {
	_registry: TimelineRegistry.TimelineRegistry,
	_dispatch: Types.XFrameDispatcher,
	_onCompleted: ((run: Types.TimelineRun) -> ())?,
	_onStopped: (() -> ())?,
	_clock: () -> number,
	_scheduler: Scheduler.Scheduler,
	_janitor: Janitor.Janitor,
	_activeRuns: { [Types.TimelineRun]: boolean },
	_activeCount: number,
	_globalRuns: { [Types.TimelineConfig]: Types.TimelineRun },
	_playerRuns: { [Player]: { [Types.TimelineConfig]: Types.TimelineRun } },
	_stepBuffer: { Types.TimelineRun },
	_epoch: number,
	_allPaused: boolean,
	_destroyed: boolean,
}

--< STATE / VARIABLES >--
local TimelineRunner = {}
TimelineRunner.__index = TimelineRunner

export type TimelineRunner = typeof(setmetatable({} :: RunnerFields, TimelineRunner))

--< CORE LOGIC / FUNCTIONS >--
local function findRun(self: TimelineRunner, timeline: Types.TimelineConfig, player: Player?): Types.TimelineRun?
	if player then
		local runsForPlayer = self._playerRuns[player]
		return if runsForPlayer then runsForPlayer[timeline] else nil
	end
	return self._globalRuns[timeline]
end

local function registerRun(self: TimelineRunner, run: Types.TimelineRun)
	self._activeRuns[run] = true
	self._activeCount += 1

	local player = run.player
	if not player then
		self._globalRuns[run.timeline] = run
		return
	end

	local runsForPlayer = self._playerRuns[player]
	if not runsForPlayer then
		runsForPlayer = {}
		self._playerRuns[player] = runsForPlayer
	end
	runsForPlayer[run.timeline] = run
end

local function unregisterRun(self: TimelineRunner, run: Types.TimelineRun)
	if not self._activeRuns[run] then
		return
	end

	self._activeRuns[run] = nil
	self._activeCount -= 1

	local player = run.player
	if not player then
		self._globalRuns[run.timeline] = nil
		return
	end

	local runsForPlayer = self._playerRuns[player]
	if runsForPlayer then
		runsForPlayer[run.timeline] = nil
		if next(runsForPlayer) == nil then
			self._playerRuns[player] = nil
		end
	end
end

local function describeRun(timeline: Types.TimelineConfig, player: Player?): string
	local fullName = timeline.instance:GetFullName()
	return if player then `{fullName}@{player.UserId}` else fullName
end

local function shouldRepeat(run: Types.TimelineRun): boolean
	local timeline = run.timeline
	local debounce = timeline.touchDebounceAttribute

	-- Touch timelines with a debounce are retriggered by touch instead of looping
	return timeline.repeatOnCompletion and not (debounce ~= nil and debounce > 0) and not run.conditionalFailed
end

local function runHook(label: string, callback: () -> ())
	local ok, err = pcall(function(): boolean
		callback()
		return true
	end)

	if not ok then
		warn(`[OpenTimelines] {label} failed: {err}`)
	end
end

local function completeRun(self: TimelineRunner, run: Types.TimelineRun)
	if shouldRepeat(run) then
		run.phase = "Frames"
		run.cycleStart = self._clock()
		run.timeOffset = 0
		run.nextIndex = 1
		run.conditionalFailed = false
		return
	end

	unregisterRun(self, run)

	local onCompleted = self._onCompleted
	if onCompleted then
		runHook(`onCompleted for {run.id}`, function()
			onCompleted(run)
		end)
	end

	-- Chained starts are deferred so they never run inside the completing step
	local epoch = self._epoch
	for _, chained in self._registry:GetChainedAfter(run.timeline.name) do
		task.defer(function()
			if not self._destroyed and epoch == self._epoch then
				self:Start(chained, nil)
			end
		end)
	end
end

local function fireXFrame(self: TimelineRunner, run: Types.TimelineRun, xframe: Types.XFrameConfig): boolean
	local ok, branchTarget = pcall(self._dispatch, run, xframe)
	if not ok then
		warn(`[OpenTimelines] XFrame error in {run.id} > {xframe.instance.Name}: {branchTarget}`)
		return false
	end

	local target = branchTarget :: Types.TimelineConfig?
	if not target then
		return false
	end

	self:Start(target, run.player)
	run.conditionalFailed = true
	completeRun(self, run)
	return true
end

local function stepRun(self: TimelineRunner, run: Types.TimelineRun, now: number)
	local timeline = run.timeline
	local elapsed = (now - run.cycleStart) - run.timeOffset

	if run.phase == "Delay" then
		if elapsed < timeline.delay then
			return
		end

		run.phase = "Frames"
		run.cycleStart = now
		run.timeOffset = 0
		run.nextIndex = 1
		elapsed = 0
	end

	if run.phase == "Frames" then
		local xframes = timeline.xframes

		while run.nextIndex <= #xframes do
			if not self._activeRuns[run] then
				return
			end

			local xframe = xframes[run.nextIndex]
			if xframe.timestamp > elapsed then
				return
			end

			run.nextIndex += 1
			if fireXFrame(self, run, xframe) then
				return
			end
		end

		if not self._activeRuns[run] then
			return
		end
		run.phase = "Fill"
	end

	if run.phase == "Fill" and elapsed >= timeline.duration then
		completeRun(self, run)
	end
end

local function step(self: TimelineRunner, now: number): boolean
	local buffer = self._stepBuffer
	table.clear(buffer)

	for run in self._activeRuns do
		table.insert(buffer, run)
	end

	for _, run in buffer do
		if self._activeRuns[run] and not run.isPaused then
			stepRun(self, run, now)
		end
	end

	table.clear(buffer)
	return self._activeCount > 0
end

function TimelineRunner.new(options: RunnerOptions): TimelineRunner
	local clock = options.clock or os.clock
	local runner: TimelineRunner

	local scheduler = Scheduler.new(function(now: number): boolean
		return step(runner, now)
	end, clock)

	local janitor = Janitor.new()
	janitor:Give(function()
		scheduler:Destroy()
	end)

	local fields: RunnerFields = {
		_registry = options.registry,
		_dispatch = options.dispatch,
		_onCompleted = options.onCompleted,
		_onStopped = options.onStopped,
		_clock = clock,
		_scheduler = scheduler,
		_janitor = janitor,
		_activeRuns = {},
		_activeCount = 0,
		_globalRuns = {},
		_playerRuns = {},
		_stepBuffer = {},
		_epoch = 0,
		_allPaused = false,
		_destroyed = false,
	}

	runner = setmetatable(fields, TimelineRunner)
	return runner
end

-- A timeline already running for the same target is left untouched
function TimelineRunner.Start(self: TimelineRunner, timeline: Types.TimelineConfig, player: Player?): Types.TimelineRun?
	if self._destroyed or findRun(self, timeline, player) then
		return nil
	end

	local run: Types.TimelineRun = {
		id = describeRun(timeline, player),
		timeline = timeline,
		player = player,
		phase = if timeline.delay > 0 then "Delay" else "Frames",
		nextIndex = 1,
		cycleStart = self._clock(),
		timeOffset = 0,
		isPaused = false,
		pausedAt = 0,
		conditionalFailed = false,
	}

	registerRun(self, run)
	self._scheduler:Wake()
	return run
end

function TimelineRunner.IsRunning(self: TimelineRunner, timeline: Types.TimelineConfig, player: Player?): boolean
	return findRun(self, timeline, player) ~= nil
end

function TimelineRunner.Pause(self: TimelineRunner, timeline: Types.TimelineConfig, player: Player?)
	local run = findRun(self, timeline, player)
	if not run or run.isPaused then
		return
	end

	run.isPaused = true
	run.pausedAt = self._clock()
end

function TimelineRunner.Resume(self: TimelineRunner, timeline: Types.TimelineConfig, player: Player?)
	local run = findRun(self, timeline, player)
	if not run or not run.isPaused then
		return
	end

	run.timeOffset += self._clock() - run.pausedAt
	run.isPaused = false
end

function TimelineRunner.PauseAll(self: TimelineRunner)
	local now = self._clock()
	for run in self._activeRuns do
		if not run.isPaused then
			run.isPaused = true
			run.pausedAt = now
		end
	end
	self._allPaused = true
end

function TimelineRunner.ResumeAll(self: TimelineRunner)
	local now = self._clock()
	for run in self._activeRuns do
		if run.isPaused then
			run.timeOffset += now - run.pausedAt
			run.isPaused = false
		end
	end
	self._allPaused = false
end

function TimelineRunner.IsPaused(self: TimelineRunner): boolean
	return self._allPaused
end

function TimelineRunner.Stop(self: TimelineRunner, timeline: Types.TimelineConfig, player: Player?)
	local run = findRun(self, timeline, player)
	if run then
		unregisterRun(self, run)
	end
end

-- Used when a player leaves so their per-player runs do not linger
function TimelineRunner.CancelPlayer(self: TimelineRunner, player: Player)
	local runsForPlayer = self._playerRuns[player]
	if not runsForPlayer then
		return
	end

	local doomed: { Types.TimelineRun } = {}
	for _, run in runsForPlayer do
		table.insert(doomed, run)
	end
	for _, run in doomed do
		unregisterRun(self, run)
	end
end

function TimelineRunner.StopAll(self: TimelineRunner)
	-- Bumping the epoch voids chained starts that were deferred before the stop
	self._epoch += 1
	self._scheduler:Sleep()

	table.clear(self._activeRuns)
	table.clear(self._globalRuns)
	table.clear(self._playerRuns)
	self._activeCount = 0
	self._allPaused = false

	local onStopped = self._onStopped
	if onStopped then
		runHook("onStopped", onStopped)
	end
end

function TimelineRunner.Destroy(self: TimelineRunner)
	if self._destroyed then
		return
	end

	self:StopAll()
	self._destroyed = true
	self._janitor:Destroy()
end

--< EXPORTS >--
return TimelineRunner
