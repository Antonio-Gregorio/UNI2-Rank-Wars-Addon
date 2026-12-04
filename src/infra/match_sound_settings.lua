local class = require("src.core.class")

local MatchSoundSettings = class()

local kSection = "RankWars"
local kEnabledKey = "MatchSoundEnabled"
local kPathKey = "MatchSoundPath"
local kVolumeKey = "MatchSoundVolume"
local kFullVolume = 100

local function trim(value)
	if type(value) ~= "string" then
		return ""
	end
	return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function clamp_percent(value)
	local n = math.floor(tonumber(value) or kFullVolume)
	if n < 0 then
		return 0
	end
	if n > kFullVolume then
		return kFullVolume
	end
	return n
end

function MatchSoundSettings:init(config)
	self.config = config
	self.loaded = false
	self.enabled = true
	self.file = ""
	self.volume = kFullVolume
	self.volume_dirty = false
end

function MatchSoundSettings:ensure_loaded()
	if self.loaded then
		return
	end
	self.loaded = true
	self.enabled = self.config.get_int(kSection, kEnabledKey, 1) ~= 0
	self.file = trim(self.config.get_string(kSection, kPathKey, ""))
	self.volume = clamp_percent(self.config.get_int(kSection, kVolumeKey, kFullVolume))
end

function MatchSoundSettings:is_enabled()
	self:ensure_loaded()
	return self.enabled
end

function MatchSoundSettings:set_enabled(enabled)
	self:ensure_loaded()
	self.enabled = enabled == true
	self.config.set_int(kSection, kEnabledKey, self.enabled and 1 or 0)
end

function MatchSoundSettings:path()
	self:ensure_loaded()
	return self.file
end

function MatchSoundSettings:set_path(path)
	self:ensure_loaded()
	self.file = trim(path)
	self.config.set_string(kSection, kPathKey, self.file)
end

function MatchSoundSettings:volume_percent()
	self:ensure_loaded()
	return self.volume
end

function MatchSoundSettings:volume_scale()
	return self:volume_percent() / kFullVolume
end

function MatchSoundSettings:set_volume_percent(percent)
	self:ensure_loaded()
	self.volume = clamp_percent(percent)
	self.volume_dirty = true
end

function MatchSoundSettings:commit_volume()
	if not self.volume_dirty then
		return
	end
	self.volume_dirty = false
	self.config.set_int(kSection, kVolumeKey, self.volume)
end

return MatchSoundSettings
