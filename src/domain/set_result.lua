local LiveProtocol = require("src.domain.live_protocol")

local M = {}

local function rank_text(result)
	if result.rank_before ~= "" and result.rank_after ~= "" and result.rank_before ~= result.rank_after then
		return "rank " .. result.rank_before .. " -> " .. result.rank_after
	end
	if result.rank_after ~= "" then
		return "rank " .. result.rank_after
	end
	return ""
end

function M.points_line(result)
	if not result or not result.delta then
		return ""
	end

	local line = LiveProtocol.format_points(result.delta) .. " points"
	if result.before and result.after then
		line = line .. string.format(" (%d -> %d)", result.before, result.after)
	end

	local rank = rank_text(result)
	if rank == "" then
		return line
	end
	return line .. ", " .. rank
end

function M.summary(result, own_role, include_points)
	local own = own_role == "guest" and result.score.guest or result.score.host
	local other = own_role == "guest" and result.score.host or result.score.guest
	local verdict = result.won and "You won the set" or "You lost the set"
	local text = string.format("%s %d - %d", verdict, own, other)

	if include_points == false then
		return text
	end

	local points = M.points_line(result)
	if points == "" then
		return text
	end
	return text .. "\n" .. points
end

return M
