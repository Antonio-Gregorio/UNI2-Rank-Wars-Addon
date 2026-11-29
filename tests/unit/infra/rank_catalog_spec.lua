local t = require("tests.support.runner")
local FakeEnv = require("tests.support.fake_env")
local RankCatalog = require("src.infra.rank_catalog")

local kValidPng = "\137PNG\r\n\26\nDATA"

t.suite("infra/rank_catalog", function()
	t.test("uses fallback labels, order, bundled icons and unknown fallback before catalog arrives", function()
		local env = FakeEnv.new()
		env.fs_store[".\\ui\\img\\rank-cp.png"] = kValidPng
		local catalog = RankCatalog.new({ http = env.api.http, fs = env.api.fs })

		t.assert_eq(catalog:label("CP"), "C+")
		t.assert_eq(catalog:label("A"), "A")
		t.assert_eq(catalog:order("C"), 0)
		t.assert_eq(catalog:order("S"), 6)
		t.assert_eq(catalog:order("NEW"), -1)
		t.assert_eq(catalog:icon_src("CP"), "img/rank-cp.png")
		t.assert_eq(catalog:icon_src("NEW"), "img/rank-unknown.png")
	end)

	t.test("downloads valid PNG icons into cache and rejects non-PNG responses", function()
		local env = FakeEnv.new()
		env.fs_store[".\\ui\\img\\rank-a.png"] = kValidPng
		local catalog = RankCatalog.new({ http = env.api.http, fs = env.api.fs })

		catalog:set({
			version = "v1",
			ranks = {
				{ id = "A", label = "Rank A", order = 4, icon = "https://rw.gg/a.png", hash = "h1" },
				{ id = "X", label = "Master", order = 9, icon = "https://rw.gg/x.png", hash = "h2" },
			},
		})

		t.assert_eq(catalog:label("A"), "Rank A")
		t.assert_eq(catalog:order("X"), 9)
		t.assert_eq(catalog:icon_src("A"), "img/rank-a.png")
		t.assert_eq(catalog:icon_src("X"), "img/rank-unknown.png")
		t.assert_eq(#env.http_queue, 2)

		env:respond_next_http(200, kValidPng)
		env:respond_next_http(200, "<html>not a png</html>")

		t.assert_eq(catalog:icon_src("A"), "cache/ranks/a-h1.png")
		t.assert_eq(catalog:icon_src("X"), "img/rank-unknown.png")
		t.assert_eq(env.fs_store[".\\ui\\cache\\ranks\\a-h1.png"], kValidPng)
		t.assert_nil(env.fs_store[".\\ui\\cache\\ranks\\x-h2.png"])
	end)

	t.test("reuses already cached icons without re-downloading", function()
		local env = FakeEnv.new()
		env.fs_store[".\\ui\\cache\\ranks\\s-abc123.png"] = kValidPng
		local catalog = RankCatalog.new({ http = env.api.http, fs = env.api.fs })

		catalog:set({
			version = "v2",
			ranks = {
				{ id = "S", label = "S", order = 6, icon = "https://rw.gg/s.png", hash = "abc123" },
			},
		})

		t.assert_eq(#env.http_queue, 0)
		t.assert_eq(catalog:icon_src("S"), "cache/ranks/s-abc123.png")
	end)
end)
