--!strict
-- Constrained lane path: each piece steps off the last tip (Forward / Left / Right / Up / Down).
-- Shared by server rebuild/place bounds and client ghost preview.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local PieceSpecs = require(ReplicatedStorage.Shared.PieceSpecs)

export type Facing = "N" | "E" | "S" | "W"
export type Turn = "Forward" | "Left" | "Right" | "Up" | "Down"

export type NodePose = {
	Tip: Vector3,
	Facing: Facing,
	Turn: Turn,
	Yaw: number,
}

local LanePath = {}

local FACING_ORDER: { Facing } = { "N", "E", "S", "W" }

local FACING_VEC: { [Facing]: Vector3 } = {
	N = Vector3.new(0, 0, 1),
	E = Vector3.new(1, 0, 0),
	S = Vector3.new(0, 0, -1),
	W = Vector3.new(-1, 0, 0),
}

local FACING_YAW: { [Facing]: number } = {
	-- Look along facing (+Z = N) for platform alignment
	N = 0,
	E = math.rad(-90),
	S = math.rad(180),
	W = math.rad(90),
}

local VALID_TURN: { [string]: Turn } = {
	Forward = "Forward",
	Left = "Left",
	Right = "Right",
	Up = "Up",
	Down = "Down",
}

function LanePath.GetTurns(): { Turn }
	return { "Forward", "Left", "Right", "Up", "Down" }
end

function LanePath.NormalizeTurn(raw: any): Turn
	if type(raw) == "string" then
		local hit = VALID_TURN[raw]
		if hit then
			return hit
		end
	end
	return "Forward"
end

function LanePath.DefaultFacing(): Facing
	return if GameConfig.GetLaneRunSign() >= 0 then "N" else "S"
end

function LanePath.FacingVector(facing: Facing): Vector3
	return FACING_VEC[facing] or FACING_VEC.N
end

function LanePath.YawForFacing(facing: Facing): number
	return FACING_YAW[facing] or 0
end

function LanePath.CFrameAt(tip: Vector3, facing: Facing, yOffset: number): CFrame
	local pos = tip + Vector3.new(0, yOffset, 0)
	local look = LanePath.FacingVector(facing)
	-- lookAt aligns LookVector with path facing (conveyors / gates push forward)
	return CFrame.lookAt(pos, pos + look)
end

local function facingIndex(facing: Facing): number
	for i, key in ipairs(FACING_ORDER) do
		if key == facing then
			return i
		end
	end
	return 1
end

function LanePath.RotateFacing(facing: Facing, turn: Turn): Facing
	if turn == "Left" then
		local idx = facingIndex(facing) - 1
		if idx < 1 then
			idx = 4
		end
		return FACING_ORDER[idx]
	elseif turn == "Right" then
		local idx = facingIndex(facing) + 1
		if idx > 4 then
			idx = 1
		end
		return FACING_ORDER[idx]
	end
	return facing
end

function LanePath.GetSpacing(): (number, number)
	local layout = GameConfig.ObbyLayout
	local spacingZ = if type(layout) == "table" then (tonumber(layout.PieceSpacingZ) or 16) else 16
	local spacingY = if type(layout) == "table" then (tonumber(layout.PieceSpacingY) or 8) else 8
	return spacingZ, spacingY
end

function LanePath.GetPlotLimits(): (number, number, number, number)
	local layout = GameConfig.ObbyLayout
	local halfX = if type(layout) == "table" then (tonumber(layout.PlotHalfX) or 12) else 12
	local maxDepth = if type(layout) == "table" then (tonumber(layout.PlotMaxDepth) or 720) else 720
	local maxH = if type(layout) == "table" then (tonumber(layout.PlotMaxHeight) or 72) else 72
	local minH = if type(layout) == "table" then (tonumber(layout.PlotMinHeight) or -16) else -16
	return halfX, maxDepth, maxH, minH
end

function LanePath.Step(tip: Vector3, facing: Facing, turn: Turn): (Vector3, Facing)
	turn = LanePath.NormalizeTurn(turn)
	local spacingZ, spacingY = LanePath.GetSpacing()
	local nextFacing = facing
	if turn == "Left" or turn == "Right" then
		nextFacing = LanePath.RotateFacing(facing, turn)
	end
	local horiz = LanePath.FacingVector(nextFacing) * spacingZ
	local vert = 0
	if turn == "Up" then
		vert = spacingY
	elseif turn == "Down" then
		vert = -spacingY
	end
	local nextTip = tip + horiz + Vector3.new(0, vert, 0)
	return nextTip, nextFacing
end

function LanePath.IsTipInPlot(origin: Vector3, tip: Vector3): boolean
	local halfX, maxDepth, maxH, minH = LanePath.GetPlotLimits()
	local delta = tip - origin
	if math.abs(delta.X) > halfX + 0.05 then
		return false
	end
	if math.abs(delta.Z) > maxDepth + 0.05 then
		return false
	end
	if delta.Y > maxH + 0.05 or delta.Y < minH - 0.05 then
		return false
	end
	return true
end

function LanePath.SegmentTurn(segment: any): Turn
	if type(segment) == "table" then
		return LanePath.NormalizeTurn(segment.Turn)
	end
	return "Forward"
end

-- Walk segments from start pad tip (= origin). Returns poses[i] for each piece + final tip/facing after last.
function LanePath.Compute(origin: Vector3, segments: { any }): ({ NodePose }, Vector3, Facing)
	local tip = origin
	local facing = LanePath.DefaultFacing()
	local poses: { NodePose } = {}
	if type(segments) ~= "table" then
		return poses, tip, facing
	end
	for _, segment in ipairs(segments) do
		local turn = LanePath.SegmentTurn(segment)
		local nextTip, nextFacing = LanePath.Step(tip, facing, turn)
		tip = nextTip
		facing = nextFacing
		table.insert(poses, {
			Tip = tip,
			Facing = facing,
			Turn = turn,
			Yaw = LanePath.YawForFacing(facing),
		})
	end
	return poses, tip, facing
end

function LanePath.PieceWorldCFrame(tip: Vector3, facing: Facing, pieceType: string): CFrame
	local spec = PieceSpecs[pieceType] or PieceSpecs.StoneBlock
	local yOff = if spec then spec.YOffset else 0.6
	return LanePath.CFrameAt(tip, facing, yOff)
end

function LanePath.FinishCFrame(tip: Vector3, facing: Facing): CFrame
	local nextTip, nextFacing = LanePath.Step(tip, facing, "Forward")
	return LanePath.CFrameAt(nextTip, nextFacing, 1.25)
end

function LanePath.NextTurnAfter(current: Turn): Turn
	local turns = LanePath.GetTurns()
	local idx = 1
	for i, t in ipairs(turns) do
		if t == current then
			idx = i
			break
		end
	end
	local nextIdx = idx + 1
	if nextIdx > #turns then
		nextIdx = 1
	end
	return turns[nextIdx]
end

return LanePath
