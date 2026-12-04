-- UNI2 Improvement Mod versions: "1.0.2", "v1.0.3", "1.0.3-beta". Only the numbers count.

local M = {}

function M.parse(text)
	if type(text) ~= "string" then
		return nil
	end
	local digits = text:match("^%s*[vV]?(%d[%d%.]*)")
	if not digits then
		return nil
	end
	local parts = {}
	for n in digits:gmatch("%d+") do
		parts[#parts + 1] = tonumber(n)
	end
	return parts
end

--- "1.0.2" (no leading v, no suffix), or nil when it is not a version.
function M.clean(text)
	local parts = M.parse(text)
	if not parts then
		return nil
	end
	return table.concat(parts, ".")
end

--- -1 (a < b), 0 or 1. nil when either is not a version.
function M.compare(a, b)
	local pa, pb = M.parse(a), M.parse(b)
	if not pa or not pb then
		return nil
	end
	for i = 1, math.max(#pa, #pb) do
		local x, y = pa[i] or 0, pb[i] or 0
		if x ~= y then
			return x < y and -1 or 1
		end
	end
	return 0
end

--- Highest stable release in a GitHub API release list (no drafts, no prereleases).
--- Returns { version, page } or nil.
function M.latest_stable(releases)
	if type(releases) ~= "table" then
		return nil
	end
	local best = nil
	for _, release in ipairs(releases) do
		if type(release) == "table" and release.draft ~= true and release.prerelease ~= true then
			local version = M.clean(release.tag_name) or M.clean(release.name)
			if version and (not best or M.compare(version, best.version) > 0) then
				local page = type(release.html_url) == "string" and release.html_url:sub(1, 8) == "https://" and release.html_url or nil
				best = { version = version, page = page }
			end
		end
	end
	return best
end

return M
