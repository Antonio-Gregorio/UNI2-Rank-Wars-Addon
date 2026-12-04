local t = require("tests.support.runner")
local FakeEnv = require("tests.support.fake_env")
local SoundPicker = require("src.presentation.sound_picker")

local function new_picker(env, chosen)
	return SoundPicker.new({
		fs = env.api.fs,
		extensions = { "wav", "ogg", "mp3" },
		on_chosen = function(path)
			chosen[#chosen + 1] = path
		end,
	})
end

t.suite("presentation/sound_picker", function()
	t.test("opens the Windows picker for the given formats", function()
		-- Arrange
		local env = FakeEnv.new()
		local picker = new_picker(env, {})

		-- Act
		local opened = picker:browse()

		-- Assert
		t.assert_true(opened)
		t.assert_eq(#env.file_dialogs, 1)
		t.assert_eq(env.file_dialogs[1].exts[2], "ogg")
	end)

	t.test("hands over the chosen file once", function()
		-- Arrange
		local env = FakeEnv.new()
		local chosen = {}
		local picker = new_picker(env, chosen)
		picker:browse()
		env.picked_file = "D:\\SFX\\challenger.ogg"

		-- Act
		picker:on_frame()
		picker:on_frame()

		-- Assert
		t.assert_eq(#chosen, 1)
		t.assert_eq(chosen[1], "D:\\SFX\\challenger.ogg")
	end)

	t.test("keeps waiting while the picker is still open", function()
		-- Arrange
		local env = FakeEnv.new()
		local chosen = {}
		local picker = new_picker(env, chosen)
		picker:browse()

		-- Act
		picker:on_frame()

		-- Assert
		t.assert_eq(#chosen, 0)
		t.assert_true(picker:is_browsing())
	end)

	t.test("stops waiting when the player cancels", function()
		-- Arrange
		local env = FakeEnv.new()
		local chosen = {}
		local picker = new_picker(env, chosen)
		picker:browse()
		env.file_dialog_cancelled = true

		-- Act
		picker:on_frame()

		-- Assert
		t.assert_eq(#chosen, 0)
		t.assert_false(picker:is_browsing())
	end)

	t.test("asks the core nothing when no picker is open", function()
		-- Arrange
		local env = FakeEnv.new()
		local picker = new_picker(env, {})
		env.picked_file = "D:\\SFX\\someone_elses.ogg"

		-- Act
		picker:on_frame()

		-- Assert
		t.assert_eq(env.picked_file, "D:\\SFX\\someone_elses.ogg")
	end)

	t.test("does not open a second picker over its own", function()
		-- Arrange
		local env = FakeEnv.new()
		local picker = new_picker(env, {})
		picker:browse()

		-- Act
		local again = picker:browse()

		-- Assert
		t.assert_false(again)
		t.assert_eq(#env.file_dialogs, 1)
	end)
end)
