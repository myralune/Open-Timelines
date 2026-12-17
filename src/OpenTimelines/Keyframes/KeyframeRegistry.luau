--!strict

--< IMPORTS / SERVICES >--
local Alert = require("./Alert")
local Conditional = require("./Conditional")
local KeyframeTypes = require("./KeyframeTypes")
local MovePart = require("./MovePart")
local SetCamera = require("./SetCamera")
local SetHumanoid = require("./SetHumanoid")
local SetProperties = require("./SetProperties")
local SetWaterState = require("./SetWaterState")
local ShakeCamera = require("./ShakeCamera")
local Sound = require("./Sound")
local Teleport = require("./Teleport")

--< CONFIG / CONSTANTS >--
local DEFINITIONS: { [string]: KeyframeTypes.KeyframeDefinition } = {
	SetWaterState = SetWaterState,
	SetProperties = SetProperties,
	Conditional = Conditional,
	SetHumanoid = SetHumanoid,
	Teleport = Teleport,
	SetCamera = SetCamera,
	ShakeCamera = ShakeCamera,
	Alert = Alert,

	Tween = SetProperties,
	MovePart = MovePart,
	Sound = Sound,
}

table.freeze(DEFINITIONS)

--< CORE LOGIC / FUNCTIONS >--
local KeyframeRegistry = {}

function KeyframeRegistry.get(functionName: string): KeyframeTypes.KeyframeDefinition?
	return DEFINITIONS[functionName]
end

-- Called on clients when the server stops all timelines
function KeyframeRegistry.resetClient()
	for _, definition in DEFINITIONS do
		local reset = definition.resetClient
		if reset then
			reset()
		end
	end
end

--< EXPORTS >--
return KeyframeRegistry
