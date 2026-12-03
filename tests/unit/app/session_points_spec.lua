local t = require("tests.support.runner")
local FakeEnv = require("tests.support.fake_env")

local kHostLink = 'uni2.exe "?action=create&match=M123&token=TOK_HOST&api=https://rw.gg"'

local function match_json(env)
	return env:set_json("POINTS_MATCH", {
		id = "M123",
		status = "IN_PROGRESS",
		role = "host",
		firstTo = 3,
		score = { host = 2, guest = 1 },
		host = { displayName = "Zanaylo", steamId64 = "76561198000000001" },
		guest = { displayName = "Rival", steamId64 = "76561198000000002" },
	})
end

local function reach_in_match(env, app)
	local session = app.session
	local body = match_json(env)
	session:initialize()
	session:on_frame()
	session:on_frame()
	env:respond_next_http(200, body)
	env:set_lobby("555", "76561198000000001")
	session:on_frame()
	session:on_frame()
	env:respond_next_http(200, "{}")
	session:on_frame()
	env:respond_next_http(200, body)
	env.in_match = true
	env.is_online = true
end

local function open_live(env, app)
	app.live_link:on_frame()
	local _, id = env:last_socket()
	env:ws_emit(id, { type = "open" })
	env:ws_message(id, "WELCOME", { type = "welcome", player = { displayName = "Zanaylo", rank = "BP" } })
	return id
end

local function completed(env, id, overrides)
	overrides = overrides or {}
	env:ws_message(id, "COMPLETED_" .. (overrides.matchId or "M123"), {
		type = "match.completed",
		matchId = overrides.matchId or "M123",
		won = overrides.won ~= false,
		score = overrides.score or { 3, 1 },
		points = overrides.points or { before = 1428, after = 1451 },
		rank = overrides.rank or { before = "BP", after = "AP" },
	})
end

