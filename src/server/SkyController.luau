--!strict
-- Applies VibrantDay / MeteorChaos skyboxes from GameConfig.Assets.Sky.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local SkyController = {}

local ACTIVE_SKY_NAME_ATTR = "ActiveSkyPreset"

local function isLive(assetId: string?): boolean
	return GameConfig.IsLiveAssetId(assetId)
end

local function applyFaces(sky: Sky, faces: { [string]: string }?)
	if type(faces) ~= "table" then
		return
	end
	if isLive(faces.SkyboxBk) then
		sky.SkyboxBk = faces.SkyboxBk
	end
	if isLive(faces.SkyboxDn) then
		sky.SkyboxDn = faces.SkyboxDn
	end
	if isLive(faces.SkyboxFt) then
		sky.SkyboxFt = faces.SkyboxFt
	end
	if isLive(faces.SkyboxLf) then
		sky.SkyboxLf = faces.SkyboxLf
	end
	if isLive(faces.SkyboxRt) then
		sky.SkyboxRt = faces.SkyboxRt
	end
	if isLive(faces.SkyboxUp) then
		sky.SkyboxUp = faces.SkyboxUp
	end
end

function SkyController.ApplyPreset(presetName: string)
	local assets = GameConfig.Assets
	local skyAssets = if type(assets) == "table" then assets.Sky else nil
	local faces = if type(skyAssets) == "table" then skyAssets[presetName] else nil

	local existing = Lighting:FindFirstChildOfClass("Sky")
	if existing then
		existing:Destroy()
	end

	local sky = Instance.new("Sky")
	sky.Name = if presetName == "MeteorChaos" then "MeteorChaosSky" else "VibrantDaySky"
	applyFaces(sky, faces)
	sky.Parent = Lighting
	ReplicatedStorage:SetAttribute(ACTIVE_SKY_NAME_ATTR, presetName)
end

function SkyController.ApplyVibrantDay()
	SkyController.ApplyPreset("VibrantDay")
end

function SkyController.ApplyMeteorChaos()
	SkyController.ApplyPreset("MeteorChaos")
end

function SkyController.GetActivePreset(): string
	local value = ReplicatedStorage:GetAttribute(ACTIVE_SKY_NAME_ATTR)
	return if type(value) == "string" and value ~= "" then value else "VibrantDay"
end

return SkyController
