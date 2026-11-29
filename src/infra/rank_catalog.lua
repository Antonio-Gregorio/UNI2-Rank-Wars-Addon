local class = require("src.core.class")

local RankCatalog = class()

local kPngHeader = "\137PNG\r\n\26\n"

local kFallbackOrder = {
	C = 0,
	CP = 1,
	B = 2,
	BP = 3,
	A = 4,
	AP = 5,
	S = 6,
}

local function safe_name(text)
	local cleaned = tostring(text or ""):gsub("[^%w%-_]", "")
	return cleaned ~= "" and cleaned or "x"
end

local function is_png(bytes)
	return type(bytes) == "string" and #bytes >= #kPngHeader and bytes:sub(1, #kPngHeader) == kPngHeader
end

local function cache_file(info)
	local hash = info.hash ~= "" and info.hash or "nohash"
	return "cache/ranks/" .. safe_name(string.lower(info.id)) .. "-" .. safe_name(hash) .. ".png"
end

local function fallback_label(id)
	if type(id) ~= "string" then
		return ""
	end
	if #id == 2 and id:sub(2, 2) == "P" then
		return id:sub(1, 1) .. "+"
	end
	return id
end

function RankCatalog:init(deps)
	self.http = deps.http
	self.fs = deps.fs
	self.ui_dir = deps.ui_dir
	self.version = ""
	self.entries = {}
	self.downloading = {}
end

function RankCatalog:ui_root()
	if self.ui_dir and self.ui_dir ~= "" then
		return self.ui_dir
	end
	return self.fs.addon_dir() .. "\\ui"
end

function RankCatalog:full_path(rel)
	return self:ui_root() .. "\\" .. rel:gsub("/", "\\")
end

function RankCatalog:set(catalog)
	if type(catalog) ~= "table" or type(catalog.ranks) ~= "table" then
		return
	end

	self.version = tostring(catalog.version or "")
	local next_entries = {}
	local to_download = {}

	for _, item in ipairs(catalog.ranks) do
		if type(item) == "table" and type(item.id) == "string" and item.id ~= "" then
			local info = {
				id = item.id,
				label = tostring(item.label or ""),
				order = tonumber(item.order) or -1,
				icon = tostring(item.icon or ""),
				hash = tostring(item.hash or ""),
			}
			local rel = cache_file(info)
			local old = self.entries[info.id]
			local reused = false
			local ready = false

			if old and info.hash ~= "" and old.info.hash == info.hash then
				ready = old.ready
				reused = true
			elseif info.hash ~= "" and self.fs.exists(self:full_path(rel)) then
				ready = true
			end

			local entry = { info = info, rel = rel, ready = ready }
			next_entries[info.id] = entry

			if not reused and not ready and info.icon ~= "" and not self.downloading[rel] then
				to_download[#to_download + 1] = { info = info, rel = rel }
			end
		end
	end

	self.entries = next_entries
	for _, job in ipairs(to_download) do
		self:download(job.info, job.rel)
	end
end

function RankCatalog:download(info, rel)
	if not self.http or not self.http.request then
		return
	end

	self.downloading[rel] = true
	self.http.request({ method = "GET", url = info.icon }, function(res)
		self.downloading[rel] = nil
		if not res or not res.sent or res.status ~= 200 or not is_png(res.body) then
			return
		end

		self.fs.mkdir(self:full_path("cache/ranks"))
		if not self.fs.write(self:full_path(rel), res.body) then
			return
		end

		local entry = self.entries[info.id]
		if entry and entry.rel == rel then
			entry.ready = true
		end
	end)
end

function RankCatalog:label(id)
	local entry = self.entries[id]
	if entry and entry.info.label ~= "" then
		return entry.info.label
	end
	return fallback_label(id)
end

function RankCatalog:order(id)
	local entry = self.entries[id]
	if entry then
		return entry.info.order
	end
	return kFallbackOrder[id] or -1
end

function RankCatalog:icon_src(id)
	local entry = self.entries[id]
	if entry and entry.ready then
		return entry.rel
	end

	local bundled = "img/rank-" .. safe_name(string.lower(tostring(id or ""))) .. ".png"
	if self.fs and self.fs.exists(self:full_path(bundled)) then
		return bundled
	end
	return "img/rank-unknown.png"
end

return RankCatalog
