--!strict

--< IMPORTS / SERVICES >--
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

--< TYPES / INTERFACES >--
export type SetCameraRequest = {
	target: BasePart?,
	length: number,
	cframe: CFrame,
	relativeToSubject: boolean,
	enabled: boolean,
	disableOnEnd: boolean,
}

type CameraServiceFields = {
	_generation: number,
	_originalCameraType: Enum.CameraType?,
	_isCameraBound: boolean,
	_isShakeBound: boolean,
	_ownsCamera: boolean,
}

--< CONFIG / CONSTANTS >--
local CAMERA_BINDING = "OpenTimelinesCamera"
local SHAKE_BINDING = "OpenTimelinesShake"
local CAMERA_PRIORITY = Enum.RenderPriority.Camera.Value + 1
local SHAKE_PRIORITY = Enum.RenderPriority.Camera.Value + 2
local SHAKE_SPEED = 35
local LOOK_AT_HEIGHT = Vector3.new(0, 1.5, 0)
local RESET_DISTANCE = 1

--< STATE / VARIABLES >--
local CameraService = {}
CameraService.__index = CameraService

export type CameraService = typeof(setmetatable({} :: CameraServiceFields, CameraService))

local sharedInstance: CameraService? = nil

--< CORE LOGIC / FUNCTIONS >--
local function getCamera(): Camera?
	return workspace.CurrentCamera
end

local function getCharacterParts(): (Humanoid?, BasePart?)
	local player = Players.LocalPlayer :: Player
	local character = player.Character
	if not character then
		return nil, nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	return humanoid, if root and root:IsA("BasePart") then root else nil
end

function CameraService.new(): CameraService
	local fields: CameraServiceFields = {
		_generation = 0,
		_originalCameraType = nil,
		_isCameraBound = false,
		_isShakeBound = false,
		_ownsCamera = false,
	}
	return setmetatable(fields, CameraService)
end

function CameraService.shared(): CameraService
	if not sharedInstance then
		sharedInstance = CameraService.new()
	end
	return sharedInstance :: CameraService
end

local function unbindCamera(self: CameraService)
	if self._isCameraBound then
		self._isCameraBound = false
		RunService:UnbindFromRenderStep(CAMERA_BINDING)
	end
end

local function restoreCamera(self: CameraService)
	unbindCamera(self)
	self._ownsCamera = false

	local camera = getCamera()
	if not camera then
		return
	end

	local humanoid, root = getCharacterParts()
	camera.CameraSubject = humanoid
	camera.CameraType = self._originalCameraType or Enum.CameraType.Custom
	if root then
		camera.CFrame = root.CFrame - root.CFrame.LookVector.Unit * RESET_DISTANCE
	end
end

local function computeGoalCFrame(request: SetCameraRequest): CFrame?
	local subject = request.target
	local lookAt: Vector3

	if subject and subject.Parent then
		lookAt = subject.Position
	else
		local _, root = getCharacterParts()
		if not root then
			return nil
		end
		lookAt = root.Position + LOOK_AT_HEIGHT
	end

	local position = if request.relativeToSubject then lookAt + request.cframe.Position else request.cframe.Position
	if (position - lookAt).Magnitude > 0.001 then
		return CFrame.lookAt(position, lookAt) * request.cframe.Rotation
	end
	return CFrame.new(position) * request.cframe.Rotation
end

function CameraService.SetCamera(self: CameraService, request: SetCameraRequest)
	self._generation += 1
	local generation = self._generation
	unbindCamera(self)

	local camera = getCamera()
	if not camera then
		return
	end

	if not request.enabled then
		restoreCamera(self)
		return
	end

	if self._originalCameraType == nil then
		local current = camera.CameraType
		self._originalCameraType = if current == Enum.CameraType.Scriptable then Enum.CameraType.Custom else current
	end

	local humanoid = getCharacterParts()
	camera.CameraSubject = request.target or humanoid
	camera.CameraType = Enum.CameraType.Scriptable

	self._isCameraBound = true
	self._ownsCamera = true
	RunService:BindToRenderStep(CAMERA_BINDING, CAMERA_PRIORITY, function()
		local goal = computeGoalCFrame(request)
		if not goal then
			restoreCamera(self)
			return
		end

		-- Reasserted every frame in case another script changes the camera type
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = goal
	end)

	if request.disableOnEnd and request.length > 0 then
		task.delay(request.length, function()
			if self._generation == generation then
				restoreCamera(self)
			end
		end)
	end
end

function CameraService.StopShake(self: CameraService)
	if self._isShakeBound then
		self._isShakeBound = false
		RunService:UnbindFromRenderStep(SHAKE_BINDING)
	end
end

-- Offset magnitude is in studs and fades out linearly over the shake length
function CameraService.Shake(self: CameraService, intensity: number, length: number)
	self:StopShake()
	if intensity <= 0 or length <= 0 then
		return
	end

	local startTime = os.clock()
	local seed = math.random() * 1000

	self._isShakeBound = true
	RunService:BindToRenderStep(SHAKE_BINDING, SHAKE_PRIORITY, function()
		local camera = getCamera()
		local elapsed = os.clock() - startTime
		if not camera or elapsed >= length then
			self:StopShake()
			return
		end

		local falloff = 1 - elapsed / length
		local time = elapsed * SHAKE_SPEED
		local offset = Vector3.new(
			math.noise(time, seed, 0),
			math.noise(seed, time, 0),
			math.noise(0, seed, time)
		) * 2 * intensity * falloff

		camera.CFrame *= CFrame.new(offset)
	end)
end

-- Leaves the camera alone unless a SetCamera took it over, so host cameras are not disturbed
function CameraService.Reset(self: CameraService)
	self._generation += 1
	self:StopShake()
	if self._ownsCamera then
		restoreCamera(self)
	end
end

--< EXPORTS >--
return CameraService
