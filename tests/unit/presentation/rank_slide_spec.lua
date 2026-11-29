local t = require("tests.support.runner")
local FakeEnv = require("tests.support.fake_env")
local RankCatalog = require("src.infra.rank_catalog")
local RankSlide = require("src.presentation.rank_slide")

local function step_for(env, slide, total_seconds, step_ms)
	local steps = math.floor((total_seconds * 1000) / step_ms + 0.5)
	for _ = 1, steps do
		env:advance(step_ms)
		slide:on_frame()
	end
end

t.suite("presentation/rank_slide", function()
	t.test("runs the full promotion and demotion timeline and hides when done", function()
		local env = FakeEnv.new({ language = "pt" })
		env.fs_store[".\\ui\\img\\rank-bp.png"] = "\137PNG\r\n\26\n"
		env.fs_store[".\\ui\\img\\rank-a.png"] = "\137PNG\r\n\26\n"
		env.fs_store[".\\ui\\img\\rank-cp.png"] = "\137PNG\r\n\26\n"
		env.fs_store[".\\ui\\img\\rank-c.png"] = "\137PNG\r\n\26\n"
		local catalog = RankCatalog.new({ http = env.api.http, fs = env.api.fs })
		local slide = RankSlide.new({
			rml = env.api.rml,
			clock = env.api.clock,
			language = env.api.language,
			catalog = catalog,
			warn = env.api.warn,
		})

		t.assert_true(slide:show_preview())
		local doc = env.rml_docs[1]
		t.assert_true(doc.visible)
		t.assert_false(doc.interactive)
		t.assert_eq(doc.texts["#rw-left .rw-name"], "MILDAS")
		t.assert_eq(doc.texts["#rw-left .rw-old"], "1491")
		t.assert_eq(doc.texts["#rw-left .rw-delta"], "+15")
		t.assert_eq(doc.texts["#rw-left .rw-tag"], "PROMOVIDO - A")
		t.assert_eq(doc.texts["#rw-right .rw-delta"], "-11")
		t.assert_eq(doc.texts["#rw-right .rw-tag"], "REBAIXADO - C")
		t.assert_eq(doc.attrs["#rw-left .rw-old-rank"].src, "img/rank-bp.png")
		t.assert_eq(doc.attrs["#rw-left .rw-new-rank"].src, "img/rank-a.png")
		t.assert_true(doc.classes["#rw-left"]["rw-show"])
		t.assert_true(doc.classes["#rw-left"]["rw-up"])
		t.assert_true(doc.classes["#rw-left"]["rw-promote"])
		t.assert_true(doc.classes["#rw-right"]["rw-down"])
		t.assert_true(doc.classes["#rw-right"]["rw-demote"])

		slide:on_frame()
		t.assert_true(doc.classes["#rw-left"]["rw-in"])

		step_for(env, slide, 1.40, 50)
		t.assert_eq(doc.texts["#rw-left .rw-now"], "1506")
		t.assert_eq(doc.texts["#rw-right .rw-now"], "1191")
		t.assert_true(doc.classes["#rw-left"]["rw-done"])
		t.assert_true(doc.classes["#rw-left"]["rw-change"])
		t.assert_false(doc.classes["#rw-left"]["rw-reveal"] == true)

		step_for(env, slide, 0.50, 50)
		t.assert_true(doc.classes["#rw-left"]["rw-reveal"])
		t.assert_true(doc.classes["#rw-right"]["rw-reveal"])

		step_for(env, slide, 3.70, 50)
		t.assert_true(doc.classes["#rw-left"]["rw-out"])
		t.assert_false(doc.classes["#rw-left"]["rw-in"])

		step_for(env, slide, 0.45, 50)
		t.assert_false(slide:is_playing())
		t.assert_false(doc.visible)
	end)

	t.test("localizes promotion and demotion tags for English and Spanish", function()
		local env = FakeEnv.new({ language = "en" })
		local catalog = RankCatalog.new({ http = env.api.http, fs = env.api.fs })
		local slide = RankSlide.new({
			rml = env.api.rml,
			clock = env.api.clock,
			language = env.api.language,
			catalog = catalog,
		})

		slide:show_preview()
		t.assert_eq(env.rml_docs[1].texts["#rw-left .rw-tag"], "PROMOTED - A")
		t.assert_eq(env.rml_docs[1].texts["#rw-right .rw-tag"], "DEMOTED - C")

		env.language_code = "es"
		slide:show_preview()
		t.assert_eq(env.rml_docs[1].texts["#rw-left .rw-tag"], "ASCENDIDO - A")
		t.assert_eq(env.rml_docs[1].texts["#rw-right .rw-tag"], "DESCENDIDO - C")
	end)

	t.test("stays inert when the IM core has no uni2.rml", function()
		local env = FakeEnv.new()
		local slide = RankSlide.new({
			rml = nil,
			clock = env.api.clock,
			language = env.api.language,
		})

		t.assert_false(slide:is_supported())
		t.assert_false(slide:show_preview())
		slide:on_frame()
		slide:shutdown()
	end)
end)
