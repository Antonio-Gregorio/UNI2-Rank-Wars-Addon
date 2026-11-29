local t = require("tests.support.runner")
local FakeEnv = require("tests.support.fake_env")

local function set_json(env, replays)
	return env:set_json("REPLAY_SET", {
		matchId = "M1",
		firstTo = 2,
		score = { 2, 1 },
		host = "Yuko",
		guest = "KozuP",
		replays = replays or {
			{ id = "r1", gameNumber = 1 },
			{ id = "r2", gameNumber = 2 },
			{ id = "r3", gameNumber = 3 },
		},
	})
end

local function set_link(replay)
	return { replay = replay or "r1", match = "M1", api = "https://rw.gg", token = "RT" }
end

local function answer_next(env, viewer, status, body)
	viewer:on_frame()
	return env:respond_next_http(status, body)
end

local function play_through(env, viewer)
	env.in_match = true
	viewer:on_frame()
	env.in_match = false
	viewer:on_frame()
end

local function settle_main_menu(env, viewer)
	env:set_scene(env.api.offsets.SCENE_MAIN_MENU, 30)
	viewer:on_frame()
end

t.suite("app/replay_viewer", function()
	local app
	local env
	local viewer

	t.before_each(function()
		env = FakeEnv.new()
		app = env:build_app()
		viewer = app.replay_viewer
	end)

	t.test("refuses to start while a match is live", function()
		viewer:start({ replay = "r1", match = "", api = "https://rw.gg", token = "T" }, true)

		t.assert_eq(viewer:stage(), "off")
		t.assert_eq(#env.toasts, 1)
		t.assert_eq(env.toasts[1].kind, "warning")
	end)

	t.test("leaves training battle, ignores stale is_training on main menu, and plays even with capped scene_frames", function()
		env.is_training = true
		env:set_scene(env.api.offsets.SCENE_BATTLE, 90)
		viewer:start({ replay = "rep_7", match = "", api = "https://rw.gg", token = "RT" }, false)
		viewer:on_frame()

		local req = env:respond_next_http(200, "REPLAY_BYTES")
		t.assert_contains(req.url, "/replays/rep_7")
		t.assert_eq(viewer:stage(), "waiting")
		t.assert_eq(env.fs_store["UNI2-IM\\Replays\\RankWars_rep_7.rep"], "REPLAY_BYTES")

		viewer:on_frame()
		t.assert_eq(env.leave_training_calls, 1)
		t.assert_eq(#env.playback_requests, 0)

		env:set_scene(env.api.offsets.SCENE_MAIN_MENU, 4)
		for _ = 1, 29 do
			viewer:on_frame()
		end
		t.assert_eq(#env.playback_requests, 0)
		t.assert_eq(env.leave_training_calls, 1)

		viewer:on_frame()
		t.assert_eq(#env.playback_requests, 1)
		t.assert_eq(viewer:stage(), "playing")
		t.assert_eq(env.toasts[#env.toasts].kind, "success")
	end)

	t.test("reports HTTP 401/404 and file write errors cleanly", function()
		viewer:start({ replay = "r401", match = "", api = "https://rw.gg", token = "RT" }, false)
		viewer:on_frame()
		env:respond_next_http(401, "")
		t.assert_eq(viewer:stage(), "off")
		t.assert_contains(env.toasts[#env.toasts].text, "expired")

		viewer:start({ replay = "r404", match = "", api = "https://rw.gg", token = "RT" }, false)
		viewer:on_frame()
		env:respond_next_http(404, "")
		t.assert_contains(env.toasts[#env.toasts].text, "not on Rank Wars")

		env.fs_write_ok = false
		viewer:start({ replay = "rfs", match = "", api = "https://rw.gg", token = "RT" }, false)
		viewer:on_frame()
		env:respond_next_http(200, "DATA")
		t.assert_contains(env.toasts[#env.toasts].text, "could not be saved")
	end)

	t.test("reports patch loading and playback errors and supports cancellation", function()
		viewer:start({ replay = "rcancel", match = "", api = "https://rw.gg", token = "RT" }, false)
		viewer:cancel()
		t.assert_eq(viewer:stage(), "off")

		env.is_loading_patch = true
		viewer:start({ replay = "rpatch", match = "", api = "https://rw.gg", token = "RT" }, false)
		viewer:on_frame()
		env:respond_next_http(200, "DATA")
		env:set_scene(env.api.offsets.SCENE_MAIN_MENU, 30)
		viewer:on_frame()
		t.assert_contains(env.toasts[#env.toasts].text, "loading game version")

		env.is_loading_patch = false
		env.playback_ok = false
		env.playback_err = "busy"
		viewer:start({ replay = "rerr", match = "", api = "https://rw.gg", token = "RT" }, false)
		viewer:on_frame()
		env:respond_next_http(200, "DATA")
		viewer:on_frame()
		t.assert_eq(env.toasts[#env.toasts].kind, "error")
		t.assert_contains(env.toasts[#env.toasts].text, "busy")
	end)

	t.test("a set link lists the set and downloads the linked game and the ones after it", function()
		viewer:start(set_link("r2"), false)

		local list_req = answer_next(env, viewer, 200, set_json(env))
		t.assert_contains(list_req.url, "/replays/set/M1")
		t.assert_eq(viewer:stage(), "downloading")

		local first = answer_next(env, viewer, 200, "BYTES_2")
		t.assert_contains(first.url, "/replays/r2")
		t.assert_eq(viewer:stage(), "waiting")

		local second = answer_next(env, viewer, 200, "BYTES_3")
		t.assert_contains(second.url, "/replays/r3")
		t.assert_nil(env:pop_http())
		t.assert_eq(env.fs_store["UNI2-IM\\Replays\\RankWars_r3.rep"], "BYTES_3")
	end)

	t.test("after a game of the set ends, the next one waits for the button", function()
		viewer:start(set_link("r1"), false)
		answer_next(env, viewer, 200, set_json(env))
		answer_next(env, viewer, 200, "BYTES_1")
		answer_next(env, viewer, 200, "BYTES_2")
		answer_next(env, viewer, 200, "BYTES_3")
		settle_main_menu(env, viewer)
		t.assert_eq(viewer:stage(), "playing")

		play_through(env, viewer)

		t.assert_eq(viewer:stage(), "next_ready")
		t.assert_true(env.windows["rank_wars"].open)
		t.assert_contains(env.toasts[#env.toasts].text, "Watch game 2")
		local view = viewer:view()
		t.assert_eq(view.watched, 1)
		t.assert_eq(view.next_game, 2)
		t.assert_eq(view.total, 3)
		t.assert_true(view.next_downloaded)
		t.assert_true(view.can_choose)
		t.assert_eq(view.host, "Yuko")
		t.assert_eq(#view.remaining, 2)
		t.assert_eq(view.remaining[1].game, 2)
		t.assert_eq(view.remaining[2].game, 3)
		t.assert_eq(#env.playback_requests, 1)

		viewer:watch_next()
		settle_main_menu(env, viewer)

		t.assert_eq(#env.playback_requests, 2)
		t.assert_eq(env.playback_requests[2], "UNI2-IM\\Replays\\RankWars_r2.rep")
	end)

	t.test("the last game of the set ends the viewer", function()
		viewer:start(set_link("r3"), false)
		answer_next(env, viewer, 200, set_json(env))
		answer_next(env, viewer, 200, "BYTES_3")
		settle_main_menu(env, viewer)

		play_through(env, viewer)

		t.assert_eq(viewer:stage(), "off")
		t.assert_contains(env.toasts[#env.toasts].text, "last game of the set")
	end)

	t.test("a single replay ends quietly", function()
		viewer:start({ replay = "solo", match = "", api = "https://rw.gg", token = "RT" }, false)
		answer_next(env, viewer, 200, "BYTES")
		settle_main_menu(env, viewer)
		local toasts = #env.toasts

		play_through(env, viewer)

		t.assert_eq(viewer:stage(), "off")
		t.assert_eq(#env.toasts, toasts)
	end)

	t.test("a game that failed to download is skipped", function()
		viewer:start(set_link("r1"), false)
		answer_next(env, viewer, 200, set_json(env))
		answer_next(env, viewer, 200, "BYTES_1")
		answer_next(env, viewer, 404, "")
		answer_next(env, viewer, 200, "BYTES_3")
		settle_main_menu(env, viewer)

		play_through(env, viewer)

		t.assert_eq(viewer:view().next_game, 3)
	end)

	t.test("watching the next game waits for its download", function()
		viewer:start(set_link("r1"), false)
		answer_next(env, viewer, 200, set_json(env))
		answer_next(env, viewer, 200, "BYTES_1")
		settle_main_menu(env, viewer)
		play_through(env, viewer)
		t.assert_false(viewer:view().next_downloaded)

		viewer:watch_next()
		t.assert_eq(viewer:stage(), "downloading")
		answer_next(env, viewer, 200, "BYTES_2")
		t.assert_eq(viewer:stage(), "waiting")
	end)

	t.test("falls back to the linked replay when the set cannot be listed", function()
		viewer:start(set_link("r2"), false)
		answer_next(env, viewer, 404, "")

		local single = answer_next(env, viewer, 200, "BYTES_2")

		t.assert_contains(single.url, "/replays/r2")
		t.assert_eq(viewer:stage(), "waiting")
	end)

	t.test("falls back to the linked replay when it is not in the set", function()
		viewer:start(set_link("other"), false)
		answer_next(env, viewer, 200, set_json(env))

		local single = answer_next(env, viewer, 200, "BYTES")

		t.assert_contains(single.url, "/replays/other")
	end)

	t.test("any remaining game can be chosen, and the skipped ones stay on the list", function()
		viewer:start(set_link("r1"), false)
		answer_next(env, viewer, 200, set_json(env))
		answer_next(env, viewer, 200, "BYTES_1")
		answer_next(env, viewer, 200, "BYTES_2")
		answer_next(env, viewer, 200, "BYTES_3")
		settle_main_menu(env, viewer)
		play_through(env, viewer)

		viewer:watch_game(3)
		t.assert_eq(viewer:view().playing_game, 3)
		settle_main_menu(env, viewer)
		t.assert_eq(env.playback_requests[2], "UNI2-IM\\Replays\\RankWars_r3.rep")
		play_through(env, viewer)

		t.assert_eq(viewer:stage(), "next_ready")
		local view = viewer:view()
		t.assert_eq(view.watched, 2)
		t.assert_eq(#view.remaining, 1)
		t.assert_eq(view.remaining[1].game, 2)
		t.assert_eq(view.next_game, 2)
	end)

	t.test("a watched or unknown game cannot be chosen", function()
		viewer:start(set_link("r1"), false)
		answer_next(env, viewer, 200, set_json(env))
		answer_next(env, viewer, 200, "BYTES_1")
		answer_next(env, viewer, 200, "BYTES_2")
		answer_next(env, viewer, 200, "BYTES_3")
		settle_main_menu(env, viewer)
		play_through(env, viewer)

		viewer:watch_game(1)
		viewer:watch_game(9)

		t.assert_eq(viewer:stage(), "next_ready")
	end)

	t.test("the window is asked once to show the replays tab", function()
		viewer:start(set_link("r1"), false)
		answer_next(env, viewer, 200, set_json(env))
		answer_next(env, viewer, 200, "BYTES_1")
		settle_main_menu(env, viewer)
		t.assert_false(viewer:take_focus())

		play_through(env, viewer)

		t.assert_true(viewer:take_focus())
		t.assert_false(viewer:take_focus())
	end)

	t.test("the set stays on view while a game plays", function()
		viewer:start(set_link("r2"), false)
		answer_next(env, viewer, 200, set_json(env))
		answer_next(env, viewer, 200, "BYTES_2")

		local view = viewer:view()
		t.assert_false(view.can_choose)
		t.assert_eq(view.playing_game, 2)
		t.assert_eq(view.stage, "waiting")
		t.assert_eq(#view.remaining, 1)
		t.assert_false(view.remaining[1].downloaded)
	end)

	t.test("stop ends the set", function()
		viewer:start(set_link("r1"), false)
		answer_next(env, viewer, 200, set_json(env))
		answer_next(env, viewer, 200, "BYTES_1")
		answer_next(env, viewer, 200, "BYTES_2")
		answer_next(env, viewer, 200, "BYTES_3")
		settle_main_menu(env, viewer)
		play_through(env, viewer)

		viewer:stop()

		t.assert_eq(viewer:stage(), "off")
		t.assert_nil(viewer:view())
	end)
end)
