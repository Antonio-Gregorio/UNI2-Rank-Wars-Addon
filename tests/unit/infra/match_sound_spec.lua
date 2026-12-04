local t = require("tests.support.runner")
local FakeEnv = require("tests.support.fake_env")
local MatchSound = require("src.infra.match_sound")

local function new_player(env, sound)
	return MatchSound.new({ fs = env.api.fs, sound = sound })
end

t.suite("infra/match_sound", function()
	t.test("plays UNI2 Encounter from the game archive at the given volume", function()
		-- Arrange
		local env = FakeEnv.new()
		local player = new_player(env, env.api.sound)

		-- Act
		local ok = player:play_default(0.5)

		-- Assert
		t.assert_true(ok)
		t.assert_eq(#env.sound_plays, 1)
		t.assert_eq(env.sound_plays[1].kind, "archive")
		t.assert_eq(env.sound_plays[1].folder, "se\\normal_se")
		t.assert_eq(env.sound_plays[1].file, "SE153_System_Encounter.wav")
		t.assert_eq(env.sound_plays[1].volume, 0.5)
	end)

	t.test("plays a file that exists", function()
		-- Arrange
		local env = FakeEnv.new()
		env.fs_store["C:\\Sounds\\alert.mp3"] = "ID3"
		local player = new_player(env, env.api.sound)

		-- Act
		local ok = player:play_file("C:\\Sounds\\alert.mp3", 1.0)

		-- Assert
		t.assert_true(ok)
		t.assert_eq(env.sound_plays[1].kind, "file")
		t.assert_eq(env.sound_plays[1].path, "C:\\Sounds\\alert.mp3")
	end)

	t.test("refuses a file that is gone without asking the core", function()
		-- Arrange
		local env = FakeEnv.new()
		local player = new_player(env, env.api.sound)

		-- Act
		local ok, err = player:play_file("C:\\Missing\\gone.ogg", 1.0)

		-- Assert
		t.assert_false(ok)
		t.assert_eq(err, "file not found")
		t.assert_eq(#env.sound_plays, 0)
	end)

	t.test("passes on the core's reason for a file it cannot read", function()
		-- Arrange
		local env = FakeEnv.new()
		env.fs_store["C:\\Sounds\\bad.flac"] = "fLaC"
		env.sound_file_error = "not audio the mod can read"
		local player = new_player(env, env.api.sound)

		-- Act
		local ok, err = player:play_file("C:\\Sounds\\bad.flac", 1.0)

		-- Assert
		t.assert_false(ok)
		t.assert_eq(err, "not audio the mod can read")
	end)

	t.test("offers the core's formats to the file picker", function()
		-- Arrange
		local env = FakeEnv.new()
		local player = new_player(env, env.api.sound)

		-- Act
		local extensions = player:supported_extensions()

		-- Assert
		t.assert_eq(#extensions, 3)
		t.assert_eq(extensions[1], "wav")
		t.assert_eq(extensions[3], "mp3")
	end)

	t.test("is unsupported on an older core without uni2.sound", function()
		-- Arrange
		local env = FakeEnv.new()

		-- Act
		local player = new_player(env, nil)

		-- Assert
		t.assert_false(player:is_supported())
	end)
end)
