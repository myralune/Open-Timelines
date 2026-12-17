--!strict

--< IMPORTS / SERVICES >--
local Debris = game:GetService("Debris")

local AttributeReader = require("../Util/AttributeReader")
local KeyframeTypes = require("./KeyframeTypes")
local Types = require("../Types")

--< CONFIG / CONSTANTS >--
local DEFAULT_VOLUME = 0.5
local DEFAULT_PITCH = 1
local SOUND_LIFETIME_SECONDS = 300

--< CORE LOGIC / FUNCTIONS >--
local function toAssetUrl(soundId: unknown): string?
	if typeof(soundId) == "number" then
		return `rbxassetid://{soundId}`
	end
	if typeof(soundId) ~= "string" or soundId == "" then
		return nil
	end
	return if tonumber(soundId) then `rbxassetid://{soundId}` else soundId
end

local function marshal(xframe: Types.XFrameConfig, _scope: Types.Scope): KeyframeTypes.Payload?
	local instance = xframe.instance
	local soundId: unknown = instance:GetAttribute("SoundId")
	if toAssetUrl(soundId) == nil then
		return nil
	end

	return {
		location = instance.Value,
		soundId = soundId,
		volume = AttributeReader.readNumber(instance, "Volume") or DEFAULT_VOLUME,
		pitch = AttributeReader.readNumber(instance, "Pitch") or DEFAULT_PITCH,
	}
end

local function runClient(payload: KeyframeTypes.Payload)
	local url = toAssetUrl(payload.soundId)
	local camera = workspace.CurrentCamera
	if not url or not camera then
		return
	end

	local location = payload.location
	local volume = payload.volume
	local pitch = payload.pitch

	local sound = Instance.new("Sound")
	sound.SoundId = url
	sound.Volume = if typeof(volume) == "number" then volume else DEFAULT_VOLUME
	sound.PlaybackSpeed = if typeof(pitch) == "number" then pitch else DEFAULT_PITCH
	sound.Parent = if typeof(location) == "Instance" then location else camera

	sound.Ended:Once(function()
		sound:Destroy()
	end)
	Debris:AddItem(sound, SOUND_LIFETIME_SECONDS)
	sound:Play()
end

local definition: KeyframeTypes.KeyframeDefinition = {
	name = "Sound",
	marshal = marshal,
	runClient = runClient,
}

--< EXPORTS >--
return definition
