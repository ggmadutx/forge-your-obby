--!strict
-- Tweened world moods: day cycle + chaos overrides. Skyboxes from GameConfig.Assets.Sky.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local SkyController = {}

local ACTIVE_SKY_NAME_ATTR = "ActiveSkyPreset"
local ACTIVE_MOOD_ATTR = "ActiveSkyMood"
local CYCLE_PHASE_ATTR = "SkyCyclePhase"

type MoodDef = {
	ClockTime: number,
	Brightness: number,
	Ambient: Color3,
	OutdoorAmbient: Color3,
	Atmosphere: {
		Density: number,
		Offset: number,
		Color: Color3,
		Decay: Color3,
		Glare: number,
		Haze: number,
	},
	Bloom: { Intensity: number, Size: number, Threshold: number },
	ColorGrade: {
		Saturation: number,
		Contrast: number,
		Brightness: number,
		TintColor: Color3,
	},
	SkyPreset: string,
}

local MOODS: { [string]: MoodDef } = {
	VibrantDay = {
		ClockTime = 14.6,
		Brightness = 1.9,
		Ambient = Color3.fromRGB(118, 112, 108),
		OutdoorAmbient = Color3.fromRGB(168, 162, 148),
		Atmosphere = {
			Density = 0.28,
			Offset = 0.18,
			Color = Color3.fromRGB(232, 228, 218),
			Decay = Color3.fromRGB(178, 168, 152),
			Glare = 0.08,
			Haze = 1.05,
		},
		Bloom = { Intensity = 0.16, Size = 14, Threshold = 1.35 },
		ColorGrade = {
			Saturation = 0.04,
			Contrast = 0.04,
			Brightness = 0.02,
			TintColor = Color3.fromRGB(255, 248, 236),
		},
		SkyPreset = "VibrantDay",
	},
	GoldenHour = {
		ClockTime = 17.4,
		Brightness = 1.55,
		Ambient = Color3.fromRGB(140, 110, 90),
		OutdoorAmbient = Color3.fromRGB(200, 150, 110),
		Atmosphere = {
			Density = 0.34,
			Offset = 0.22,
			Color = Color3.fromRGB(255, 210, 160),
			Decay = Color3.fromRGB(200, 120, 80),
			Glare = 0.18,
			Haze = 1.4,
		},
		Bloom = { Intensity = 0.28, Size = 18, Threshold = 1.15 },
		ColorGrade = {
			Saturation = 0.12,
			Contrast = 0.06,
			Brightness = 0.0,
			TintColor = Color3.fromRGB(255, 230, 200),
		},
		SkyPreset = "VibrantDay",
	},
	Night = {
		ClockTime = 21.8,
		Brightness = 0.55,
		Ambient = Color3.fromRGB(48, 54, 78),
		OutdoorAmbient = Color3.fromRGB(62, 72, 110),
		Atmosphere = {
			Density = 0.42,
			Offset = 0.12,
			Color = Color3.fromRGB(90, 100, 140),
			Decay = Color3.fromRGB(40, 48, 80),
			Glare = 0.02,
			Haze = 1.8,
		},
		Bloom = { Intensity = 0.22, Size = 20, Threshold = 0.95 },
		ColorGrade = {
			Saturation = -0.04,
			Contrast = 0.08,
			Brightness = -0.04,
			TintColor = Color3.fromRGB(200, 210, 255),
		},
		SkyPreset = "VibrantDay",
	},
	MeteorChaos = {
		ClockTime = 0.35,
		Brightness = 0.7,
		Ambient = Color3.fromRGB(70, 40, 110),
		OutdoorAmbient = Color3.fromRGB(100, 55, 140),
		Atmosphere = {
			Density = 0.5,
			Offset = 0.08,
			Color = Color3.fromRGB(140, 80, 200),
			Decay = Color3.fromRGB(90, 30, 60),
			Glare = 0.25,
			Haze = 2.4,
		},
		Bloom = { Intensity = 0.45, Size = 24, Threshold = 0.75 },
		ColorGrade = {
			Saturation = 0.18,
			Contrast = 0.12,
			Brightness = -0.02,
			TintColor = Color3.fromRGB(230, 180, 255),
		},
		SkyPreset = "MeteorChaos",
	},
	TrophyFrenzy = {
		ClockTime = 16.2,
		Brightness = 2.15,
		Ambient = Color3.fromRGB(150, 130, 70),
		OutdoorAmbient = Color3.fromRGB(220, 190, 90),
		Atmosphere = {
			Density = 0.3,
			Offset = 0.2,
			Color = Color3.fromRGB(255, 230, 140),
			Decay = Color3.fromRGB(210, 150, 60),
			Glare = 0.22,
			Haze = 1.2,
		},
		Bloom = { Intensity = 0.35, Size = 22, Threshold = 1.0 },
		ColorGrade = {
			Saturation = 0.2,
			Contrast = 0.1,
			Brightness = 0.05,
			TintColor = Color3.fromRGB(255, 236, 160),
		},
		SkyPreset = "VibrantDay",
	},
}

