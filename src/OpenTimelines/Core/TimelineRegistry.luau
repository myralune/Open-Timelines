--!strict

--< IMPORTS / SERVICES >--
local Types = require("../Types")

--< TYPES / INTERFACES >--
type RegistryFields = {
	_all: { Types.TimelineConfig },
	_byInstance: { [Instance]: Types.TimelineConfig },
	_chainedByName: { [string]: { Types.TimelineConfig } },
}

--< CONFIG / CONSTANTS >--
local NO_TIMELINES: { Types.TimelineConfig } = {}

--< STATE / VARIABLES >--
local TimelineRegistry = {}
TimelineRegistry.__index = TimelineRegistry

export type TimelineRegistry = typeof(setmetatable({} :: RegistryFields, TimelineRegistry))

--< CORE LOGIC / FUNCTIONS >--
function TimelineRegistry.new(timelines: { Types.TimelineConfig }?): TimelineRegistry
	local fields: RegistryFields = {
		_all = {},
		_byInstance = {},
		_chainedByName = {},
	}
	local registry = setmetatable(fields, TimelineRegistry)

	if timelines then
		for _, timeline in timelines do
			registry:Add(timeline)
		end
	end

	return registry
end

function TimelineRegistry.Add(self: TimelineRegistry, timeline: Types.TimelineConfig)
	if self._byInstance[timeline.instance] then
		return
	end

	table.insert(self._all, timeline)
	self._byInstance[timeline.instance] = timeline

	local chainedFrom = timeline.triggerTimeline
	if chainedFrom then
		local chained = self._chainedByName[chainedFrom]
		if not chained then
			chained = {}
			self._chainedByName[chainedFrom] = chained
		end
		table.insert(chained, timeline)
	end
end

function TimelineRegistry.GetAll(self: TimelineRegistry): { Types.TimelineConfig }
	return self._all
end

function TimelineRegistry.GetByInstance(self: TimelineRegistry, instance: Instance): Types.TimelineConfig?
	return self._byInstance[instance]
end

-- Names are not unique, so every timeline chained to a completed name starts
function TimelineRegistry.GetChainedAfter(self: TimelineRegistry, completedName: string): { Types.TimelineConfig }
	return self._chainedByName[completedName] or NO_TIMELINES
end

function TimelineRegistry.Clear(self: TimelineRegistry)
	table.clear(self._all)
	table.clear(self._byInstance)
	table.clear(self._chainedByName)
end

--< EXPORTS >--
return TimelineRegistry
