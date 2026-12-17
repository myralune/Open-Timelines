--!strict

--[[
	TouchDetector options
		onTouched       called with a trigger part when the local character overlaps it
		touchTag        CollectionService tag the server puts on trigger parts
		reportInterval  seconds between repeat reports while the character stays inside a part
]]

--< IMPORTS / SERVICES >--
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Constants = require("../Constants")
local Janitor = require("../Util/Janitor")
local TouchProbe = require("../Util/TouchProbe")

--< TYPES / INTERFACES >--
export type TouchDetectorOptions = {
	onTouched: (part: BasePart) -> (),
	touchTag: string?,
	reportInterval: number?,
}

type DetectorFields = {
	_onTouched: (part: BasePart) -> (),
	_touchTag: string,
	_reportInterval: number,
	_janitor: Janitor.Janitor,
	_triggers: { [BasePart]: boolean },
	_lastReported: { [BasePart]: number },
	_overlapParams: OverlapParams,
	_isFilterDirty: boolean,
	_previousPosition: Vector3?,
}

--< STATE / VARIABLES >--
local TouchDetector = {}
TouchDetector.__index = TouchDetector

export type TouchDetector = typeof(setmetatable({} :: DetectorFields, TouchDetector))

--< CORE LOGIC / FUNCTIONS >--
local function rebuildFilter(self: TouchDetector)
	local list: { Instance } = {}
	for part in self._triggers do
		table.insert(list, part)
	end

	self._overlapParams.FilterDescendantsInstances = list
	self._isFilterDirty = false
end

local function addTrigger(self: TouchDetector, instance: Instance)
	if instance:IsA("BasePart") then
		self._triggers[instance] = true
		self._isFilterDirty = true
	end
end

local function removeTrigger(self: TouchDetector, instance: Instance)
	if instance:IsA("BasePart") then
		self._triggers[instance] = nil
		self._lastReported[instance] = nil
		self._isFilterDirty = true
	end
end

-- One spatial query covers every trigger, so cost does not grow with the trigger count
local function step(self: TouchDetector)
	local now = os.clock()

	local root = TouchProbe.getLocalRoot()
	if not root or next(self._triggers) == nil then
		self._previousPosition = nil
		table.clear(self._lastReported)
		return
	end

	if self._isFilterDirty then
		rebuildFilter(self)
	end

	local probeCFrame, probeSize = TouchProbe.getBox(root, self._previousPosition)
	self._previousPosition = root.Position

	local inside: { [BasePart]: boolean } = {}
	for _, part in workspace:GetPartBoundsInBox(probeCFrame, probeSize, self._overlapParams) do
		if not self._triggers[part] or not part.CanTouch then
			continue
		end

		inside[part] = true
		local last = self._lastReported[part]
		if not last or now - last >= self._reportInterval then
			self._lastReported[part] = now
			self._onTouched(part)
		end
	end

	-- Leaving a part forgets it so the next entry reports immediately
	for part in self._lastReported do
		if not inside[part] then
			self._lastReported[part] = nil
		end
	end
end

function TouchDetector.new(options: TouchDetectorOptions): TouchDetector
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include

	local fields: DetectorFields = {
		_onTouched = options.onTouched,
		_touchTag = options.touchTag or Constants.TouchTag,
		_reportInterval = options.reportInterval or Constants.TouchReportInterval,
		_janitor = Janitor.new(),
		_triggers = {},
		_lastReported = {},
		_overlapParams = params,
		_isFilterDirty = true,
		_previousPosition = nil,
	}
	return setmetatable(fields, TouchDetector)
end

function TouchDetector.Start(self: TouchDetector)
	for _, instance in CollectionService:GetTagged(self._touchTag) do
		addTrigger(self, instance)
	end

	self._janitor:Give(CollectionService:GetInstanceAddedSignal(self._touchTag):Connect(function(instance: Instance)
		addTrigger(self, instance)
	end))
	self._janitor:Give(CollectionService:GetInstanceRemovedSignal(self._touchTag):Connect(function(instance: Instance)
		removeTrigger(self, instance)
	end))
	self._janitor:Give(RunService.Heartbeat:Connect(function()
		step(self)
	end))
end

function TouchDetector.Destroy(self: TouchDetector)
	self._janitor:Destroy()
	table.clear(self._triggers)
	table.clear(self._lastReported)
end

--< EXPORTS >--
return TouchDetector