t.suite("app/session points", function()
	t.test("match.completed of the live match finishes it and shows the points", function()
		local env = FakeEnv.new({ command_line = kHostLink })
		local app = env:build_app()
		reach_in_match(env, app)
		local id = open_live(env, app)

		completed(env, id)

		t.assert_eq(app.session:view().phase, "finished")
		t.assert_eq(app.session:view().score.host, 3)
		t.assert_eq(app.session:scoreboard().points, 23)
		t.assert_contains(app.session:view().points_text, "+23 points")
		t.assert_contains(app.session:view().points_text, "1428 -> 1451")
		t.assert_contains(app.session:view().points_text, "B+ -> A+")
		local last = env.toasts[#env.toasts]
		t.assert_eq(last.kind, "success")
		t.assert_contains(last.text, "You won the set 3 - 1")
		t.assert_contains(last.text, "+23 points")
	end)

	t.test("a lost set shows the points taken away", function()
		local env = FakeEnv.new({ command_line = kHostLink })
		local app = env:build_app()
		reach_in_match(env, app)
		local id = open_live(env, app)

		completed(env, id, { won = false, score = { 1, 3 }, points = { before = 1451, after = 1433 }, rank = { before = "AP", after = "AP" } })

		t.assert_eq(app.session:scoreboard().points, -18)
		t.assert_contains(app.session:view().points_text, "-18 points")
		t.assert_contains(app.session:view().points_text, "rank A+")
		t.assert_contains(env.toasts[#env.toasts].text, "You lost the set 1 - 3")
	end)

	t.test("a set without points only tells the score", function()
		local env = FakeEnv.new({ command_line = kHostLink })
		local app = env:build_app()
		reach_in_match(env, app)
		local id = open_live(env, app)

		completed(env, id, { points = {}, rank = {} })

		t.assert_nil(app.session:scoreboard().points)
		t.assert_eq(app.session:view().points_text, "")
		t.assert_eq(env.toasts[#env.toasts].text, "You won the set 3 - 1")
	end)

	t.test("match.completed of another match only shows the toast", function()
		local env = FakeEnv.new()
		local app = env:build_app()
		app.session:initialize()
		local id = open_live(env, app)

		completed(env, id, { matchId = "OTHER" })

		t.assert_eq(app.session:view().phase, "off")
		t.assert_eq(app.session:view().points_text, "")
		t.assert_contains(env.toasts[#env.toasts].text, "+23 points")
	end)

	t.test("a match link points the live link at its API and wakes it", function()
		local env = FakeEnv.new()
		local app = env:build_app()
		app.session:initialize()
		app.live_link:on_frame()
		local _, id = env:last_socket()
		env:ws_emit(id, { type = "closed", code = 4404, reason = "" })
		t.assert_eq(app.live_link:state(), "stopped")

		env.launch_queries = { action = "create", match = "M7", token = "TK", api = "https://rw.gg" }
		env.now_ms = env.now_ms + 5000
		app.session:on_frame()
		app.live_link:on_frame()

		t.assert_eq(env:last_socket().url, "wss://rw.gg/api/im/v1/ws")
	end)

	t.test("the points of each game show in the slide without a duplicate toast", function()
		local env = FakeEnv.new({ command_line = kHostLink })
		local app = env:build_app()
		reach_in_match(env, app)
		local id = open_live(env, app)
		local toasts = #env.toasts

		env:ws_message(id, "GAME_2", {
			type = "game.reported",
			matchId = "M123",
			role = "host",
			gameNumber = 2,
			score = { 1, 1 },
			firstTo = 3,
			points = { before = 1440, after = 1428 },
			rank = { before = "BP", after = "BP" },
		})

		t.assert_eq(app.session:scoreboard().points, -12)
		t.assert_contains(app.session:view().game_points_text, "Game 2: -12 points")
		t.assert_eq(#env.toasts, toasts)

		app.session:on_game_started()
		t.assert_nil(app.session:scoreboard().points)
	end)

	t.test("game.reported falls back to a toast on an older core without uni2.rml", function()
		local env = FakeEnv.new({ command_line = kHostLink })
		env.api.rml = nil
		local app = env:build_app()
		reach_in_match(env, app)
		local id = open_live(env, app)

		env:ws_message(id, "GAME_2_OLD", {
			type = "game.reported",
			matchId = "M123",
			role = "host",
			gameNumber = 2,
			score = { 1, 1 },
			firstTo = 3,
			points = { before = 1440, after = 1428 },
			rank = { before = "BP", after = "BP" },
		})

		t.assert_contains(env.toasts[#env.toasts].text, "Game 2: -12 points")
	end)

	t.test("a game reported without points changes nothing", function()
		local env = FakeEnv.new({ command_line = kHostLink })
		local app = env:build_app()
		reach_in_match(env, app)
		local id = open_live(env, app)
		local toasts = #env.toasts

		env:ws_message(id, "GAME_PLAIN", { type = "game.reported", matchId = "M123", gameNumber = 1, score = { 1, 0 } })

		t.assert_nil(app.session:scoreboard().points)
		t.assert_eq(#env.toasts, toasts)
	end)

	t.test("the last game's points win over the set total on the screen", function()
		local env = FakeEnv.new({ command_line = kHostLink })
		local app = env:build_app()
		reach_in_match(env, app)
		local id = open_live(env, app)

		env:ws_message(id, "GAME_LAST", {
			type = "game.reported",
			matchId = "M123",
			gameNumber = 4,
			points = { before = 1440, after = 1451 },
		})
		completed(env, id)

		t.assert_eq(app.session:scoreboard().points, 11)
	end)

	t.test("game.reported places host and guest on their screen sides in the RmlUi slide", function()
		local env = FakeEnv.new({ command_line = kHostLink, language = "pt" })
		local app = env:build_app()
		reach_in_match(env, app)
		local id = open_live(env, app)
		env.local_side = 1

		env:ws_message(id, "GAME_SLIDE", {
			type = "game.reported",
			matchId = "M123",
			role = "host",
			gameNumber = 3,
			players = {
				host = {
					displayName = "Zanaylo",
					points = { before = 1200, after = 1215 },
					rank = { before = "CP", after = "B", change = "promote" },
				},
				guest = {
					displayName = "Rival",
					points = { before = 1300, after = 1285 },
					rank = { before = "B", after = "B", change = "none" },
				},
			},
		})

		local doc = env.rml_docs[1]
		t.assert_not_nil(doc)
		t.assert_true(doc.visible)
		t.assert_eq(doc.texts["#rw-left .rw-name"], "Rival")
		t.assert_eq(doc.texts["#rw-right .rw-name"], "Zanaylo")
		t.assert_eq(doc.texts["#rw-right .rw-tag"], "PROMOVIDO - B")
	end)

	t.test("match.completed does not replay the slide if the final game already showed it", function()
		local env = FakeEnv.new({ command_line = kHostLink })
		local app = env:build_app()
		reach_in_match(env, app)
		local id = open_live(env, app)

		env:ws_message(id, "GAME_FINAL", {
			type = "game.reported",
			matchId = "M123",
			role = "host",
			gameNumber = 4,
			players = {
				host = { displayName = "Zanaylo", points = { before = 1440, after = 1451 }, rank = { before = "BP", after = "BP", change = "none" } },
				guest = { displayName = "Rival", points = { before = 1400, after = 1389 }, rank = { before = "BP", after = "BP", change = "none" } },
			},
		})
		completed(env, id, {
			points = { before = 1400, after = 1451 },
		})

		t.assert_eq(env.rml_docs[1].texts["#rw-left .rw-old"], "1440")
	end)

	t.test("hiding match results suppresses slide, HUD points, window text, and toast points", function()
		local env = FakeEnv.new({ command_line = kHostLink })
		env.config_store["RankWars.ShowResults"] = 0
		local app = env:build_app()
		reach_in_match(env, app)
		local id = open_live(env, app)
		local toasts_before = #env.toasts

		env:ws_message(id, "GAME_HIDDEN", {
			type = "game.reported",
			matchId = "M123",
			role = "host",
			gameNumber = 2,
			points = { before = 1440, after = 1428 },
			rank = { before = "BP", after = "BP" },
		})

		t.assert_nil(env.rml_docs[1])
		t.assert_nil(app.session:scoreboard().points)
		t.assert_eq(app.session:view().game_points_text, "")
		t.assert_eq(#env.toasts, toasts_before)

		completed(env, id)

		t.assert_nil(env.rml_docs[1])
		t.assert_nil(app.session:scoreboard().points)
		t.assert_eq(app.session:view().points_text, "")
		t.assert_eq(env.toasts[#env.toasts].text, "You won the set 3 - 1")
	end)
end)
