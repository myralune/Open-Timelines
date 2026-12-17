--!strict

--[[
	TimelinesClient.new(options):Start() receives timeline effects and reports touches to the server.
		alertHandler     replaces the default alert banner UI
		reportInterval   seconds between repeat touch reports while standing inside a trigger
		mapEnvironment   true shows the running map's Settings.Lighting and Settings.MapUI, as FE2 does
]]

--< IMPORTS / SERVICES >--
local AlertPresenter = require("./AlertPresenter")
local ClientBridge = require("./ClientBridge")
local Janitor = require("../Util/Janitor")
local MapEnvironment = require("./MapEnvironment")
local TouchDetector = require("./TouchDetector")

--< TYPES / INTERFACES >--
export type TimelinesClientOptions = {
	alertHandler: AlertPresenter.AlertHandler?,
	reportInterval: number?,
	mapEnvironment: boolean?,
}

type ClientFields = {
	_options: TimelinesClientOptions,
	_janitor: Janitor.Janitor,
	_started: boolean,
}

--< STATE / VARIABLES >--
local TimelinesClient = {}
TimelinesClient.__index = TimelinesClient

export type TimelinesClient = typeof(setmetatable({} :: ClientFields, TimelinesClient))

--< CORE LOGIC / FUNCTIONS >--
function TimelinesClient.new(options: TimelinesClientOptions?): TimelinesClient
	local fields: ClientFields = {
		_options = options or {},
		_janitor = Janitor.new(),
		_started = false,
	}
	return setmetatable(fields, TimelinesClient)
end

-- Yields until the server bridge exists
function TimelinesClient.Start(self: TimelinesClient)
	if self._started then
		return
	end
	self._started = true

	local options = self._options
	if options.alertHandler then
		AlertPresenter.setHandler(options.alertHandler)
	end

	local bridge = ClientBridge.new()
	self._janitor:Give(function()
		bridge:Destroy()
	end)

	local detector = TouchDetector.new({
		onTouched = function(part: BasePart)
			bridge:ReportTouch(part)
		end,
		reportInterval = options.reportInterval,
	})
	detector:Start()
	self._janitor:Give(function()
		detector:Destroy()
	end)

	if options.mapEnvironment then
		local environment = MapEnvironment.new()
		self._janitor:Give(function()
			environment:Destroy()
		end)
		task.spawn(function()
			environment:Start()
		end)
	end
end

function TimelinesClient.Destroy(self: TimelinesClient)
	self._janitor:Destroy()
end

--< EXPORTS >--
return TimelinesClient
