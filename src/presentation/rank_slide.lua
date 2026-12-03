local class = require("src.core.class")

local RankSlide = class()

local kDocumentPath = "ui/rank_slide.rml"
local kDefaultAccent = "#ffffff"
local kLocalAccent = "#10b981"
local kOpponentAccent = "#ff5a5f"

local kCountStart = 0.50
local kCountTime = 0.80
local kChangeAt = kCountStart + kCountTime
local kPromoteRevealAt = kChangeAt + 0.50
local kDemoteRevealAt = kChangeAt + 0.45
local kHoldNormal = 3.2
local kHoldRank = 4.2
local kOutTime = 0.35
local kMaxDt = 0.1

local kStateClasses = {
	"rw-show", "rw-in", "rw-out", "rw-done", "rw-change", "rw-reveal",
	"rw-promote", "rw-demote", "rw-up", "rw-down",
}

local kTagPrefixes = {
	pt = { promote = "PROMOVIDO - ", demote = "REBAIXADO - " },
	es = { promote = "ASCENDIDO - ", demote = "DESCENDIDO - " },
	en = { promote = "PROMOTED - ", demote = "DEMOTED - " },
}

local function round(value)
	if value >= 0 then
		return math.floor(value + 0.5)
	end
	return -math.floor(-value + 0.5)
end

local function new_side(root)
	return {
		root = root,
		data = nil,
		change = "none",
		t = -1.0,
		step = 0,
		last_now = nil,
	}
end

function RankSlide:init(deps)
	self.rml = deps.rml
	self.clock = deps.clock
	self.language = deps.language
	self.catalog = deps.catalog
	self.warn = deps.warn
	self.doc = nil
	self.load_failed = false
	self.last_clock = nil
	self.sides = {
		new_side("#rw-left"),
		new_side("#rw-right"),
	}
end

function RankSlide:is_supported()
	return self.rml ~= nil and self.rml.load ~= nil
end

function RankSlide:is_playing()
	return self.sides[1].t >= 0.0 or self.sides[2].t >= 0.0
end

function RankSlide:ensure_loaded()
	if not self:is_supported() or self.load_failed then
		return false
	end
	if self.doc then
		return true
	end

	local id, err = self.rml.load(kDocumentPath)
	if not id then
		self.load_failed = true
		if self.warn then
			self.warn("rank wars slide: " .. tostring(err or "failed to load"))
		end
		return false
	end

	self.doc = id
	return true
end

function RankSlide:resolve_change(data)
	if data.change == "promote" or data.change == "demote" or data.change == "none" then
		return data.change
	end

	if not self.catalog then
		return "none"
	end

	local before = self.catalog:order(data.rank_before)
	local after = self.catalog:order(data.rank_after)
	if before < 0 or after < 0 or after == before then
		return "none"
	end
	return after > before and "promote" or "demote"
end

function RankSlide:tag_text(change, rank_after)
	if change == "none" then
		return ""
	end

	local lang = self.language and self.language() or "en"
	local prefixes = kTagPrefixes[lang] or kTagPrefixes.en
	local label = self.catalog and self.catalog:label(rank_after) or tostring(rank_after or "")
	return (prefixes[change] or "") .. label
end

function RankSlide:stop_side(side)
	if self.doc then
		for _, cls in ipairs(kStateClasses) do
			self.rml.set_class(self.doc, side.root, cls, false)
		end
	end
	side.t = -1.0
	side.step = 0
	side.data = nil
	side.last_now = nil
end

function RankSlide:start_side(side, data)
	local was_playing = side.t >= 0.0
	self:stop_side(side)

	local rml = self.rml
	local doc = self.doc
	local prefix = side.root .. " "
	local change = self:resolve_change(data)
	local diff = data.points_after - data.points_before
	local delta_text = (diff >= 0 and "+" or "-") .. tostring(math.abs(diff))
	local old_icon = self.catalog and self.catalog:icon_src(data.rank_before) or "img/rank-unknown.png"
	local new_icon = self.catalog and self.catalog:icon_src(data.rank_after) or "img/rank-unknown.png"
	local accent = (data.accent and data.accent ~= "") and data.accent or kDefaultAccent

	rml.set_text(doc, prefix .. ".rw-name", tostring(data.name or ""))
	rml.set_text(doc, prefix .. ".rw-old", tostring(data.points_before))
	rml.set_text(doc, prefix .. ".rw-now", tostring(data.points_before))
	rml.set_text(doc, prefix .. ".rw-delta", delta_text)
	rml.set_text(doc, prefix .. ".rw-tag", self:tag_text(change, data.rank_after))
	rml.set_attribute(doc, prefix .. ".rw-old-rank", "src", old_icon)
	rml.set_attribute(doc, prefix .. ".rw-new-rank", "src", new_icon)
	rml.set_property(doc, prefix .. ".rw-accent", "background-color", accent)

	rml.set_class(doc, side.root, diff >= 0 and "rw-up" or "rw-down", true)
	rml.set_class(doc, side.root, "rw-promote", change == "promote")
	rml.set_class(doc, side.root, "rw-demote", change == "demote")
	rml.set_class(doc, side.root, "rw-show", true)

	side.data = data
	side.change = change
	side.t = 0.0
	side.step = was_playing and -1 or 0
	side.last_now = data.points_before
