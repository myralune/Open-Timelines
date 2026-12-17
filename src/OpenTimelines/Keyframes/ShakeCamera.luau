--!strict

--< IMPORTS / SERVICES >--
local AttributeReader = require("../Util/AttributeReader")
local CameraService = require("../Client/CameraService")
local Constants = require("../Constants")
local KeyframeTypes = require("./KeyframeTypes")
local Types = require("../Types")

--< CORE LOGIC / FUNCTIONS >--
local function marshal(xframe: Types.XFrameConfig, _scope: Types.Scope): KeyframeTypes.Payload?
	local instance = xframe.instance

	return {
		length = math.clamp(AttributeReader.readNumber(instance, "XFrame_Length") or 0, 0, Constants.MaxShakeLength),
		intensity = AttributeReader.readNumber(instance, "Intensity") or 1,
	}
end

local function runClient(payload: KeyframeTypes.Payload)
	local length = payload.length
	local intensity = payload.intensity

	if typeof(length) == "number" and typeof(intensity) == "number" then
		CameraService.shared():Shake(intensity, math.min(length, Constants.MaxShakeLength))
	end
end

local definition: KeyframeTypes.KeyframeDefinition = {
	name = "ShakeCamera",
	marshal = marshal,
	runClient = runClient,
}

--< EXPORTS >--
return definition
