--!strict

--< IMPORTS / SERVICES >--
local Players = game:GetService("Players")

local Constants = require("../Constants")

--< CORE LOGIC / FUNCTIONS >--
local TouchProbe = {}

local VERTICAL_SWEEP_THRESHOLD = 0.99

function TouchProbe.getRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function TouchProbe.getLocalRoot(): BasePart?
	return TouchProbe.getRoot(Players.LocalPlayer :: Player)
end

-- Stretches the probe over the path travelled since the last sample so fast movement cannot skip a thin trigger
function TouchProbe.getBox(root: BasePart, previousPosition: Vector3?): (CFrame, Vector3)
	local probeSize = Constants.TouchProbeSize
	if previousPosition == nil then
		return root.CFrame, probeSize
	end

	local current = root.Position
	local travelled = (current - previousPosition).Magnitude
	-- Beyond the max distance the move was a teleport, which must not trigger everything on the way
	if travelled < Constants.TouchSweepMinDistance or travelled > Constants.TouchSweepMaxDistance then
		return root.CFrame, probeSize
	end

	local direction = (current - previousPosition) / travelled
	local upVector = if math.abs(direction.Y) > VERTICAL_SWEEP_THRESHOLD then Vector3.xAxis else Vector3.yAxis
	local center = previousPosition:Lerp(current, 0.5)
	return CFrame.lookAt(center, center + direction, upVector), Vector3.new(probeSize.X, probeSize.Y, probeSize.Z + travelled)
end

--< EXPORTS >--
return TouchProbe