local PHASE_ORDER = { "Day", "GoldenHour", "Night" }
local PHASE_MOOD = {
	Day = "VibrantDay",
	GoldenHour = "GoldenHour",
	Night = "Night",
}

local atmosphere: Atmosphere? = nil
local bloom: BloomEffect? = nil
local colorGrade: ColorCorrectionEffect? = nil

local activeTweens: { Tween } = {}
local skySwapGeneration = 0
local cycleToken = 0
local cycleRunning = false
local chaosHold = false
local currentMood = "VibrantDay"
local currentSkyPreset = ""
local cyclePhaseIndex = 1 -- 1=Day, 2=Golden, 3=Night
local phaseElapsed = 0
local bootstrapped = false

local function isLive(assetId: string?): boolean
	return GameConfig.IsLiveAssetId(assetId)
end

local function cancelTweens()
	for _, tw in ipairs(activeTweens) do
		tw:Cancel()
	end
	table.clear(activeTweens)
end

local function trackTween(tw: Tween)
	table.insert(activeTweens, tw)
	tw:Play()
end

local function applySkyFaces(presetName: string)
	if currentSkyPreset == presetName and Lighting:FindFirstChildOfClass("Sky") then
		ReplicatedStorage:SetAttribute(ACTIVE_SKY_NAME_ATTR, presetName)
		return
	end
	local assets = GameConfig.Assets
	local skyAssets = if type(assets) == "table" then assets.Sky else nil
	local faces = if type(skyAssets) == "table" then skyAssets[presetName] else nil

	local existing = Lighting:FindFirstChildOfClass("Sky")
	if existing then
		existing:Destroy()
	end

	local sky = Instance.new("Sky")
	sky.Name = if presetName == "MeteorChaos" then "MeteorChaosSky" else "VibrantDaySky"
	if type(faces) == "table" then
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
	sky.Parent = Lighting
	currentSkyPreset = presetName
	ReplicatedStorage:SetAttribute(ACTIVE_SKY_NAME_ATTR, presetName)
end

local function ensureFx()
	if not atmosphere or not atmosphere.Parent then
		local old = Lighting:FindFirstChild("WorldAtmosphere")
		if old then
			old:Destroy()
		end
		local a = Instance.new("Atmosphere")
		a.Name = "WorldAtmosphere"
		a.Parent = Lighting
		atmosphere = a
	end
	if not bloom or not bloom.Parent then
		local old = Lighting:FindFirstChild("WorldBloom")
		if old then
			old:Destroy()
		end
		local b = Instance.new("BloomEffect")
		b.Name = "WorldBloom"
		b.Parent = Lighting
		bloom = b
	end
	if not colorGrade or not colorGrade.Parent then
		local old = Lighting:FindFirstChild("WorldColorGrade")
		if old then
			old:Destroy()
		end
		local c = Instance.new("ColorCorrectionEffect")
		c.Name = "WorldColorGrade"
		c.Parent = Lighting
		colorGrade = c
	end
end

