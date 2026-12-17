--!strict

--< IMPORTS / SERVICES >--
local AlertPresenter = require("../Client/AlertPresenter")
local AttributeReader = require("../Util/AttributeReader")
local Constants = require("../Constants")
local KeyframeTypes = require("./KeyframeTypes")
local TextFilter = require("../Util/TextFilter")
local Types = require("../Types")

--< CORE LOGIC / FUNCTIONS >--
local function marshal(xframe: Types.XFrameConfig, _scope: Types.Scope): KeyframeTypes.Payload?
	local instance = xframe.instance
	local message = AttributeReader.readString(instance, "Message")
	if not message then
		return nil
	end

	local color: unknown = instance:GetAttribute("Color")
	local length = AttributeReader.readNumber(instance, "XFrame_Length") or Constants.DefaultAlertLength

	return {
		message = message,
		color = if typeof(color) == "Color3" then color else Color3.new(1, 1, 1),
		length = math.clamp(length, 0, Constants.MaxAlertLength),
	}
end

-- Yields on the filter; a message the filter alters or rejects is never shown
local function prepareForPlayer(payload: KeyframeTypes.Payload, player: Player): KeyframeTypes.Payload?
	local message = payload.message
	if typeof(message) ~= "string" then
		return nil
	end

	local filtered = TextFilter.filterForBroadcast(message, player)
	if not filtered then
		return nil
	end

	local prepared = table.clone(payload)
	prepared.message = filtered
	return prepared
end

local function runClient(payload: KeyframeTypes.Payload)
	local message = payload.message
	local color = payload.color
	local length = payload.length

	if typeof(message) ~= "string" then
		return
	end

	AlertPresenter.show(
		message,
		if typeof(color) == "Color3" then color else Color3.new(1, 1, 1),
		if typeof(length) == "number" then math.min(length, Constants.MaxAlertLength) else Constants.DefaultAlertLength
	)
end

local definition: KeyframeTypes.KeyframeDefinition = {
	name = "Alert",
	marshal = marshal,
	prepareForPlayer = prepareForPlayer,
	runClient = runClient,
}

--< EXPORTS >--
return definition
