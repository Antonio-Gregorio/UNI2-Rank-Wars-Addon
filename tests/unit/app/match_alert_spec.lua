local t = require("tests.support.runner")
local FakeEnv = require("tests.support.fake_env")
local MatchAlert = require("src.app.match_alert")
local MatchSound = require("src.infra.match_sound")
local MatchSoundSettings = require("src.infra.match_sound_settings")

local function new_alert(env, sound)
	return MatchAlert.new({
		settings = MatchSoundSettings.new(env.api.config),
		player = MatchSound.new({ fs = env.api.fs, sound = sound or env.api.sound }),
		warn = env.api.warn,
	})
end

t.suite("app/match_alert", function()
	t.test("plays the default sound at the saved volume", function()
		-- Arrange
		local env = FakeEnv.new()
		env.config_store["RankWars.MatchSoundVolume"] = 55
		local alert = new_alert(env)

		-- Act
		local ok = alert:play()

		-- Assert
		t.assert_true(ok)
		t.assert_eq(env.sound_plays[1].kind, "archive")
		t.assert_eq(env.sound_plays[1].volume, 0.55)
	end)

	t.test("plays the chosen file", function()
		-- Arrange
		local env = FakeEnv.new()
		env.fs_store["C:\\Sounds\\alert.mp3"] = "ID3"
		local alert = new_alert(env)
		alert:choose("C:\\Sounds\\alert.mp3")

		-- Act
		local ok = alert:play()

		-- Assert
		t.assert_true(ok)
		t.assert_eq(env.sound_plays[1].kind, "file")
		t.assert_eq(env.sound_plays[1].path, "C:\\Sounds\\alert.mp3")
	end)

	t.test("stays quiet while switched off", function()
		-- Arrange
		local env = FakeEnv.new()
		env.config_store["RankWars.MatchSoundEnabled"] = 0
		local alert = new_alert(env)

		-- Act
		local ok = alert:play()

		-- Assert
		t.assert_false(ok)
		t.assert_eq(#env.sound_plays, 0)
	end)

	t.test("falls back to the default when the chosen file is gone, and says why", function()
		-- Arrange
		local env = FakeEnv.new()
		env.config_store["RankWars.MatchSoundPath"] = "C:\\Missing\\deleted.ogg"
		local alert = new_alert(env)

		-- Act
		local ok = alert:play()

		-- Assert
		t.assert_true(ok)
		t.assert_eq(env.sound_plays[1].kind, "archive")
		t.assert_true(alert:is_custom_missing())
		t.assert_eq(alert:last_error(), "file not found")
		t.assert_contains(env.warnings[#env.warnings], "deleted.ogg")
	end)

	t.test("falls back to the default when the core cannot read the file", function()
		-- Arrange
		local env = FakeEnv.new()
		env.fs_store["C:\\Sounds\\bad.flac"] = "fLaC"
		env.sound_file_error = "not audio the mod can read"
		local alert = new_alert(env)
		alert:choose("C:\\Sounds\\bad.flac")

		-- Act
		local ok = alert:play()

		-- Assert
		t.assert_true(ok)
		t.assert_eq(env.sound_plays[1].kind, "archive")
		t.assert_eq(alert:last_error(), "not audio the mod can read")
	end)

	t.test("previews the chosen file without falling back", function()
		-- Arrange
		local env = FakeEnv.new()
		env.config_store["RankWars.MatchSoundPath"] = "C:\\Missing\\deleted.ogg"
		local alert = new_alert(env)

		-- Act
		local ok = alert:preview()

		-- Assert
		t.assert_false(ok)
		t.assert_eq(#env.sound_plays, 0)
		t.assert_eq(alert:last_error(), "file not found")
	end)

	t.test("checks the disk once per path, not on every question", function()
		-- Arrange
		local env = FakeEnv.new()
		env.config_store["RankWars.MatchSoundPath"] = "C:\\Missing\\deleted.ogg"
		local alert = new_alert(env)

		-- Act
		for _ = 1, 10 do
			alert:is_custom_missing()
		end

		-- Assert
		t.assert_eq(env.fs_exists_calls, 1)
	end)

	t.test("choosing again clears the old error and rechecks the file", function()
		-- Arrange
		local env = FakeEnv.new()
		env.config_store["RankWars.MatchSoundPath"] = "C:\\Missing\\deleted.ogg"
		env.fs_store["C:\\Sounds\\alert.mp3"] = "ID3"
		local alert = new_alert(env)
		alert:preview()

		-- Act
		alert:choose("C:\\Sounds\\alert.mp3")

		-- Assert
		t.assert_eq(alert:last_error(), "")
		t.assert_false(alert:is_custom_missing())
	end)

	t.test("going back to the default forgets the file", function()
		-- Arrange
		local env = FakeEnv.new()
		env.fs_store["C:\\Sounds\\alert.mp3"] = "ID3"
		local alert = new_alert(env)
		alert:choose("C:\\Sounds\\alert.mp3")

		-- Act
		alert:use_default()

		-- Assert
		t.assert_false(alert:is_custom())
		t.assert_eq(env.config_store["RankWars.MatchSoundPath"], "")
	end)

	t.test("does nothing on an older core without uni2.sound", function()
		-- Arrange
		local env = FakeEnv.new()
		local alert = MatchAlert.new({
			settings = MatchSoundSettings.new(env.api.config),
			player = MatchSound.new({ fs = env.api.fs, sound = nil }),
			warn = env.api.warn,
		})

		-- Act
		local played = alert:play()
		local previewed = alert:preview()

		-- Assert
		t.assert_false(alert:is_supported())
		t.assert_false(played)
		t.assert_false(previewed)
	end)
end)
