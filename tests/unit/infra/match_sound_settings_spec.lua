local t = require("tests.support.runner")
local FakeEnv = require("tests.support.fake_env")
local MatchSoundSettings = require("src.infra.match_sound_settings")

t.suite("infra/match_sound_settings", function()
	t.test("starts on, with the default sound at full volume", function()
		-- Arrange
		local env = FakeEnv.new()

		-- Act
		local settings = MatchSoundSettings.new(env.api.config)

		-- Assert
		t.assert_true(settings:is_enabled())
		t.assert_eq(settings:path(), "")
		t.assert_eq(settings:volume_percent(), 100)
		t.assert_eq(settings:volume_scale(), 1.0)
	end)

	t.test("reads what the ini holds", function()
		-- Arrange
		local env = FakeEnv.new()
		env.config_store["RankWars.MatchSoundEnabled"] = 0
		env.config_store["RankWars.MatchSoundPath"] = "  C:\\Sounds\\alert.mp3  "
		env.config_store["RankWars.MatchSoundVolume"] = 250

		-- Act
		local settings = MatchSoundSettings.new(env.api.config)

		-- Assert
		t.assert_false(settings:is_enabled())
		t.assert_eq(settings:path(), "C:\\Sounds\\alert.mp3")
		t.assert_eq(settings:volume_percent(), 100)
	end)

	t.test("saves the switch and the trimmed path at once", function()
		-- Arrange
		local env = FakeEnv.new()
		local settings = MatchSoundSettings.new(env.api.config)

		-- Act
		settings:set_enabled(false)
		settings:set_path("  D:\\SFX\\challenger.ogg ")

		-- Assert
		t.assert_eq(env.config_store["RankWars.MatchSoundEnabled"], 0)
		t.assert_eq(env.config_store["RankWars.MatchSoundPath"], "D:\\SFX\\challenger.ogg")
		t.assert_eq(settings:path(), "D:\\SFX\\challenger.ogg")
	end)

	t.test("keeps volume changes in memory until they are committed", function()
		-- Arrange
		local env = FakeEnv.new()
		local settings = MatchSoundSettings.new(env.api.config)

		-- Act
		settings:set_volume_percent(40)
		settings:set_volume_percent(55)
		local before_commit = env.config_store["RankWars.MatchSoundVolume"]
		settings:commit_volume()

		-- Assert
		t.assert_nil(before_commit)
		t.assert_eq(settings:volume_percent(), 55)
		t.assert_eq(settings:volume_scale(), 0.55)
		t.assert_eq(env.config_store["RankWars.MatchSoundVolume"], 55)
	end)

	t.test("writes nothing on a commit with no change", function()
		-- Arrange
		local env = FakeEnv.new()
		local settings = MatchSoundSettings.new(env.api.config)

		-- Act
		settings:commit_volume()

		-- Assert
		t.assert_nil(env.config_store["RankWars.MatchSoundVolume"])
	end)

	t.test("clamps the volume to 0..100", function()
		-- Arrange
		local env = FakeEnv.new()
		local settings = MatchSoundSettings.new(env.api.config)

		-- Act
		settings:set_volume_percent(-20)
		local low = settings:volume_percent()
		settings:set_volume_percent(180)
		local high = settings:volume_percent()

		-- Assert
		t.assert_eq(low, 0)
		t.assert_eq(high, 100)
	end)
end)
