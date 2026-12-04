local t = require("tests.support.runner")
local FakeEnv = require("tests.support.fake_env")

local function connect(env, app)
	app.session:initialize()
	app.live_link:on_frame()
	local socket, id = env:last_socket()
	env:ws_emit(id, { type = "open" })
	env:ws_message(id, "WELCOME", { type = "welcome", player = { displayName = "Zanaylo", rank = "B" }, state = "idle" })
	return socket, id
end

local function found(env, id, accepted)
	env:ws_message(id, "FOUND", {
		type = "match.found",
		matchId = "M1",
		role = "guest",
		firstTo = 5,
		you = { character = "wal", accepted = accepted == true },
		opponent = { displayName = "MILDAS", rank = "S", character = "zoh" },
	})
end

local function guest_room()
	return {
		api = "https://rw.gg",
		matchId = "M1",
		token = "rwg_1",
		lobbyId = "109775241608649331",
		ownerSteamId = "76561198273140692",
	}
end

t.suite("app/matchmaking", function()
	local env
	local app

	t.before_each(function()
		env = FakeEnv.new()
		app = env:build_app()
	end)

	t.test("a found match hides the opponent until accepted", function()
		local _, id = connect(env, app)

		found(env, id)

		local view = app.matchmaking:view()
		t.assert_eq(view.opponent, "")
		t.assert_eq(view.opponent_rank, "")
		t.assert_eq(view.first_to, 5)
		t.assert_eq(view.status, "found")
		t.assert_true(env.windows["rank_wars"].open)
		t.assert_eq(#env.sound_plays, 1)
		t.assert_eq(env.sound_plays[1].kind, "archive")
		t.assert_nil(env.toasts[#env.toasts].text:find("MILDAS", 1, true))
		t.assert_contains(env.toasts[#env.toasts].text, "first to 5")

		found(env, id)
		t.assert_eq(#env.sound_plays, 1)
	end)

	t.test("accept and decline go to the server and reveal the opponent once accepted", function()
		local socket, id = connect(env, app)
		found(env, id)

		app.matchmaking:accept()
		t.assert_eq(socket.sent[#socket.sent], '{"matchId":"M1","type":"accept"}')
		t.assert_eq(app.matchmaking:view().status, "accepting")
		t.assert_eq(app.matchmaking:view().opponent, "")

		env:ws_message(id, "ACCEPTED", { type = "accept.result", matchId = "M1", status = "waiting" })
		t.assert_eq(app.matchmaking:view().status, "accepted")
		t.assert_eq(app.matchmaking:view().opponent, "MILDAS")
		t.assert_eq(app.matchmaking:view().opponent_rank, "S")

		app.matchmaking:decline()
		t.assert_eq(socket.sent[#socket.sent], '{"matchId":"M1","type":"decline"}')
	end)

	t.test("a match accepted on Discord shows as accepted with the opponent", function()
		local _, id = connect(env, app)

		found(env, id, true)

		local view = app.matchmaking:view()
		t.assert_eq(view.status, "accepted")
		t.assert_eq(view.opponent, "MILDAS")
		t.assert_eq(view.opponent_rank, "S")
		t.assert_eq(#env.sound_plays, 0)
		t.assert_contains(env.toasts[#env.toasts].text, "MILDAS")
	end)

	t.test("a cancelled match leaves the window, says why, and restores queue state when requeued", function()
		local _, id = connect(env, app)
		found(env, id)

		env:ws_message(id, "CANCEL", { type = "match.cancelled", matchId = "M1", reason = "timeout", requeued = true })

		t.assert_nil(app.matchmaking:view())
		t.assert_not_nil(app.matchmaking:queue_view())
		t.assert_eq(app.matchmaking:queue_view().character, "wal")
		t.assert_contains(env.toasts[#env.toasts].text, "in time")
		t.assert_contains(env.toasts[#env.toasts].text, "back in the queue")
	end)

	t.test("welcome and state reflect searching and idle queue states", function()
		local socket, id = connect(env, app)
		t.assert_nil(app.matchmaking:queue_view())

		env:advance(5000)
		app.matchmaking:on_window_draw()
		t.assert_eq(socket.sent[#socket.sent], '{"type":"state"}')

		env:ws_message(id, "STATE_SEARCH", {
			type = "state",
			state = "searching",
			message = { type = "queue.searching", since = "2026-11-28T20:14:03.000Z", character = "hyde" },
		})

		local q = app.matchmaking:queue_view()
		t.assert_not_nil(q)
		t.assert_eq(q.character, "hyde")

		env:ws_message(id, "QUEUE_EXPIRED", { type = "queue.expired", minutes = 14 })
		t.assert_nil(app.matchmaking:queue_view())
		t.assert_contains(env.toasts[#env.toasts].text, "14")

		env:ws_message(id, "QUEUE_AGAIN", { type = "queue.searching", character = "linne" })
		t.assert_eq(app.matchmaking:queue_view().character, "linne")

		env:ws_message(id, "STATE_IDLE", { type = "state", state = "idle", message = nil })
		t.assert_nil(app.matchmaking:queue_view())
	end)

	t.test("the guest waits for the host and joins only after clicking", function()
		local _, id = connect(env, app)
		found(env, id, true)

		env:ws_message(id, "READY", { type = "match.ready", matchId = "M1", role = "guest", action = "wait" })
		t.assert_eq(app.matchmaking:view().status, "waiting_host")

		env:ws_message(id, "ROOM", { type = "room.ready", matchId = "M1", role = "guest", action = "join", room = guest_room() })

		t.assert_eq(app.matchmaking:view().status, "ready_join")
		t.assert_eq(app.session:view().match, "")

		t.assert_true(app.matchmaking:confirm_room())
		t.assert_nil(app.matchmaking:view())
		local view = app.session:view()
		t.assert_eq(view.match, "M1")
		t.assert_eq(view.role, "guest")
		t.assert_eq(app.session.link.lobby, "109775241608649331")
	end)

	t.test("the host waits for player confirmation before creating the lobby on match.ready", function()
		local _, id = connect(env, app)

		env:ws_message(id, "HOST_READY", {
			type = "match.ready",
			matchId = "M2",
			role = "host",
			action = "create",
			firstTo = 5,
			opponent = { displayName = "KozuP", rank = "A" },
			room = { api = "https://rw.gg", matchId = "M2", token = "rwh_2" },
		})

		t.assert_eq(app.session:view().match, "")
		t.assert_eq(app.matchmaking:view().status, "ready_create")
		t.assert_eq(app.matchmaking:view().opponent, "KozuP")

		t.assert_true(app.matchmaking:confirm_room())
		t.assert_nil(app.matchmaking:view())
		t.assert_eq(app.session:view().match, "M2")
		t.assert_true(app.session:view().is_host)
	end)

	t.test("a reconnect in the middle of the match offers the room button instead of auto-joining", function()
		app.session:initialize()
		app.live_link:on_frame()
		local _, id = env:last_socket()
		env:ws_emit(id, { type = "open" })

		env:ws_message(id, "WELCOME_ROOM", {
			type = "welcome",
			player = { displayName = "Zanaylo", rank = "B" },
			state = "in_room",
			message = { type = "room.ready", matchId = "M1", role = "guest", action = "join", room = guest_room() },
		})

		t.assert_eq(app.session:view().match, "")
		t.assert_eq(app.matchmaking:view().status, "ready_join")

		t.assert_true(app.matchmaking:confirm_room())
		t.assert_eq(app.session:view().match, "M1")
	end)
end)
