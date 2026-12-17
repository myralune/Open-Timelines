--!strict

--< IMPORTS / SERVICES >--
local AttributeReader = require("../Util/AttributeReader")
local CameraService = require("../Client/CameraService")
local KeyframeTypes = require("./KeyframeTypes")
local Types = require("../Types")

--< CORE LOGIC / FUNCTIONS >--
local function marshal(xframe: Types.XFrameConfig, _scope: Types.Scope): KeyframeTypes.Payload?
	local instance = xframe.instance
	local value = instance.Value
	local camInfo: unknown = instance:GetAttribute("CamInfo")

	return {
		target = if value and value:IsA("BasePart") then value else nil,
		length = AttributeReader.readNumber(instance, "XFrame_Length") or 0,
		cframe = if typeof(camInfo) == "CFrame" then camInfo else CFrame.identity,
		relativeToSubject = instance:GetAttribute("RelativeToSubject") == true,
		enabled = instance:GetAttribute("Enabled") == true,
		disableOnEnd = instance:GetAttribute("DisableOnEnd") == true,
	}
end

local function asBasePart(value: unknown): BasePart?
	if typeof(value) == "Instance" and value:IsA("BasePart") then
		return value
	end
	return nil
end

local function runClient(payload: KeyframeTypes.Payload)
	local cframe = payload.cframe
	local length = payload.length

	CameraService.shared():SetCamera({
		target = asBasePart(payload.target),
		length = if typeof(length) == "number" then length else 0,
		cframe = if typeof(cframe) == "CFrame" then cframe else CFrame.identity,
		relativeToSubject = payload.relativeToSubject == true,
		enabled = payload.enabled == true,
		disableOnEnd = payload.disableOnEnd == true,
	})
end

local function resetClient()
	CameraService.shared():Reset()
end

local definition: KeyframeTypes.KeyframeDefinition = {
	name = "SetCamera",
	marshal = marshal,
	runClient = runClient,
	resetClient = resetClient,
}

--< EXPORTS >--
return definition
