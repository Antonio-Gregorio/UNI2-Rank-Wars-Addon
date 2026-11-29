local t = require("tests.support.runner")
local FakeEnv = require("tests.support.fake_env")

t.suite("presentation/hud", function()
	local env
	local hud

	t.before_each(function()
		env = FakeEnv.new()
		hud = env:build_app().hud
	end)

	t.test("draws nothing outside a match or when hidden, offline, or spectating", function()
		local board = { is_host = true, score = { host = 2, guest = 1 }, first_to = 3 }
		local function get_board()
			return board
		end

		hud:draw(get_board)
		t.assert_eq(#env.draw_fills, 0)

		env.in_match = true
		hud:draw(get_board)
		t.assert_eq(#env.draw_fills, 0)

		env.is_online = true
		env.is_spectating = true
		hud:draw(get_board)
		t.assert_eq(#env.draw_fills, 0)

		env.is_spectating = false
		hud:set_visible(false)
		t.assert_eq(env.config_store["RankWars.ShowHud"], 0)
		hud:draw(get_board)
		t.assert_eq(#env.draw_fills, 0)
	end)

	t.test("draws score pips for live match and preview mode", function()
		env.in_match = true
		env.is_online = true
		hud:draw(function()
			return { is_host = false, score = { host = 1, guest = 2 }, first_to = 3 }
		end)
		t.assert_eq(#env.draw_fills, 36)

		env.draw_fills = {}
		env.is_online = false
		hud:set_previewing(true)
		hud:draw(function()
			return nil
		end)
		t.assert_eq(#env.draw_fills, 60)
	end)

	t.test("writes the points big, over the player's own result panel when RmlUi is unavailable", function()
		env.api.rml = nil
		hud = env:build_app().hud
		env.in_match = true
		env.is_online = true

		hud:draw(function()
			return { is_host = true, score = { host = 3, guest = 1 }, first_to = 3, points = 23 }
		end)

		t.assert_eq(#env.draw_texts, 2)
		local shadow = env.draw_texts[1]
		local text = env.draw_texts[2]
		t.assert_eq(text.text, "+23 PTS")
		t.assert_eq(text.x, 360)
		t.assert_eq(text.align, 1)
		t.assert_eq(text.colour, 0xFF34D15C)
		t.assert_true(text.layer > 927)
		t.assert_eq(text.scale, 200)
		t.assert_eq(shadow.colour, 0xFF000000)
		t.assert_eq(shadow.x, 362)
	end)

	t.test("lost points go under the right side in red when the player is on the right", function()
		env.api.rml = nil
		hud = env:build_app().hud
		env.in_match = true
		env.is_online = true
		env.local_side = 1

		hud:draw(function()
			return { is_host = false, score = { host = 3, guest = 1 }, first_to = 3, points = -18 }
		end)

		t.assert_eq(env.draw_texts[2].text, "-18 PTS")
		t.assert_eq(env.draw_texts[2].x, 920)
		t.assert_eq(env.draw_texts[2].colour, 0xFFDC1A33)
	end)

	t.test("skips the legacy D3D9 points text when the RmlUi slide is supported", function()
		env.in_match = true
		env.is_online = true

		hud:draw(function()
			return { is_host = true, score = { host = 3, guest = 1 }, first_to = 3, points = 23 }
		end)

		t.assert_eq(#env.draw_texts, 0)
	end)

	t.test("no points, no text", function()
		env.in_match = true
		env.is_online = true

		hud:draw(function()
			return { is_host = true, score = { host = 1, guest = 0 }, first_to = 3 }
		end)

		t.assert_eq(#env.draw_texts, 0)
	end)
end)
