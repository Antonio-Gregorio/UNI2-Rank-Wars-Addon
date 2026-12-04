local t = require("tests.support.runner")
local FakeEnv = require("tests.support.fake_env")

t.suite("presentation/window", function()
	t.test("renders status, toggles HUD checkbox, and copies sandbox guest link", function()
		local env = FakeEnv.new({
			command_line = 'uni2.exe "?action=create&match=M5&token=T5&api=https://rw.gg"',
		})
		env.fs_store[".\\addon.ini"] = "[Addon]\nVersion = 1.0.0\n"
		local app = env:build_app()

		app.session:initialize()
		app.session:on_frame()
		app.session:on_frame()
		env:respond_next_http(200, env:set_json("SB_VIEW", {
			id = "M5",
			status = "IN_PROGRESS",
			role = "host",
			firstTo = 3,
			score = { host = 1, guest = 2 },
			host = { displayName = "Zanaylo", steamId64 = "1" },
			guest = { displayName = "Rival", steamId64 = "2" },
			sandbox = true,
			joinRoomUrl = "https://rw.gg/join/M5",
		}))

		env.ui_clicks["Copy the guest's link"] = true
		env.ui_checkbox_change = false
		app.window:draw()

		t.assert_eq(env.ui_clipboard, "https://rw.gg/join/M5")
		t.assert_false(app.hud:is_visible())
		t.assert_eq(app.window.version_label, "v1.0.0")
		t.assert_eq(env.ui_tab_bars, 0)
		local saw_version = false
		for _, text in ipairs(env.ui_texts) do
			if text == "v1.0.0" then
				saw_version = true
				break
			end
		end
		t.assert_true(saw_version)
	end)

	t.test("handles abort confirmation flow and test match creation", function()
		local env = FakeEnv.new({
			command_line = 'uni2.exe "?action=create&match=M6&token=T6&api=https://rw.gg"',
		})
		env.config_store["RankWars.TestTools"] = 1
		env.config_store["RankWars.TestApi"] = "https://rw.gg"
		env.config_store["RankWars.TestPassword"] = "pass"
		local app = env:build_app()

		app.session:initialize()
		app.session:on_frame()

		env.ui_clicks["Cancel this match"] = true
		app.window:draw()
		t.assert_true(app.window.confirming)

		env.ui_clicks["Cancel this match"] = false
		env.ui_clicks["Cancel the match"] = true
		env.ui_inputs["##rw_reason"] = "lag"
		app.window:draw()
		t.assert_false(app.window.confirming)

		app.session:on_frame()
		env:respond_next_http(200, "{}")
		app.session:on_frame()
		local abort_req = env:respond_next_http(200, "{}")
		t.assert_contains(abort_req.body, "lag")

		env.ui_clicks["Cancel the match"] = false
		env.ui_collapsing_open = true
		env.ui_clicks["Create a test match"] = true
		env.ui_clicks["Show the test HUD"] = true
		app.window:draw()

		t.assert_true(app.hud:is_previewing())
		t.assert_eq(app.session:view().phase, "creating_test")
	end)

	t.test("shows the set points once Rank Wars sends them", function()
		local env = FakeEnv.new({
			command_line = 'uni2.exe "?action=create&match=M5&token=T5&api=https://rw.gg"',
		})
		local app = env:build_app()
		app.session:initialize()
		app.session:on_frame()
		app.session:on_set_completed({
			match = "M5",
			won = true,
			score = { host = 3, guest = 0 },
			before = 1000,
			after = 1030,
			delta = 30,
			rank_before = "C",
			rank_after = "C+",
		})

		app.window:draw()

		local saw_points = false
		for _, text in ipairs(env.ui_texts) do
			if text == "+30 points (1000 -> 1030), rank C -> C+" then
				saw_points = true
			end
		end
		t.assert_true(saw_points)
	end)

	t.test("offers the next game of a replay set and stops on request", function()
		local env = FakeEnv.new()
		local app = env:build_app()
		local viewer = app.replay_viewer
		env:set_json("WIN_SET", {
			matchId = "M1",
			host = "Yuko",
			guest = "KozuP",
			replays = { { id = "r1", gameNumber = 1 }, { id = "r2", gameNumber = 2 } },
		})
		viewer:start({ replay = "r1", match = "M1", api = "https://rw.gg", token = "RT" }, false)
		viewer:on_frame()
		env:respond_next_http(200, "WIN_SET")
		viewer:on_frame()
		env:respond_next_http(200, "BYTES_1")
		viewer:on_frame()
		env:respond_next_http(200, "BYTES_2")
		env:set_scene(env.api.offsets.SCENE_MAIN_MENU, 30)
		viewer:on_frame()
		env.in_match = true
		viewer:on_frame()
		env.in_match = false
		viewer:on_frame()

		app.window:draw()

		local saw_names = false
		local saw_count = false
		for _, text in ipairs(env.ui_texts) do
			if text == "Yuko vs KozuP" then
				saw_names = true
			end
			if text == "Watched 1 of 2" then
				saw_count = true
			end
		end
		t.assert_true(saw_names)
		t.assert_true(saw_count)
		t.assert_eq(env.ui_tab_items[1].label, "Match")
		t.assert_eq(env.ui_tab_items[2].label, "Replays")
		t.assert_true(env.ui_tab_items[2].select)

		env.ui_clicks["Watch game 2"] = true
		app.window:draw()
		t.assert_false(env.ui_tab_items[4].select)
		t.assert_eq(viewer:stage(), "waiting")

		env.ui_clicks["Watch game 2"] = false
		viewer:on_frame()
		env.in_match = true
		viewer:on_frame()
		env.in_match = false
		viewer:on_frame()
		t.assert_eq(viewer:stage(), "off")
	end)

	t.test("stop watching leaves the set", function()
		local env = FakeEnv.new()
		local app = env:build_app()
		local viewer = app.replay_viewer
		env:set_json("WIN_SET2", {
			matchId = "M1",
			replays = { { id = "r1", gameNumber = 1 }, { id = "r2", gameNumber = 2 } },
		})
		viewer:start({ replay = "r1", match = "M1", api = "https://rw.gg", token = "RT" }, false)
		viewer:on_frame()
		env:respond_next_http(200, "WIN_SET2")
		viewer:on_frame()
		env:respond_next_http(200, "BYTES_1")
		env:set_scene(env.api.offsets.SCENE_MAIN_MENU, 30)
		viewer:on_frame()
		env.in_match = true
		viewer:on_frame()
		env.in_match = false
		viewer:on_frame()

		env.ui_clicks["Stop watching"] = true
		app.window:draw()

		t.assert_eq(viewer:stage(), "off")
	end)

	t.test("an older core without tabs still shows the replays", function()
		local env = FakeEnv.new()
		env.api.ui.begin_tab_bar = nil
		local app = env:build_app()
		local viewer = app.replay_viewer
		env:set_json("WIN_SET3", {
			matchId = "M1",
			replays = { { id = "r1", gameNumber = 1 }, { id = "r2", gameNumber = 2 } },
		})
		viewer:start({ replay = "r1", match = "M1", api = "https://rw.gg", token = "RT" }, false)
		viewer:on_frame()
		env:respond_next_http(200, "WIN_SET3")
		viewer:on_frame()
		env:respond_next_http(200, "BYTES_1")
		viewer:on_frame()
		env:respond_next_http(200, "BYTES_2")
		env:set_scene(env.api.offsets.SCENE_MAIN_MENU, 30)
		viewer:on_frame()
		env.in_match = true
		viewer:on_frame()
		env.in_match = false
		viewer:on_frame()

		env.ui_clicks["Watch game 2"] = true
		app.window:draw()

		t.assert_eq(#env.ui_tab_items, 0)
		t.assert_eq(viewer:stage(), "waiting")
	end)

	t.test("a found match hides the opponent until accepted from the window", function()
		local env = FakeEnv.new()
		local app = env:build_app()
		app.session:initialize()
		app.live_link:on_frame()
		local socket, id = env:last_socket()
		env:ws_emit(id, { type = "open" })
		env:ws_message(id, "W_WELCOME", { type = "welcome", player = { displayName = "Zanaylo" }, state = "idle" })
		env:ws_message(id, "W_FOUND", {
			type = "match.found",
			matchId = "M1",
			role = "guest",
			firstTo = 5,
			you = { accepted = false },
			opponent = { displayName = "MILDAS", rank = "S" },
		})

		env.ui_clicks["Accept"] = true
		app.window:draw()

		local saw_hidden_offer = false
		local saw_opponent = false
		for _, text in ipairs(env.ui_texts) do
			if text == "Match found" then
				saw_hidden_offer = true
			end
			if text:find("MILDAS", 1, true) then
				saw_opponent = true
			end
		end
		t.assert_true(saw_hidden_offer)
		t.assert_false(saw_opponent)
		t.assert_eq(socket.sent[#socket.sent], '{"matchId":"M1","type":"accept"}')

		env.ui_clicks["Accept"] = false
		env.ui_texts = {}
		env:ws_message(id, "W_ACCEPTED", { type = "accept.result", matchId = "M1", status = "waiting" })
		app.window:draw()

		local saw_revealed_offer = false
		for _, text in ipairs(env.ui_texts) do
			if text == "Match found: MILDAS (S)" then
				saw_revealed_offer = true
			end
		end
		t.assert_true(saw_revealed_offer)
	end)

	t.test("draws the logo in the header and previews the rank slide from test tools", function()
		local env = FakeEnv.new()
		env.fs_store[".\\ui\\logo.png"] = "\137PNG\r\n\26\n"
		env.config_store["RankWars.TestTools"] = 1
		local app = env:build_app()

		env.ui_clicks["Test rank slide"] = true
		app.window:draw()

		t.assert_eq(#env.ui_drawn_images, 1)
		t.assert_eq(env.images[1].path, ".\\ui\\logo.png")
		t.assert_true(app.rank_slide:is_playing())
	end)

	t.test("shows the queue card and requires clicking Create lobby or Join lobby", function()
		local env = FakeEnv.new()
		local app = env:build_app()
		app.session:initialize()
		app.live_link:on_frame()
		local _, id = env:last_socket()
		env:ws_emit(id, { type = "open" })
		env:ws_message(id, "W_SEARCH", {
			type = "welcome",
			player = { displayName = "Zanaylo" },
			state = "searching",
			message = { type = "queue.searching", since = "2026-11-28T20:14:03.000Z", character = "hyde" },
		})

		app.window:draw()

		local saw_queue = false
		local saw_chara = false
		for _, text in ipairs(env.ui_texts) do
			if text:find("In queue", 1, true) then
				saw_queue = true
			end
			if text == "Character: Hyde" then
				saw_chara = true
			end
		end
		t.assert_true(saw_queue)
		t.assert_true(saw_chara)

		env:ws_message(id, "W_HOST_READY", {
			type = "match.ready",
			matchId = "M9",
			role = "host",
			action = "create",
			firstTo = 5,
			opponent = { displayName = "MILDAS", rank = "S" },
			room = { api = "https://rw.gg", matchId = "M9", token = "rwh_9" },
		})

		app.window:draw()
		t.assert_eq(app.session:view().match, "")

		env.ui_clicks["Create lobby"] = true
		app.window:draw()
		t.assert_eq(app.session:view().match, "M9")
		t.assert_true(app.session:view().is_host)
	end)

	t.test("hides match result values and opponent rank when Show match results is unchecked", function()
		local env = FakeEnv.new({
			command_line = 'uni2.exe "?action=create&match=M5&token=T5&api=https://rw.gg"',
		})
		local app = env:build_app()
		app.session:initialize()
		app.session:on_frame()

		t.assert_true(app.session:shows_results())
		env.ui_checkbox_changes["Show match results"] = false
		app.window:draw()

		t.assert_false(app.session:shows_results())
		t.assert_eq(env.config_store["RankWars.ShowResults"], 0)

		app.session:on_set_completed({
			match = "M5",
			won = true,
			score = { host = 3, guest = 1 },
			before = 1000,
			after = 1030,
			delta = 30,
			rank_before = "C",
			rank_after = "C+",
		})

		env.ui_texts = {}
		app.window:draw()
		for _, text in ipairs(env.ui_texts) do
			t.assert_false(text:find("points", 1, true) ~= nil)
			t.assert_false(text:find("1030", 1, true) ~= nil)
		end
	end)

	local function saw_text(env, wanted)
		for _, text in ipairs(env.ui_texts) do
			if text == wanted then
				return true
			end
		end
		return false
	end

	t.test("Test sound previews the match found sound", function()
		-- Arrange
		local env = FakeEnv.new()
		local app = env:build_app()
		env.ui_clicks["Test sound"] = true

		-- Act
		app.window:draw()

		-- Assert
		t.assert_eq(#env.sound_plays, 1)
		t.assert_eq(env.sound_plays[1].kind, "archive")
	end)

	t.test("Choose audio opens the picker and the chosen file shows up", function()
		-- Arrange
		local env = FakeEnv.new()
		local app = env:build_app()
		env.fs_store["C:\\Audio\\custom.mp3"] = "ID3"
		env.ui_clicks["Choose audio"] = true
		app.window:draw()
		env.ui_clicks["Choose audio"] = false
		env.picked_file = "C:\\Audio\\custom.mp3"
		env.ui_texts = {}

		-- Act
		app.sound_picker:on_frame()
		app.window:draw()

		-- Assert
		t.assert_eq(#env.file_dialogs, 1)
		t.assert_eq(app.sound_settings:path(), "C:\\Audio\\custom.mp3")
		t.assert_true(saw_text(env, "Sound: custom.mp3"))
	end)

	t.test("Use default goes back to UNI2's Encounter sound", function()
		-- Arrange
		local env = FakeEnv.new()
		local app = env:build_app()
		env.fs_store["C:\\Audio\\custom.mp3"] = "ID3"
		app.match_alert:choose("C:\\Audio\\custom.mp3")
		env.ui_clicks["Use default"] = true

		-- Act
		app.window:draw()
		env.ui_clicks["Use default"] = false
		env.ui_texts = {}
		app.window:draw()

		-- Assert
		t.assert_false(app.match_alert:is_custom())
		t.assert_true(saw_text(env, "Sound: UNI2 Encounter (default)"))
	end)

	t.test("a missing file is flagged in the window", function()
		-- Arrange
		local env = FakeEnv.new()
		env.config_store["RankWars.MatchSoundPath"] = "C:\\Missing\\deleted.ogg"
		local app = env:build_app()

		-- Act
		app.window:draw()

		-- Assert
		t.assert_true(saw_text(env, "Sound file not found: deleted.ogg"))
	end)

	t.test("unticking the box switches the sound off", function()
		-- Arrange
		local env = FakeEnv.new()
		local app = env:build_app()
		env.ui_checkbox_changes["Match found sound"] = false

		-- Act
		app.window:draw()

		-- Assert
		t.assert_false(app.sound_settings:is_enabled())
		t.assert_eq(env.config_store["RankWars.MatchSoundEnabled"], 0)
	end)

	t.test("the volume is saved once the slider is let go", function()
		-- Arrange
		local env = FakeEnv.new()
		local app = env:build_app()
		env.ui_slider = 40

		-- Act
		app.window:draw()
		local while_dragging = env.config_store["RankWars.MatchSoundVolume"]
		env.ui_slider = nil
		app.window:draw()

		-- Assert
		t.assert_nil(while_dragging)
		t.assert_eq(env.config_store["RankWars.MatchSoundVolume"], 40)
	end)

	t.test("the formats are listed in the Choose audio tooltip", function()
		-- Arrange
		local env = FakeEnv.new()
		local app = env:build_app()
		env.ui_hovered = true

		-- Act
		app.window:draw()

		-- Assert
		local saw_formats = false
		for _, tip in ipairs(env.ui_tooltips) do
			if tip:find(".wav, .ogg (Vorbis) or .mp3", 1, true) then
				saw_formats = true
			end
		end
		t.assert_true(saw_formats)
	end)
end)
