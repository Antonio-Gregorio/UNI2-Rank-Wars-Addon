local class = require("src.core.class")
local StateMachine = require("src.core.state_machine")

local ReplayViewer = class()

local kToastTitle = "RANK WARS"
local kMainMenuSettleFrames = 30

local kFailureText = {
	[401] = "The Watch link expired. Press Watch again on the panel",
	[403] = "This replay is not on Rank Wars",
	[404] = "This replay is not on Rank Wars",
}

local kStates = {
	off = {
		on_enter = function(self)
			self:clear()
		end,
	},
	listing = {},
	downloading = {},
	waiting = {
		on_update = function(self)
			self:step_waiting()
		end,
	},
	playing = {
		on_update = function(self)
			self:step_playing()
		end,
	},
	next_ready = {},
}

local function failure_text(status)
	return kFailureText[status] or "The replay could not be downloaded"
end

local function find_replay(replays, id)
	for index, replay in ipairs(replays) do
		if replay.id == id then
			return index
		end
	end
	return nil
end

function ReplayViewer:init(deps)
	self.game = deps.game
	self.replay = deps.replay
	self.fs = deps.fs
	self.offsets = deps.offsets
	self.toast = deps.toast
	self.log = deps.log
	self.ui = deps.ui
	self.protocol = deps.protocol
	self.client_factory = deps.client_factory
	self.room_flow = deps.room_flow
	self.view_cache = { remaining = {} }
	self.row_cache = {}
	self.fsm = StateMachine.new("off", kStates)
	self:clear()
end

function ReplayViewer:clear()
	self.api = nil
	self.wanted = ""
	self.set_info = nil
	self.items = {}
	self.index = 0
	self.saw_battle = false
	self.wants_focus = false
end

function ReplayViewer:stage()
	return self.fsm:state()
end

function ReplayViewer:reset()
	self.fsm:transition("off", self)
	self:clear()
end

function ReplayViewer:fail(message)
	self.toast("error", kToastTitle, message)
	self:reset()
end

function ReplayViewer:cancel()
	if self.fsm:is("off") then
		return
	end
	self.log("replay " .. self.wanted .. " dropped, a match link came in")
	self:reset()
end

function ReplayViewer:stop()
	self.log("replay set stopped by the player")
	self:reset()
end

function ReplayViewer:current()
	return self.items[self.index]
end

function ReplayViewer:owns(item)
	for _, candidate in ipairs(self.items) do
		if candidate == item then
			return true
		end
	end
	return false
end

function ReplayViewer:is_pending(index)
	local item = self.items[index]
	return item ~= nil and not item.failed and not item.watched and index ~= self.index
end

function ReplayViewer:next_index()
	for index = self.index + 1, #self.items do
		if self:is_pending(index) then
			return index
		end
	end
	for index = 1, self.index - 1 do
		if self:is_pending(index) then
			return index
		end
	end
	return nil
end

function ReplayViewer:take_focus()
	local wanted = self.wants_focus
	self.wants_focus = false
	return wanted
end

function ReplayViewer:enter_waiting()
	local item = self:current()
	self.room_flow:reset_leave_cooldown()
	self.fsm:transition("waiting", self)
	self.toast("info", kToastTitle, item.matchup .. " is ready. It starts in the main menu")
end

function ReplayViewer:store(item, body)
	local folder = self.replay.folder()
	self.fs.mkdir(folder)
	local path = folder .. "RankWars_" .. item.id .. ".rep"

	if not self.fs.write(path, body) then
		return false
	end

	self.replay.refresh()
	item.path = path
	item.matchup = self.replay.matchup_of(path)
	return true
end

function ReplayViewer:on_item_downloaded(item, answer)
	if not self:owns(item) then
		return
	end

	local is_current = item == self:current() and self.fsm:is("downloading")

	if not answer.ok or answer.body == "" then
		item.failed = true
		self.log(string.format("replay %s could not be downloaded - %d", item.id, answer.status or 0))
		if is_current then
			self:fail(failure_text(answer.status))
		end
		return
	end

	if not self:store(item, answer.body) then
		item.failed = true
		if is_current then
			self:fail("The replay could not be saved")
		end
		return
	end

	if is_current then
		self:enter_waiting()
	end
end

function ReplayViewer:download_all()
	self.fsm:transition("downloading", self)
	for _, item in ipairs(self.items) do
		self.api:fetch_replay(item.id, function(answer)
			self:on_item_downloaded(item, answer)
		end)
	end
end

function ReplayViewer:download_single()
	self.set_info = nil
	self.items = { { id = self.wanted, game = 0, path = "", matchup = "" } }
	self.index = 1
	self:download_all()
end

