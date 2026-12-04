local class = require("src.core.class")

local MatchSound = class()

local kDefaultArchiveFolder = "se\\normal_se"
local kDefaultArchiveFile = "SE153_System_Encounter.wav"
local kDefaultLabel = "Default (UNI2 Encounter)"
local kSupportedFormatsLabel = ".wav, .ogg (Vorbis), .mp3"
local kSupportedExtensions = { "wav", "ogg", "mp3" }

local kSection = "RankWars"
local kEnabledKey = "MatchSoundEnabled"
local kPathKey = "MatchSoundPath"
local kVolumeKey = "MatchSoundVolume"

local function trim(value)
	if type(value) ~= "string" then
		return ""
	end
	return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function basename(path)
	local clean = trim(path):gsub("[\\/]+$", "")
	if clean == "" then
		return ""
	end
	return clean:match("([^\\/]+)$") or clean
end

local function clamp_percent(value)
	local n = math.floor(tonumber(value) or 100)
	if n < 0 then
		return 0
	end
	if n > 100 then
		return 100
	end
	return n
end

function MatchSound:init(deps)
	self.fs = deps.fs
	self.config = deps.config
	self.sound = deps.sound
	self.warn = deps.warn
	self.loaded = false
	self.enabled = true
	self.path = ""
	self.volume = 100
	self.browsing = false
	self.error = ""
end

function MatchSound:is_supported()
	return self.sound ~= nil and self.sound.play_archive ~= nil and self.sound.play_file ~= nil
end

function MatchSound:supported_formats_text()
	return kSupportedFormatsLabel
end

function MatchSound:supported_extensions()
	if self.sound and self.sound.supported_formats then
		local list = self.sound.supported_formats()
		if type(list) == "table" and #list > 0 then
			return list
		end
	end
	return kSupportedExtensions
end

function MatchSound:ensure_loaded()
	if self.loaded then
		return
	end
	self.loaded = true
	if not self.config then
		return
	end
	self.enabled = self.config.get_int(kSection, kEnabledKey, 1) ~= 0
	self.path = trim(self.config.get_string(kSection, kPathKey, ""))
	self.volume = clamp_percent(self.config.get_int(kSection, kVolumeKey, 100))
end

function MatchSound:is_enabled()
	self:ensure_loaded()
	return self.enabled
end

function MatchSound:set_enabled(enabled)
	self:ensure_loaded()
	self.enabled = enabled == true
	if self.config then
		self.config.set_int(kSection, kEnabledKey, self.enabled and 1 or 0)
	end
end

function MatchSound:volume_percent()
	self:ensure_loaded()
	return self.volume
end

function MatchSound:set_volume_percent(percent)
	self:ensure_loaded()
	self.volume = clamp_percent(percent)
	if self.config then
		self.config.set_int(kSection, kVolumeKey, self.volume)
	end
end

function MatchSound:custom_path()
	self:ensure_loaded()
	return self.path
end

function MatchSound:is_custom()
	return self:custom_path() ~= ""
end

function MatchSound:set_custom_path(path)
	self:ensure_loaded()
	local clean = trim(path)
	self.path = clean
	self.error = ""
	if self.config then
		self.config.set_string(kSection, kPathKey, clean)
	end
end

function MatchSound:reset_path()
	self:set_custom_path("")
end

function MatchSound:display_name()
	local custom = self:custom_path()
	if custom == "" then
		return kDefaultLabel
	end
	return basename(custom)
end

function MatchSound:last_error()
	return self.error
end

function MatchSound:is_custom_missing()
	local custom = self:custom_path()
	if custom == "" then
		return false
	end
	if self.fs and self.fs.exists then
		return self.fs.exists(custom) ~= true
	end
	return false
end

function MatchSound:can_browse()
	return self.fs ~= nil and self.fs.open_file ~= nil and self.fs.take_file ~= nil
end

function MatchSound:browse()
	if not self:can_browse() then
		return false
	end
	local started = self.fs.open_file(
		"Match found sound",
		"Audio files (" .. kSupportedFormatsLabel .. ")",
		self:supported_extensions()
	) == true
	if started then
		self.browsing = true
	end
	return started
end

function MatchSound:on_frame()
	if not self.browsing or not self:can_browse() then
		return
	end
	local picked = self.fs.take_file()
	if picked and picked ~= "" then
		self.browsing = false
		self:set_custom_path(picked)
	end
end

function MatchSound:play_default()
	local ok, err = self.sound.play_archive(kDefaultArchiveFolder, kDefaultArchiveFile, self.volume / 100.0)
	if not ok then
		self.error = tostring(err or "could not play default game sound")
		if self.warn then
			self.warn("Match found sound failed: " .. self.error)
		end
		return false
	end
	self.error = ""
	return true
end

function MatchSound:play_custom(path)
	if self.fs and self.fs.exists and self.fs.exists(path) ~= true then
		self.error = "file not found"
		if self.warn then
			self.warn("Match found sound not found: " .. tostring(path))
		end
		return false
	end

	local ok, err = self.sound.play_file(path, self.volume / 100.0)
	if not ok then
		self.error = tostring(err or ("unsupported audio (use " .. kSupportedFormatsLabel .. ")"))
		if self.warn then
			self.warn("Match found sound failed (" .. tostring(path) .. "): " .. self.error)
		end
		return false
	end

	self.error = ""
	return true
end

function MatchSound:play()
	if not self:is_supported() or not self:is_enabled() then
		return false
	end

	local custom = self:custom_path()
	if custom ~= "" then
		if self:play_custom(custom) then
			return true
		end
		return self:play_default()
	end

	return self:play_default()
end

function MatchSound:preview()
	if not self:is_supported() then
		return false
	end
	self:ensure_loaded()

	local custom = self:custom_path()
	if custom ~= "" then
		return self:play_custom(custom)
	end

	return self:play_default()
end

return MatchSound
