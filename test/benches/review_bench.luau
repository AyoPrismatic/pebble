--!strict
--!optimize 2

-- A/B bench, medians: BASE=<directory with another copy of src> vs src. From the repo root
-- after `wally install`: `BASE=<dir> lune run test/benches/review_bench [case filter]`.
-- Both copies use the same installed Vide. Instances are fakes, much cheaper than the engine's,
-- so the shares are those of the Luau side.

local process = require("@lune/process")
local H = require("../harness")
local roblox = H.reflect()
local Vector2, UDim = roblox.Vector2, roblox.UDim
H.env.server, H.env.client = false, true
H.service("UserInputService", { "InputBegan", "InputChanged", "InputEnded" }, {
	GetMouseLocation = function()
		return Vector2.new(100, 100)
	end,
})
H.service("GuiService", nil, {
	GetGuiInset = function()
		return Vector2.zero, Vector2.zero
	end,
})
H.service("CoreGui")
H.instance("PlayerGui", "PlayerGui", H.player("Me"))
H.services.Players.LocalPlayer = H.services.Players.Me
H.classes.GuiObject.props.AbsoluteSize = Vector2.new(400, 300)
H.classes.GuiObject.props.AbsolutePosition = Vector2.new(0, 0)

local packages = H.load("Packages")
local function load(dir)
	local folder = H.build(packages, "Packages")
	local node = H.tree(dir, "pebble", folder)
	return { pebble = H.require(node), vide = H.require(folder.vide) }
end
local base, now = load(process.env.BASE or "src"), load("src")
base.vide.strict, now.vide.strict = false, false
base.vide.step(0)
now.vide.step(0)

type Implementation = typeof(base)
local function mounted(count: number, component: (Implementation, number) -> ...unknown)
	return function(impl: Implementation)
		local destroy = impl.vide.root(function()
			for i = 1, count do
				component(impl, i)
			end
		end)
		destroy()
	end
end
local function none() end
local function tablesheet(impl: Implementation): H.Proxy
	local columns = {}
	for column = 1, 5 do
		columns[column] = {}
		for row = 1, 50 do
			columns[column][row] = `{column}:{row}`
		end
	end
	local sheet = impl.pebble.tablesheet({
		columns = impl.vide.source(columns),
		read_value = function(column, row)
			return columns[column][row]
		end,
	})
	sheet:FindFirstChildWhichIsA("ScrollingFrame").AbsoluteSize = Vector2.new(400, 320)
	return sheet
end

