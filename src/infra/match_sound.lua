local class = require("src.core.class")

local MatchSound = class()

local kDefaultArchiveFolder = "se\\normal_se"
local kDefaultArchiveFile = "SE153_System_Encounter.wav"
local kDefaultExtensions = { "wav", "ogg", "mp3" }
local kMissingFile = "file not found"

function MatchSound:init(deps)
	self.fs = deps.fs
	self.sound = deps.sound
end

function MatchSound:is_supported()
	return self.sound ~= nil and self.sound.play_archive ~= nil and self.sound.play_file ~= nil
end

function MatchSound:exists(path)
	return self.fs ~= nil and self.fs.exists ~= nil and self.fs.exists(path) == true
end

function MatchSound:supported_extensions()
	if not self.sound or not self.sound.supported_formats then
		return kDefaultExtensions
	end
	local list = self.sound.supported_formats()
	if type(list) ~= "table" or #list == 0 then
		return kDefaultExtensions
	end
	return list
end

function MatchSound:play_default(volume)
	return self.sound.play_archive(kDefaultArchiveFolder, kDefaultArchiveFile, volume)
end

function MatchSound:play_file(path, volume)
	if not self:exists(path) then
		return false, kMissingFile
	end
	return self.sound.play_file(path, volume)
end

return MatchSound
