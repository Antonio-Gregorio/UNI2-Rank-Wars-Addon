local class = require("src.core.class")

local MatchAlert = class()

local kUnknownError = "could not play the sound"

function MatchAlert:init(deps)
	self.settings = deps.settings
	self.player = deps.player
	self.warn = deps.warn
	self.error = ""
	self.checked_path = nil
	self.missing = false
end

function MatchAlert:is_supported()
	return self.player:is_supported()
end

function MatchAlert:is_custom()
	return self.settings:path() ~= ""
end

function MatchAlert:is_custom_missing()
	local path = self.settings:path()
	if path ~= self.checked_path then
		self.checked_path = path
		self.missing = path ~= "" and not self.player:exists(path)
	end
	return self.missing
end

function MatchAlert:last_error()
	return self.error
end

function MatchAlert:choose(path)
	self.settings:set_path(path)
	self.error = ""
	self.checked_path = nil
end

function MatchAlert:use_default()
	self:choose("")
end

function MatchAlert:fail(err, source)
	self.error = tostring(err or kUnknownError)
	self.checked_path = nil
	if self.warn then
		self.warn("Match found sound failed (" .. source .. "): " .. self.error)
	end
	return false
end

function MatchAlert:play_default()
	local ok, err = self.player:play_default(self.settings:volume_scale())
	if not ok then
		return self:fail(err, "UNI2 Encounter")
	end
	return true
end

function MatchAlert:play_custom()
	local path = self.settings:path()
	local ok, err = self.player:play_file(path, self.settings:volume_scale())
	if not ok then
		return self:fail(err, path)
	end
	self.error = ""
	return true
end

function MatchAlert:play()
	if not self:is_supported() or not self.settings:is_enabled() then
		return false
	end
	if self:is_custom() and self:play_custom() then
		return true
	end
	return self:play_default()
end

function MatchAlert:preview()
	if not self:is_supported() then
		return false
	end
	if self:is_custom() then
		return self:play_custom()
	end
	if not self:play_default() then
		return false
	end
	self.error = ""
	return true
end

return MatchAlert
