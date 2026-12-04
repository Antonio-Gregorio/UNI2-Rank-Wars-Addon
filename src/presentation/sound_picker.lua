local class = require("src.core.class")

local SoundPicker = class()

local kTitle = "Match found sound"
local kFilterLabel = "Audio files (.wav, .ogg, .mp3)"

function SoundPicker:init(deps)
	self.fs = deps.fs
	self.extensions = deps.extensions
	self.on_chosen = deps.on_chosen
	self.browsing = false
end

function SoundPicker:can_browse()
	return self.fs ~= nil and self.fs.open_file ~= nil and self.fs.take_file ~= nil
end

function SoundPicker:is_browsing()
	return self.browsing
end

function SoundPicker:browse()
	if self.browsing or not self:can_browse() then
		return false
	end
	self.browsing = self.fs.open_file(kTitle, kFilterLabel, self.extensions) == true
	return self.browsing
end

function SoundPicker:on_frame()
	if not self.browsing then
		return
	end
	local picked = self.fs.take_file()
	if picked == nil then
		return
	end
	self.browsing = false
	if picked then
		self.on_chosen(picked)
	end
end

return SoundPicker