local function snapMood(mood: MoodDef)
	ensureFx()
	Lighting.ClockTime = mood.ClockTime
	Lighting.Brightness = mood.Brightness
	Lighting.Ambient = mood.Ambient
	Lighting.OutdoorAmbient = mood.OutdoorAmbient
	local a = atmosphere :: Atmosphere
	a.Density = mood.Atmosphere.Density
	a.Offset = mood.Atmosphere.Offset
	a.Color = mood.Atmosphere.Color
	a.Decay = mood.Atmosphere.Decay
	a.Glare = mood.Atmosphere.Glare
	a.Haze = mood.Atmosphere.Haze
	local b = bloom :: BloomEffect
	b.Intensity = mood.Bloom.Intensity
	b.Size = mood.Bloom.Size
	b.Threshold = mood.Bloom.Threshold
	local c = colorGrade :: ColorCorrectionEffect
	c.Saturation = mood.ColorGrade.Saturation
	c.Contrast = mood.ColorGrade.Contrast
	c.Brightness = mood.ColorGrade.Brightness
	c.TintColor = mood.ColorGrade.TintColor
	applySkyFaces(mood.SkyPreset)
end

local function tweenMood(mood: MoodDef, duration: number)
	ensureFx()
	cancelTweens()
	skySwapGeneration += 1
	local swapGen = skySwapGeneration
	local info = TweenInfo.new(math.max(0.05, duration), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	trackTween(TweenService:Create(Lighting, info, {
		ClockTime = mood.ClockTime,
		Brightness = mood.Brightness,
		Ambient = mood.Ambient,
		OutdoorAmbient = mood.OutdoorAmbient,
	}))
	trackTween(TweenService:Create(atmosphere :: Atmosphere, info, {
		Density = mood.Atmosphere.Density,
		Offset = mood.Atmosphere.Offset,
		Color = mood.Atmosphere.Color,
		Decay = mood.Atmosphere.Decay,
		Glare = mood.Atmosphere.Glare,
		Haze = mood.Atmosphere.Haze,
	}))
	trackTween(TweenService:Create(bloom :: BloomEffect, info, {
		Intensity = mood.Bloom.Intensity,
		Size = mood.Bloom.Size,
		Threshold = mood.Bloom.Threshold,
	}))
	trackTween(TweenService:Create(colorGrade :: ColorCorrectionEffect, info, {
		Saturation = mood.ColorGrade.Saturation,
		Contrast = mood.ColorGrade.Contrast,
		Brightness = mood.ColorGrade.Brightness,
		TintColor = mood.ColorGrade.TintColor,
	}))
	task.delay(duration * 0.35, function()
		if swapGen == skySwapGeneration then
			applySkyFaces(mood.SkyPreset)
		end
	end)
end

local function publishMood(name: string)
	currentMood = name
	ReplicatedStorage:SetAttribute(ACTIVE_MOOD_ATTR, name)
	ReplicatedStorage:SetAttribute(CYCLE_PHASE_ATTR, PHASE_ORDER[cyclePhaseIndex] or "Day")
end

function SkyController.ApplyMood(moodName: string, tweenSeconds: number?)
	local mood = MOODS[moodName]
	if not mood then
		mood = MOODS.VibrantDay
		moodName = "VibrantDay"
	end
	ensureFx()
	local dur = if tweenSeconds ~= nil then tweenSeconds else 2.2
	if dur <= 0.05 then
		snapMood(mood)
	else
		tweenMood(mood, dur)
	end
	publishMood(moodName)
end

function SkyController.ApplyPreset(presetName: string)
	if presetName == "MeteorChaos" then
		SkyController.ApplyMood("MeteorChaos", 2.4)
	else
		SkyController.ApplyMood("VibrantDay", 2.0)
	end
end

function SkyController.ApplyVibrantDay()
	SkyController.ApplyMood("VibrantDay", 2.0)
end

function SkyController.ApplyMeteorChaos()
	SkyController.ApplyMood("MeteorChaos", 2.4)
end

function SkyController.ApplyTrophyFrenzy()
	SkyController.ApplyMood("TrophyFrenzy", 2.0)
end

function SkyController.GetActivePreset(): string
	local value = ReplicatedStorage:GetAttribute(ACTIVE_SKY_NAME_ATTR)
	return if type(value) == "string" and value ~= "" then value else "VibrantDay"
end

function SkyController.GetActiveMood(): string
	return currentMood
end

function SkyController.GetCyclePhase(): string
	return PHASE_ORDER[cyclePhaseIndex] or "Day"
end

function SkyController.IsChaosHold(): boolean
	return chaosHold
end

local function readCycleConfig(): (number, number, number, number)
	local cfg = if type(GameConfig.WorldAtmosphere) == "table" then GameConfig.WorldAtmosphere else nil
	local day = if cfg then math.max(60, tonumber(cfg.DaySeconds) or 420) else 420
	local golden = if cfg then math.max(20, tonumber(cfg.GoldenHourSeconds) or 90) else 90
	local night = if cfg then math.max(40, tonumber(cfg.NightSeconds) or 180) else 180
	local tween = if cfg then math.max(0.5, tonumber(cfg.TransitionSeconds) or 2.5) else 2.5
	return day, golden, night, tween
end

local function phaseDuration(phaseIdx: number, daySec: number, goldenSec: number, nightSec: number): number
	if phaseIdx == 2 then
		return goldenSec
	elseif phaseIdx == 3 then
		return nightSec
	end
	return daySec
end

local function runCycleLoop(token: number)
	task.spawn(function()
		while cycleRunning and token == cycleToken do
			while chaosHold and token == cycleToken and cycleRunning do
				task.wait(0.4)
			end
			if token ~= cycleToken or not cycleRunning then
				break
			end

			local daySec, goldenSec, nightSec, tweenSec = readCycleConfig()
			local phaseName = PHASE_ORDER[cyclePhaseIndex] or "Day"
			local moodName = PHASE_MOOD[phaseName] or "VibrantDay"
			SkyController.ApplyMood(moodName, tweenSec)
			ReplicatedStorage:SetAttribute(CYCLE_PHASE_ATTR, phaseName)

			local dur = phaseDuration(cyclePhaseIndex, daySec, goldenSec, nightSec)
			-- Resume remaining time in this phase after chaos (don't restart Day from zero)
			local remaining = math.max(0.5, dur - phaseElapsed)
			local waited = 0
			local interrupted = false
			while waited < remaining and token == cycleToken and cycleRunning do
				if chaosHold then
					interrupted = true
					break
				end
				task.wait(0.5)
				waited += 0.5
				phaseElapsed += 0.5
			end

			if token ~= cycleToken or not cycleRunning then
				break
			end
			if interrupted then
				-- Keep phaseElapsed so we resume mid-phase after chaos
			else
				phaseElapsed = 0
				cyclePhaseIndex += 1
				if cyclePhaseIndex > #PHASE_ORDER then
					cyclePhaseIndex = 1
				end
			end
		end
	end)
end

function SkyController.Bootstrap()
	if bootstrapped then
		return
	end
	bootstrapped = true

	Lighting.GeographicLatitude = 28
	Lighting.GlobalShadows = true

	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA("Atmosphere") or child:IsA("BloomEffect") or child:IsA("ColorCorrectionEffect") or child:IsA("Sky") then
			child:Destroy()
		end
	end

	atmosphere = nil
	bloom = nil
	colorGrade = nil
	currentSkyPreset = ""
	ensureFx()
	cyclePhaseIndex = 1
	phaseElapsed = 0
	snapMood(MOODS.VibrantDay)
	publishMood("VibrantDay")
end

function SkyController.StartDayNightCycle()
	SkyController.Bootstrap()
	cycleToken += 1
	cycleRunning = true
	runCycleLoop(cycleToken)
end

function SkyController.StopDayNightCycle()
	cycleRunning = false
	cycleToken += 1
end

function SkyController.BeginChaosMood(eventName: string)
	chaosHold = true
	if eventName == "LowGravityMeteor" then
		SkyController.ApplyMood("MeteorChaos", 2.6)
	elseif eventName == "TrophyFrenzy" then
		SkyController.ApplyMood("TrophyFrenzy", 2.0)
	elseif eventName == "SolarFlare" then
		SkyController.ApplyMood("GoldenHour", 1.6)
	else
		SkyController.ApplyMood("VibrantDay", 1.5)
	end
end

function SkyController.EndChaosMood()
	chaosHold = false
	local phaseName = PHASE_ORDER[cyclePhaseIndex] or "Day"
	local moodName = PHASE_MOOD[phaseName] or "VibrantDay"
	SkyController.ApplyMood(moodName, 2.4)
	ReplicatedStorage:SetAttribute(CYCLE_PHASE_ATTR, phaseName)
end

return SkyController