H.bench(base, now, {
	{
		"tablesheet: drag first split, 200 frames",
		function(impl: Implementation)
			return impl.vide.root(function()
				local sheet = tablesheet(impl)
				for _, child in sheet:GetDescendants() do
					if child:IsA("TextButton") and #child.MouseButton1Down.list > 0 then
						H.fire(child.MouseButton1Down, 80)
						return
					end
				end
				error("missing column resize bar")
			end)
		end,
		function(_, destroy)
			local methods = H.data[H.services.UserInputService].methods
			local oldMouse, oldPressed = methods.GetMouseLocation, methods.IsMouseButtonPressed
			local x = 80
			methods.GetMouseLocation = function() return Vector2.new(x, 0) end
			methods.IsMouseButtonPressed = function() return true end
			for i = 1, 200 do
				x = if i % 2 == 0 then 80 else 100
				H.fire(H.services.RunService.Heartbeat, 1 / 60)
			end
			methods.GetMouseLocation, methods.IsMouseButtonPressed = oldMouse, oldPressed
			destroy()
		end,
	},
	{
		"read 41 theme colours x50",
		none,
		function(impl: Implementation)
			for _ = 1, 50 do
				for depth = -20, 20 do
					impl.pebble.theme.fg_on_bg_high[depth]()
				end
			end
		end,
	},
	{ "create 3000 animated colours", none, mounted(3000, function(impl: Implementation)
		impl.pebble.anim(impl.pebble.theme.bg[0])
	end) },
	{ "mount 300 typography", none, mounted(300, function(impl, i)
		impl.pebble.typography({ text = `label {i}` })
	end) },
	{ "mount 200 buttons", none, mounted(200, function(impl, i)
		impl.pebble.button({ text = `button {i}` })
	end) },
	{ "mount 200 panes", none, mounted(200, function(impl, i)
		impl.pebble.pane({ name = `pane {i}` })
	end) },
	{ "mount 100 rounded frames", none, mounted(100, function(impl: Implementation)
		impl.pebble.rounded_frame({ color = impl.pebble.theme.bg[3], topleft = UDim.new(0, 4) })
	end) },
	{ "mount 20 selects", none, mounted(20, function(impl: Implementation)
		impl.pebble.select({ selected = impl.vide.source(1), options = { "a", "b", "c" } })
	end) },
	{ "mount 20 widgets", none, mounted(20, function(impl: Implementation)
		impl.pebble.widget({ title = "a", subtitle = "b", bind_to_close = none })
	end) },
	{ "mount 5 tablesheets", none, mounted(5, tablesheet) },
	{
		"5 idle widgets, 1000 frames",
		function(impl: Implementation)
			return impl.vide.root(function()
				for _ = 1, 5 do
					impl.pebble.widget({ title = "a" })
				end
			end)
		end,
		function(_, destroy)
			local events = H.data[H.services.RunService].events
			for _ = 1, 1000 do
				H.fire(events.RenderStepped, 1 / 60)
				H.fire(events.Heartbeat, 1 / 60)
			end
			destroy()
		end,
	},
	{
		"hover 100 buttons, 30 steps",
		function(impl: Implementation)
			local list = {}
			local destroy = impl.vide.root(function()
				for i = 1, 100 do
					list[i] = impl.pebble.button({ text = "a" })
				end
			end)
			return { list = list, destroy = destroy }
		end,
		function(impl, state)
			for _, button in state.list do
				button.GuiState = roblox.Enum.GuiState.Hover
			end
			for _ = 1, 30 do
				impl.vide.step(1 / 60)
			end
			state.destroy()
		end,
	},
	{
		"change the theme, 100 labels",
		function(impl: Implementation)
			return impl.vide.root(function()
				for i = 1, 100 do
					impl.pebble.typography({ text = `label {i}` })
				end
			end)
		end,
		function(impl, destroy)
			local settings = impl.pebble.theme.settings
			local old = settings.background()
			for i = 1, 5 do
				settings.background({ l = 0.2 + i / 100, c = 0.01, h = 0.6, color = old.color })
			end
			settings.background(old)
			destroy()
		end,
	},
	{
		"bargraph: 60 bars, 20 new value lists",
		function(impl: Implementation)
			local values = impl.vide.source({})
			local list = {}
			for i = 1, 60 do
				list[i] = i
			end
			values(list)
			local destroy = impl.vide.root(function()
				impl.pebble.bargraph({ values = values })
			end)
			return { values = values, list = list, destroy = destroy }
		end,
		function(_, state)
			for i = 1, 20 do
				state.list[i] = i + 100
				state.values(state.list)
			end
			state.destroy()
		end,
	},
	{
		"idle tablesheet, 5000 frames",
		function(impl: Implementation)
			return impl.vide.root(function()
				impl.pebble.tablesheet({
					columns = impl.vide.source({ { "a", "1" }, { "b", "2" } }),
					read_value = function()
						return "x"
					end,
				})
			end)
		end,
		function(_, destroy)
			local heartbeat = H.services.RunService.Heartbeat
			for _ = 1, 5000 do
				H.fire(heartbeat, 1 / 60)
			end
			destroy()
		end,
	},
	{
		"virtualscroller: 100 scroll steps",
		function(impl: Implementation)
			local frame
			local destroy = impl.vide.root(function()
				frame = impl.pebble.virtualscroller({
					item = function(index)
						return impl.vide.create("TextLabel")({
							Text = function()
								return tostring(index())
							end,
						})
					end,
					item_size = 20,
					max_items = impl.vide.source(10000),
				})
				frame.AbsoluteSize = Vector2.new(400, 600)
			end)
			return { frame = frame, destroy = destroy }
		end,
		function(_, state)
			for i = 1, 100 do
				state.frame.CanvasPosition = Vector2.new(0, i * 37)
			end
			state.destroy()
		end,
	},
	{
		"virtualscroller: smooth scrolling, 400 steps of 5 px",
		function(impl: Implementation)
			local frame
			local destroy = impl.vide.root(function()
				frame = impl.pebble.virtualscroller({
					item = function(index)
						return impl.vide.create("TextLabel")({
							Text = function()
								return tostring(index())
							end,
						})
					end,
					item_size = 20,
					max_items = impl.vide.source(10000),
				})
				frame.AbsoluteSize = Vector2.new(400, 600)
			end)
			return { frame = frame, destroy = destroy }
		end,
		function(_, state)
			for i = 1, 400 do
				state.frame.CanvasPosition = Vector2.new(0, i * 5)
			end
			state.destroy()
		end,
	},
}, 11)
