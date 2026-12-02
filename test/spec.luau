--!nocheck
-- Pebble spec. Run from the repo root after `wally install`: `lune run test/spec` (optional
-- arg: id filter). There is no upstream suite. Every component and story is mounted on fake
-- instances that use Lune's Roblox reflection database, so a wrong class, property or enum
-- fails. Layout, text measuring and real input still need Studio. Results: test/tests.json.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local H = require("./harness")
local test, known, eq, deepEq, throws = H.test, H.known, H.eq, H.deepEq, H.throws

local roblox = H.reflect()
local Vector2, UDim2, Enum = roblox.Vector2, roblox.UDim2, roblox.Enum
H.env.server, H.env.client = false, true
H.service("UserInputService", { "InputBegan", "InputChanged", "InputEnded" }, {
	GetMouseLocation = function()
		return Vector2.new(100, 100)
	end,
	IsKeyDown = function()
		return false
	end,
}, { MouseIcon = "" })
H.service("GuiService", nil, {
	GetGuiInset = function()
		return Vector2.new(0, 36), Vector2.zero
	end,
}, { ReducedMotionEnabled = false })
H.service("CoreGui")
H.service("TextService", nil, {
	GetTextBoundsAsync = function()
		return Vector2.new(50, 14)
	end,
	GetTextSize = function(_, text, size)
		return Vector2.new(#text * size / 2, size)
	end,
})
local player = H.player("Me")
H.instance("PlayerGui", "PlayerGui", player)
H.services.Players.LocalPlayer = player
H.globals.os = table.clone(os)
H.globals.os.time = function()
	return math.floor(H.scheduler.now) -- draggable.story moves with the clock
end
for class, sizes in { GuiObject = true, LayerCollector = true } do
	H.classes[class] = H.classes[class] or { super = roblox.getReflectionDatabase():GetClass(class).Superclass, events = {}, props = {} }
	H.classes[class].props.AbsoluteSize = Vector2.new(400, 300)
	H.classes[class].props.AbsolutePosition = Vector2.new(10, 10)
end
H.classes.ScrollingFrame = { super = "GuiObject", events = {}, props = { AbsoluteWindowSize = Vector2.new(400, 300), AbsoluteCanvasSize = Vector2.new(400, 900) } }
H.classes.TextLabel = { super = "GuiLabel", events = {}, props = { TextBounds = Vector2.new(50, 14) } }
H.classes.TextBox.props.TextBounds = Vector2.new(50, 14)
for _, class in { "UIListLayout", "UIGridLayout" } do
	H.classes[class] = { super = "UIGridStyleLayout", events = {}, props = { AbsoluteContentSize = Vector2.new(200, 200) } }
end

H.globals.Path2DControlPoint = {
	new = function(position, left, right)
		return H.setType({ Position = position, LeftTangent = left, RightTangent = right }, "Path2DControlPoint")
	end,
}
function H.methods:SetControlPoints(points)
	H.data[self].points = points
end

local packages = H.tree("Packages", "Packages", H.services.ReplicatedStorage)
local source = H.tree("src", "pebble", packages)
local vide = H.require(packages.vide)
local pebble = H.require(source)

vide.step(0) -- disconnects Vide's own Heartbeat connection, the tests step it themselves

local function screen()
	return H.instance("ScreenGui", "Screen", H.services.CoreGui)
end
local function steps(n)
	for _ = 1, n or 5 do
		vide.step(1 / 60)
		H.step(1 / 60)
	end
end

-- Connections on services that outlive a component. They have to be gone after it is destroyed.
local function connections()
	local n = 0
	for _, name in { "UserInputService", "RunService", "GuiService" } do
		for _, event in H.data[H.services[name]].events do
			n += #event.list
		end
	end
	return n
end

for _, story in source.stories:GetChildren() do
	test(`story/{story.Name}`, function()
		local value = H.require(story)
		local target, before = screen(), connections()
		local mount = if type(value) == "function" then value else value.story
		local destroy = mount(target, {})
		steps()
		eq(#target:GetDescendants() > 0, true, "instances")
		destroy()
		steps()
		target:Destroy()
		eq(connections(), before, "connections left on services")
	end)
end

-- Snapshots ---------------------------------------------------------------------------

-- The full instance tree of every story, recorded from upstream 0.2.0 with upstream Vide.
-- SNAPSHOT=1 rewrites the file; do that only for a change that is meant to be visible.
-- Siblings are sorted, because values() orders them by table address.
local function dump(instance, depth)
	local d = H.data[instance]
	local keys = {}
	for key in d.props do
		if key ~= "ClassName" then
			table.insert(keys, key)
		end
	end
	table.sort(keys)
	local parts = {}
	for _, key in keys do
		local value = d.props[key]
		local text = if type(value) == "userdata" and H.typeof(value) == "Instance" then value.Name else tostring(value)
		text = string.gsub(text, "%-?%d+%.%d+", function(number) -- springs settle within a tolerance
			return (string.gsub(string.format("%.2f", tonumber(number)), "^%-0%.00$", "0.00"))
		end)
		text = string.gsub(text, "%.00", "")
		table.insert(parts, `{key}={text}`)
	end
	local children = {}
	for _, child in d.children do
		table.insert(children, dump(child, depth + 1))
	end
	table.sort(children)
	table.insert(children, 1, `{string.rep(" ", depth)}{d.class} {table.concat(parts, "; ")}`)
	return table.concat(children, "\n")
end
local snapshots = if fs.isFile("test/snapshots.json") then serde.decode("json", fs.readFile("test/snapshots.json")) else {}
local recorded = {}

for _, story in source.stories:GetChildren() do
	test(`snapshot/{story.Name}`, function()
		H.scheduler.now = 0
		local value = H.require(story)
		local target = screen()
		local destroy = (if type(value) == "function" then value else value.story)(target, {})
		steps(40)
		-- `Portal:100003` counts up for the whole run
		local text = string.gsub(dump(target, 0), "Portal(%a*):%d+", "Portal%1")
		text = string.gsub(text, "ZIndex=1%d%d%d%d%d", "ZIndex=portal")
		destroy()
		target:Destroy()
		recorded[story.Name] = text
		if not process.env.SNAPSHOT then
			local want = string.split(snapshots[story.Name] or "missing", "\n")
			for i, line in string.split(text, "\n") do
				eq(line, want[i], `line {i}`)
			end
			eq(#string.split(text, "\n"), #want)
		end
	end)
end
if process.env.SNAPSHOT and not H.filtered then
	fs.writeFile("test/snapshots.json", serde.encode("json", recorded, true))
end

-- Libraries -----------------------------------------------------------------------------

local function scoped(fn)
	return function()
		local destroy = vide.root(fn)
		destroy()
	end
end

test("oklch/reference-colours", function()
	local oklch = pebble.oklch
	local function near(color, r, g, b)
		local ok = math.abs(color.R * 255 - r) < 1.5 and math.abs(color.G * 255 - g) < 1.5 and math.abs(color.B * 255 - b) < 1.5
		eq(ok, true, `{color.R * 255}, {color.G * 255}, {color.B * 255}`)
	end
	near(oklch(0, 0, 0), 0, 0, 0)
	near(oklch(1, 0, 0), 255, 255, 255)
	near(oklch(5, 0, 0), 255, 255, 255)
	near(oklch(-5, 0, 0), 0, 0, 0)
end)

test("theme/palette-follows-the-settings", scoped(function()
	local theme = pebble.theme
	for _, name in { "bg", "acc", "fg_on_bg_high", "fg_on_bg_low", "fg_on_acc_high", "fg_on_acc_low" } do
		for depth = -20, 20 do
			eq(typeof(theme[name][depth]()), "Color3", name)
		end
	end
	local before, runs = theme.bg[0](), 0
	vide.effect(function()
		theme.bg[0]()
		runs += 1
	end)
	local old = theme.settings.background()
	theme.settings.background({ l = 0.9, c = 0.01, h = 0.6, color = before })
	eq(theme.bg[0]() ~= before, true)
	eq(runs >= 2, true)
	local light = theme.fg_on_bg_high[0]()
	theme.settings.background(old)
	eq(theme.bg[0](), before)
	eq(theme.fg_on_bg_high[0]() ~= light, true)
	local full = theme.bg[3](true)
	eq(full.color, theme.bg[3]())
end))

test("context/provide-and-consume", function()
	local context = H.require(source.libraries.context)
	local value = context(1)
	eq(value:consume(), 1)
	eq(
		value:provide(function()
			eq(value:consume(), 2)
			value:provide(function()
				eq(value:consume(), 3)
			end)(3)
			return value:consume()
		end)(2),
		2
	)
	eq(value:consume(), 1)
	throws(function()
		value:provide(function()
			error("boom")
		end)(2)
	end, "boom")
	eq(value:consume(), 1)
end)

known("bug/context-can-provide-false", "upstream bug: false falls back to the default", function()
	local value = H.require(source.libraries.context)(true)
	value:provide(function()
		eq(value:consume(), false)
	end)(false)
end)

test("store/reads-and-mutations", scoped(function()
	local Store = H.require(source.libraries.store)
	local store = Store.new({ count = 1, missing = Store.null }, function(state)
		return {
			add = function(n)
				state.count += n
			end,
		}
	end)
	local seen
	vide.effect(function()
		seen = store.count
	end)
	store.add(4)
	eq(seen, 5)
	eq(store.missing, nil)
	throws(function()
		return store.nope
	end, "invalid index nope")
end))

known("bug/store-keeps-false", "upstream bug: an initial false becomes nil", scoped(function()
	local store = H.require(source.libraries.store).new({ open = false }, function()
		return {}
	end)
	eq(store.open, false)
end))

test("cascade/nearest-sender-wins", scoped(function()
	local cascade = H.require(source.libraries.cascade)("default")
	local got = {}
	local receiver = vide.create("Frame")({ cascade.receive(function(value)
		table.insert(got, value)
	end) })
	local outer = vide.create("Frame")({ cascade.send("outer") })
	local inner = vide.create("Frame")({ cascade.send("inner"), Parent = outer })
	receiver.Parent = outer
	receiver.Parent = inner
	receiver.Parent = nil
	deepEq(got, { "default", "outer", "inner", "default" })
end))

-- Virtual scroller ------------------------------------------------------------------------

-- Scrolls around at random. Every visible row must be rendered once, with the right position.
for seed = 1, 5 do
	test(`virtualscroller/window-{seed}`, function()
		local x = seed * 7919
		local function rand(n)
			x = (x * 1103515245 + 12345) % 2147483648
			return (x // 65536) % n + 1
		end
		local max_items = vide.source(300)
		local frame
		local destroy = vide.root(function()
			frame = pebble.virtualscroller({
				item = function(index)
					return vide.create("TextLabel")({
						Text = function()
							return tostring(index())
						end,
					})
				end,
				item_size = 20,
				separator_size = 5,
				max_items = max_items,
			})
			frame.Parent = screen()
		end)
		for _ = 1, 60 do
			if rand(8) == 1 then
				max_items(rand(300))
			end
			local total = max_items()
			frame.CanvasPosition = Vector2.new(0, rand(math.max(total * 25 - 300, 1)) - 1)
			if rand(8) == 1 then
				frame.AbsoluteSize = Vector2.new(400, rand(600))
			end
			local rendered = {}
			for _, row in frame:GetChildren() do
				local container = row:IsA("Frame") and row:FindFirstChild("Item")
				if container then
					local label = container:FindFirstChildOfClass("TextLabel")
					local index = tonumber(label.Text)
					if index ~= -1 then
						eq(rendered[index], nil, `row {index} twice`)
						rendered[index] = true
						eq(row.Position.Y.Offset, 25 * (index - 1))
						eq(index <= total, true)
					end
				end
			end
			local top, bottom = frame.CanvasPosition.Y, frame.CanvasPosition.Y + frame.AbsoluteSize.Y
			for index = 1, total do
				if 25 * index > top and 25 * (index - 1) < bottom then
					eq(rendered[index], true, `row {index} of {total} at {top}`)
				end
			end
		end
		destroy()
	end)
end

H.finish("test/tests.json")