end

function RankSlide:show(left, right)
	if not left and not right then
		return false
	end
	if not self:ensure_loaded() then
		return false
	end

	if left then
		self:start_side(self.sides[1], left)
	else
		self:stop_side(self.sides[1])
	end

	if right then
		self:start_side(self.sides[2], right)
	else
		self:stop_side(self.sides[2])
	end

	self.rml.show(self.doc, false)
	self.last_clock = self.clock()
	return true
end

function RankSlide:show_one(is_left, side_data)
	if is_left then
		return self:show(side_data, nil)
	end
	return self:show(nil, side_data)
end

function RankSlide:show_preview()
	return self:show({
		name = "MILDAS",
		points_before = 1491,
		points_after = 1506,
		rank_before = "BP",
		rank_after = "A",
		change = "promote",
		accent = kLocalAccent,
	}, {
		name = "Primo Zanaylo",
		points_before = 1202,
		points_after = 1191,
		rank_before = "CP",
		rank_after = "C",
		change = "demote",
		accent = kOpponentAccent,
	})
end

function RankSlide:tick_side(side, dt)
	if not self.doc or side.t < 0.0 then
		return
	end

	if side.step == -1 then
		side.step = 0
		return
	end

	local rml = self.rml
	local doc = self.doc
	local t = side.t
	local rank_changed = side.change ~= "none"
	local reveal_at = side.change == "promote" and kPromoteRevealAt or kDemoteRevealAt
	local out_at = kChangeAt + (rank_changed and kHoldRank or kHoldNormal)

	if side.step == 0 then
		rml.set_class(doc, side.root, "rw-in", true)
		side.step = 1
	end

	if side.step == 1 and t >= kCountStart then
		local k = math.min(1.0, (t - kCountStart) / kCountTime)
		local eased = 1.0 - (1.0 - k) ^ 3
		local now = round(side.data.points_before + (side.data.points_after - side.data.points_before) * eased)
		if now ~= side.last_now then
			side.last_now = now
			rml.set_text(doc, side.root .. " .rw-now", tostring(now))
		end
		if k >= 1.0 then
			rml.set_class(doc, side.root, "rw-done", true)
			if rank_changed then
				rml.set_class(doc, side.root, "rw-change", true)
			end
			side.step = 2
		end
	end

	if side.step == 2 and rank_changed and t >= reveal_at then
		rml.set_class(doc, side.root, "rw-reveal", true)
		side.step = 3
	end

	if (side.step == 2 or side.step == 3) and t >= out_at then
		rml.set_class(doc, side.root, "rw-in", false)
		rml.set_class(doc, side.root, "rw-out", true)
		side.step = 4
	end

	if side.step == 4 and t >= out_at + kOutTime then
		self:stop_side(side)
		return
	end

	side.t = t + dt
end

function RankSlide:on_frame()
	if not self:is_playing() then
		self.last_clock = nil
		return
	end

	local now = self.clock()
	local dt = self.last_clock and (now - self.last_clock) or 0.0
	self.last_clock = now

	if dt < 0.0 then
		dt = 0.0
	elseif dt > kMaxDt then
		dt = kMaxDt
	end

	self:tick_side(self.sides[1], dt)
	self:tick_side(self.sides[2], dt)

	if not self:is_playing() and self.doc then
		self.rml.hide(self.doc)
	end
end

function RankSlide:hide()
	self:stop_side(self.sides[1])
	self:stop_side(self.sides[2])
	if self.doc and self.rml and self.rml.hide then
		self.rml.hide(self.doc)
	end
end

function RankSlide:shutdown()
	self:stop_side(self.sides[1])
	self:stop_side(self.sides[2])
	if self.doc and self.rml and self.rml.close then
		self.rml.close(self.doc)
	end
	self.doc = nil
end

RankSlide.kLocalAccent = kLocalAccent
RankSlide.kOpponentAccent = kOpponentAccent

return RankSlide