function ReplayViewer:on_listed(answer)
	if not self.fsm:is("listing") then
		return
	end

	local set = answer.ok and self.protocol:parse_replay_set(answer.body) or nil
	local index = set and find_replay(set.replays, self.wanted)
	if not index then
		self.log(string.format("replay set not used (HTTP %d), watching replay %s alone", answer.status or 0, self.wanted))
		self:download_single()
		return
	end

	self.set_info = set
	self.items = {}
	for position = index, #set.replays do
		local replay = set.replays[position]
		self.items[#self.items + 1] = { id = replay.id, game = replay.game, path = "", matchup = "" }
	end
	self.index = 1
	self:download_all()
end

function ReplayViewer:start(link, match_live)
	if match_live then
		self.toast("warning", kToastTitle, "Finish the Rank Wars match first, then press Watch again")
		return
	end

	self:reset()
	self.wanted = link.replay
	self.api = self.client_factory(link.api, link.token, "0")
	self.toast("info", kToastTitle, "Downloading the replay")

	if link.match == "" then
		self:download_single()
		return
	end

	self.fsm:transition("listing", self)
	self.api:fetch_replay_set(link.match, function(answer)
		self:on_listed(answer)
	end)
end

function ReplayViewer:launch_playback()
	local item = self:current()

	local ok, err = self.replay.request_playback(item.path)
	if not ok then
		self:fail("The replay could not start: " .. tostring(err))
		return
	end

	self.saw_battle = false
	self.fsm:transition("playing", self)

	if self.replay.is_loading_patch() then
		self.toast("info", kToastTitle, item.matchup .. ": loading game version, starts automatically")
		return
	end

	self.toast("success", kToastTitle, "Playing " .. item.matchup)
end

function ReplayViewer:step_waiting()
	if self.room_flow:leave_training_if_needed() then
		return
	end

	if self.room_flow:scene_frames_for(self.offsets.SCENE_MAIN_MENU) < kMainMenuSettleFrames then
		return
	end

	if not self.replay.can_play() then
		return
	end

	self:launch_playback()
end

function ReplayViewer:is_battle_on()
	return self.game.in_match() or self.game.scene() == self.offsets.SCENE_BATTLE
end

function ReplayViewer:offer_next(next_index)
	local finished = self:current().game
	local upcoming = self.items[next_index].game
	self.fsm:transition("next_ready", self)
	self.wants_focus = true
	self.ui.set_open("rank_wars", true)
	self.toast("info", kToastTitle, string.format("Game %d is over. Press Watch game %d in Rank Wars > Replays", finished, upcoming))
end

function ReplayViewer:on_playback_over()
	self:current().watched = true
	local next_index = self:next_index()
	if next_index then
		self:offer_next(next_index)
		return
	end

	if self.set_info then
		self.toast("info", kToastTitle, "That was the last game of the set")
	end
	self:reset()
end

function ReplayViewer:step_playing()
	if self:is_battle_on() then
		self.saw_battle = true
		return
	end

	if self.saw_battle then
		self:on_playback_over()
	end
end

function ReplayViewer:watch_game(index)
	if not self.fsm:is("next_ready") or not self:is_pending(index) then
		return
	end

	self.index = index
	if self:current().path == "" then
		self.fsm:transition("downloading", self)
		return
	end
	self:enter_waiting()
end

function ReplayViewer:watch_next()
	local next_index = self:next_index()
	if not next_index then
		self:reset()
		return
	end
	self:watch_game(next_index)
end

function ReplayViewer:row(position)
	local row = self.row_cache[position]
	if not row then
		row = {}
		self.row_cache[position] = row
	end
	return row
end

function ReplayViewer:fill_remaining(remaining)
	local count = 0
	local watched = 0

	for index, item in ipairs(self.items) do
		if item.watched then
			watched = watched + 1
		elseif index ~= self.index then
			count = count + 1
			local row = self:row(count)
			row.index = index
			row.game = item.game
			row.downloaded = item.path ~= ""
			row.failed = item.failed == true
			remaining[count] = row
		end
	end

	for position = count + 1, #remaining do
		remaining[position] = nil
	end
	return watched
end

function ReplayViewer:view()
	if not self.set_info or self.fsm:is("off") or self.fsm:is("listing") then
		return nil
	end

	local v = self.view_cache
	local choosing = self.fsm:is("next_ready")
	local next_index = choosing and self:next_index() or nil
	local upcoming = next_index and self.items[next_index] or nil

	v.stage = self:stage()
	v.can_choose = choosing
	v.playing_game = choosing and 0 or self:current().game
	v.next_game = upcoming and upcoming.game or 0
	v.next_downloaded = upcoming ~= nil and upcoming.path ~= ""
	v.total = #self.items
	v.host = self.set_info.host
	v.guest = self.set_info.guest
	v.watched = self:fill_remaining(v.remaining)
	return v
end

function ReplayViewer:on_frame()
	if self.api then
		self.api:tick()
	end
	self.fsm:update(self)
end

return ReplayViewer
