local t = require("tests.support.runner")
local FakeEnv = require("tests.support.fake_env")
local MatchSound = require("src.infra.match_sound")

t.suite("infra/match_sound", function()
	t.test("plays UNI2 Encounter from the game archive by default and persists settings", function()
		local env = FakeEnv.new()
		local sound = MatchSound.new({
			fs = env.api.fs,
			config = env.api.config,
			sound = env.api.sound,
			warn = env.api.warn,
		})

		t.assert_true(sound:is_supported())
		t.assert_true(sound:is_enabled())
		t.assert_false(sound:is_custom())
		t.assert_eq(sound:display_name(), "Default (UNI2 Encounter)")
		t.assert_eq(sound:volume_percent(), 100)
		t.assert_true(sound:play())
		t.assert_eq(#env.sound_plays, 1)
		t.assert_eq(env.sound_plays[1].kind, "archive")
		t.assert_eq(env.sound_plays[1].folder, "se\\normal_se")
		t.assert_eq(env.sound_plays[1].file, "SE153_System_Encounter.wav")
		t.assert_eq(env.sound_plays[1].volume, 1.0)

		sound:set_volume_percent(55)
		t.assert_eq(env.config_store["RankWars.MatchSoundVolume"], 55)
		t.assert_true(sound:play())
		t.assert_eq(env.sound_plays[2].volume, 0.55)

		sound:set_enabled(false)
		t.assert_eq(env.config_store["RankWars.MatchSoundEnabled"], 0)
		t.assert_false(sound:play())
		t.assert_eq(#env.sound_plays, 2)

		sound:set_enabled(true)
		env.fs_store["C:\\Sounds\\my_alert.mp3"] = "ID3"
		sound:set_custom_path("  C:\\Sounds\\my_alert.mp3  ")
		t.assert_true(sound:is_custom())
		t.assert_eq(env.config_store["RankWars.MatchSoundPath"], "C:\\Sounds\\my_alert.mp3")
		t.assert_eq(sound:display_name(), "my_alert.mp3")
		t.assert_true(sound:play())
		t.assert_eq(#env.sound_plays, 3)
		t.assert_eq(env.sound_plays[3].kind, "file")
		t.assert_eq(env.sound_plays[3].path, "C:\\Sounds\\my_alert.mp3")

		sound:reset_path()
		t.assert_false(sound:is_custom())
		t.assert_eq(env.config_store["RankWars.MatchSoundPath"], "")
		t.assert_eq(sound:display_name(), "Default (UNI2 Encounter)")
	end)

	t.test("falls back to the game archive sound on play when a custom file is missing or unsupported", function()
		local env = FakeEnv.new()
		env.config_store["RankWars.MatchSoundPath"] = "C:\\Missing\\deleted.ogg"
		local sound = MatchSound.new({
			fs = env.api.fs,
			config = env.api.config,
			sound = env.api.sound,
			warn = env.api.warn,
		})

		t.assert_true(sound:is_custom_missing())
		t.assert_false(sound:preview())
		t.assert_eq(#env.sound_plays, 0)
		t.assert_eq(sound:last_error(), "file not found")

		t.assert_true(sound:play())
		t.assert_eq(#env.sound_plays, 1)
		t.assert_eq(env.sound_plays[1].kind, "archive")

		env.fs_store["C:\\Sounds\\bad.flac"] = "fLaC"
		env.sound_file_error = "not audio the mod can read. Use MP3, OGG Vorbis or WAV"
		sound:set_custom_path("C:\\Sounds\\bad.flac")
		t.assert_false(sound:preview())
		t.assert_contains(sound:last_error(), "MP3")
		t.assert_true(sound:play())
		t.assert_eq(#env.sound_plays, 2)
		t.assert_eq(env.sound_plays[2].kind, "archive")
	end)

	t.test("opens the file picker for wav, ogg, and mp3 and applies the chosen file on frame", function()
		local env = FakeEnv.new()
		env.fs_store["D:\\SFX\\challenger.ogg"] = "OggS"
		local sound = MatchSound.new({
			fs = env.api.fs,
			config = env.api.config,
			sound = env.api.sound,
			warn = env.api.warn,
		})

		t.assert_true(sound:can_browse())
		t.assert_true(sound:browse())
		t.assert_eq(#env.file_dialogs, 1)
		t.assert_eq(#env.file_dialogs[1].exts, 3)
		t.assert_eq(env.file_dialogs[1].exts[1], "wav")
		t.assert_eq(env.file_dialogs[1].exts[2], "ogg")
		t.assert_eq(env.file_dialogs[1].exts[3], "mp3")

		env.picked_file = "D:\\SFX\\challenger.ogg"
		sound:on_frame()

		t.assert_eq(sound:custom_path(), "D:\\SFX\\challenger.ogg")
		t.assert_eq(sound:display_name(), "challenger.ogg")
	end)

	t.test("stays cleanly disabled when running on an older core without uni2.sound", function()
		local env = FakeEnv.new()
		local sound = MatchSound.new({
			fs = env.api.fs,
			config = env.api.config,
			sound = nil,
			warn = env.api.warn,
		})

		t.assert_false(sound:is_supported())
		t.assert_false(sound:play())
		t.assert_false(sound:preview())
	end)
end)
