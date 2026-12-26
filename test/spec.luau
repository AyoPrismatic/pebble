--!strict
--!optimize 2

-- Pebble spec. Run from the repo root after `wally install`: `lune run test/spec` (optional
-- arg: id filter, CODEGEN=1 enables Lune codegen). Every component and story is mounted on fake
-- instances that use Lune's Roblox reflection database, so a wrong class, property or enum
-- fails. Layout, text measuring and real input still need Studio. Results: test/tests.json.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local H = require("./harness")
local test, eq, deepEq, throws = H.test, H.eq, H.deepEq, H.throws

local roblox = H.reflect()
local Vector2, UDim2, Enum = roblox.Vector2, roblox.UDim2, roblox.Enum
H.env.server, H.env.client = false, true
H.service("UserInputService", { "InputBegan", "InputChanged", "InputEnded" }, {
	GetMouseLocation = function()
		return Vector2.new(100, 100)
	end,
	IsMouseButtonPressed = function()
		return true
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
	GetTextSize = function(_, text: string, size: number)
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
for _, class in { "GuiObject", "LayerCollector" } do
	H.classes[class] = H.classes[class] or { super = assert(roblox.getReflectionDatabase():GetClass(class)).Superclass, events = {}, props = {} }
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
function H.methods:GetGuiObjectsAtPosition()
	return {}
end
function H.methods:SetControlPoints(points)
	H.data[self].points = points
end

local packages = H.tree("Packages", "Packages", H.services.ReplicatedStorage)
local source = H.tree("src", "pebble", packages)
local vide = H.require(packages.vide)
local pebble = H.require(source)

vide.step(0) -- disconnects Vide's own Heartbeat connection, the tests step it themselves
vide.strict = process.env.STRICT ~= nil -- STRICT=1 runs everything in Vide's strict mode

local function screen()
	return H.instance("ScreenGui", "Screen", H.services.CoreGui)
end
local function steps(n: number?)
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

type Story = (H.Proxy, H.Proxy) -> () -> ()
local function getStory(story: H.Proxy): Story
	local value = H.require(story)
	return (if type(value) == "function" then value else value.story) :: Story
end

for _, story in source.stories:GetChildren() do
	test(`story/{story.Name}`, function()
		local target, before = screen(), connections()
		local mount = getStory(story)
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
			return (string.gsub(string.format("%.2f", assert(tonumber(number))), "^%-0%.00$", "0.00"))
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
		local target = screen()
		local destroy = getStory(story)(target, {})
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

local function scoped(fn: () -> ())
	return function()
		local destroy = vide.root(fn)
		destroy()
	end
end

test("oklch/reference-colours", function()
	local oklch = pebble.oklch
	local function near(color: {R: number, G: number, B: number}, r: number, g: number, b: number)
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

test("theme/shared-shades-follow-accent", scoped(function()
	local theme = pebble.theme
	local original = theme.settings.accent()
	local shade = theme.acc[3]
	local low, high = theme.fg_on_acc_low[3], theme.fg_on_acc_high[3]
	local before = shade(true)
	eq(shade(false), before.color)
	eq(table.isfrozen(before), true)
	theme.settings.accent({ l = 0.8, c = 0.02, h = 0.3, color = before.color })
	local after = shade(true)
	eq(after.color, pebble.oklch(0.8 + 0.02 * 3, 0.02, 0.3))
	eq(low(), pebble.oklch(after.l - 0.4, after.c, after.h))
	eq(high(), pebble.oklch(after.l - 0.7, after.c, after.h))
	eq(shade(true), after)
	theme.settings.accent(original)
	eq(shade(), before.color)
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

test("bug/context-can-provide-false", function()
	local value = H.require(source.libraries.context)(true)
	value:provide(function()
		eq(value:consume(), false)
	end)(false)
end)

test("store/reads-and-mutations", scoped(function()
	local Store = H.require(source.libraries.store)
	local store = Store.new({ count = 1, missing = Store.null }, function(state: {count: number})
		return {
			add = function(n: number)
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

test("bug/store-keeps-false", scoped(function()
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
		local function rand(n: number)
			x = (x * 1103515245 + 12345) % 2147483648
			return (x // 65536) % n + 1
		end
		local max_items = vide.source(300)
		local frame: H.Proxy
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
					local index = assert(tonumber(label.Text))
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

-- Findings ------------------------------------------------------------------------------

local function rows(frame: H.Proxy): {H.Proxy}
	local list: {H.Proxy} = {}
	for _, row in frame:GetChildren() do
		if row:IsA("Frame") and row:FindFirstChild("Item") then
			table.insert(list, row)
		end
	end
	return list
end
local function scroller(max_items)
	return pebble.virtualscroller({
		item = function(index)
			return vide.create("TextLabel")({
				Text = function()
					return tostring(index())
				end,
			})
		end,
		item_size = 20,
		max_items = max_items,
	})
end

test("virtualscroller/rejects-nonpositive-row-height", scoped(function()
	for _, spacing in { -20, -21 } do
		throws(function()
			pebble.virtualscroller({ item_size = 20, separator_size = spacing, item = function() error("unexpected row") end })
		end, "positive row height")
	end
end))

test("bug/virtualscroller-parks-unused-rows", scoped(function()
	local max_items = vide.source(100)
	local frame = scroller(max_items)
	max_items(2)
	local parked = 0
	for _, row in rows(frame) do
		if row:FindFirstChild("Item"):FindFirstChildOfClass("TextLabel").Text == "-1" then
			parked += 1
			eq(row.Position.Y.Offset, -1000)
		end
	end
	eq(parked > 0, true)
end))

test("bug/virtualscroller-shrink-count", scoped(function()
	local frame = scroller(vide.source(100))
	frame.AbsoluteSize = Vector2.new(400, 600)
	frame.AbsoluteSize = Vector2.new(400, 200)
	eq(#rows(frame), 14)
end))

-- Rows by the index they show: each index once, in its place, every other row parked.
local function shown(frame)
	local by_index = {}
	for _, row in rows(frame) do
		-- lihfolk-ignore: findfirstchild-chain rows() only returns rows with an Item; a missing label should fail the test
		local index = assert(tonumber(row:FindFirstChild("Item"):FindFirstChildOfClass("TextLabel").Text))
		if index == -1 then
			eq(row.Position.Y.Offset, -1000)
		else
			eq(by_index[index], nil, `row {index} twice`)
			by_index[index] = row
			eq(row.Position.Y.Offset, 20 * (index - 1))
		end
	end
	return by_index
end
local function visible(by_index: {H.Proxy}, top: number, height: number)
	for index = top // 20 + 1, math.ceil((top + height) / 20) do
		eq(by_index[index] ~= nil, true, `row {index} at {top}, height {height}`)
	end
end

test("virtualscroller/visible-rows-keep-their-row", scoped(function()
	local frame = scroller(vide.source(1000))
	local before = shown(frame)
	for top = 7, 700, 7 do
		frame.CanvasPosition = Vector2.new(0, top)
		local after = shown(frame)
		visible(after, top, 300)
		for index, row in after do
			if before[index] then
				eq(row, before[index], `row {index} moved at {top}`)
			end
		end
		before = after
	end
end))

test("virtualscroller/reuses-parked-rows-after-regrowth", scoped(function()
	local limit = vide.source(1000)
	local frame = scroller(limit)
	frame.CanvasPosition = Vector2.new(0, 2010)
	local pool = {}
	for _, row in rows(frame) do
		pool[row] = true
	end
	limit(0)
	eq(next(shown(frame)), nil)
	limit(1000)
	visible(shown(frame), 2010, 300)
	for _, row in rows(frame) do
		eq(pool[row], true)
		pool[row] = nil
	end
	eq(next(pool), nil)
end))

test("virtualscroller/pool-follows-the-size-while-scrolled", scoped(function()
	local frame = scroller(vide.source(1000))
	frame.CanvasPosition = Vector2.new(0, 2010)
	for _, height in { 600, 100, 450, 300 } do
		frame.AbsoluteSize = Vector2.new(400, height)
		eq(#rows(frame), math.ceil(height / 20) + 4)
		visible(shown(frame), 2010, height)
	end
end))

test("bug/delay-stops-after-it-fired", function()
	local before, runs = connections(), 0
	local output: () -> {number}
	local destroy = vide.root(function()
		local input = vide.source({ 1 })
		output = H.require(source.libraries.delay)(0.05, input)
		vide.effect(function()
			output()
			runs += 1
		end)
		input({ 2 })
	end)
	steps(20)
	eq(output()[1], 2)
	local settled = runs
	steps(20)
	eq(runs, settled)
	eq(connections(), before)
	destroy()
end)

test("bug/portal-inherits-the-layout-at-once", scoped(function()
	local portal = H.require(source.components.util.portal)
	local target = screen()
	local frame = vide.create("Frame")({ portal({ inherit_layout = true }) })
	frame.Parent = target
	local content
	for _, child in target:GetChildren() do
		if child ~= frame then
			content = child
		end
	end
	eq(content.Size, UDim2.fromOffset(400, 300))
	eq(content.Position, UDim2.fromOffset(10, 10))
	target:Destroy()
end))

test("linegraph/one-values-read-per-update", scoped(function()
	local values = vide.source({ 0, 50, 100 })
	local reads, updates = 0, 0
	local graph = pebble.linegraph({
		values = function()
			reads += 1
			return values()
		end,
		max = function()
			updates += 1
			return 100
		end,
	})
	local path = H.data[graph:FindFirstChildOfClass("Path2D")]
	eq(#path.points, 3)
	eq(path.points[2].Position.X.Scale, 0.5)
	values({ 25, 75 })
	eq(#path.points, 2)
	eq(path.points[2].Position.X.Scale, 1)
	eq(path.points[2].Position.Y.Scale, 0.25)
	values({})
	eq(#path.points, 0)
	eq(reads, updates)
end))

test("bug/linegraph-single-value", scoped(function()
	local graph = pebble.linegraph({ values = vide.source({ 50 }) })
	local point = H.data[graph:FindFirstChildOfClass("Path2D")].points[1].Position
	eq(point.X.Scale, 0)
	eq(point.Y.Scale, 0.5)
end))

test("bug/bargraph-all-zero", scoped(function()
	local graph = pebble.bargraph({ values = vide.source({ 0, 0 }) })
	for _, bar in graph:GetChildren() do
		eq(bar.Size.Y.Scale, 0)
	end
end))

test("bargraph/follows-the-values", scoped(function()
	local values = vide.source({ 1, 2, 4 })
	local graph = pebble.bargraph({ values = values })
	local function sizes()
		local list = {}
		for _, bar in graph:GetChildren() do
			list[math.round(bar.Position.X.Scale * #graph:GetChildren()) + 1] = bar.Size.Y.Scale
		end
		return list
	end
	deepEq(sizes(), { 0.25, 0.5, 1 })
	values({ 1, 2, 8 })
	deepEq(sizes(), { 0.125, 0.25, 1 })
	values({ 5 })
	deepEq(sizes(), { 1 })
	values({})
	deepEq(sizes(), {})
	values({ 2, 1 })
	deepEq(sizes(), { 1, 0.5 })
end))

test("bug/pages-selected-page-removed", scoped(function()
	local function page(title)
		return {
			title = title,
			ui = function()
				return vide.create("TextLabel")({ Name = title })
			end,
		}
	end
	local labels = vide.source({ page("a"), page("b") })
	local pages = pebble.pages({ labels = labels })
	eq(pages:FindFirstChild("a", true) ~= nil, true)
	labels({})
	eq(pages:FindFirstChild("a", true), nil)
	labels({ page("c") })
	eq(pages:FindFirstChild("c", true) ~= nil, true)
end))

-- One dock at 0-100, and a widget that is dragged with the mouse.
local function docking(allow_floating)
	local docks = pebble.snapping()
	local area = docks.snap_area({ snapped = function() end })
	area.AbsolutePosition = Vector2.zero
	area.AbsoluteSize = Vector2.new(100, 100)
	local function widget()
		local dragging, snapped = vide.source(false), vide.source(false)
		return dragging,
			snapped,
			vide.root(function()
				docks.snappable({
					dragging = dragging,
					allow_floating = allow_floating,
					snapped = snapped,
					position = function() end,
					size = function() end,
				})
			end)
	end
	return widget, function(x)
		H.fire(H.services.UserInputService.InputChanged, {
			UserInputType = Enum.UserInputType.MouseMovement,
			Position = roblox.Vector3.new(x, 50, 0),
		})
	end
end

test("snapping/docks-and-floats", scoped(function()
	local widget, mouse = docking(true)
	local dragging, snapped = widget()
	mouse(500)
	dragging(true)
	eq(snapped(), false)
	mouse(50)
	eq(snapped(), true)
	local other_dragging, other = widget()
	dragging(false)
	other_dragging(true)
	eq(other(), false, "taken")
	other_dragging(false)
	dragging(true)
	mouse(500)
	eq(snapped(), false)
	dragging(false)
	mouse(50)
	other_dragging(true)
	eq(other(), true, "free again")
end))

test("bug/snapping-destroyed-widget-frees-the-dock", scoped(function()
	local widget, mouse = docking(true)
	local dragging, snapped, destroy = widget()
	mouse(50)
	dragging(true)
	eq(snapped(), true)
	destroy()
	local other_dragging, other = widget()
	other_dragging(true)
	eq(other(), true)
end))

test("bug/snapping-without-floating-keeps-the-dock", scoped(function()
	local widget, mouse = docking(false)
	local dragging, snapped = widget()
	mouse(50)
	dragging(true)
	mouse(500)
	eq(snapped(), true)
	dragging(false)
	mouse(50)
	local other_dragging, other = widget()
	other_dragging(true)
	eq(other(), false)
end))

test("bug/resizeable-bar-moves-the-nearest-split", scoped(function()
	local splits = vide.source({})
	local bar = H.require(source.components.display.resizeable_bar)({
		meaning = vide.source({ "a", "b", "c", "d" }),
		sizes = vide.source({}),
		splits = splits,
	})
	local button = bar:FindFirstChildWhichIsA("TextButton", true)
	button.AbsolutePosition = Vector2.new(10, 10)
	button.AbsoluteSize = Vector2.new(80, 32)
	H.fire(button.MouseButton1Down, 30)
	steps(1)
	H.fire(button.MouseButton1Up)
	eq(splits()[1]() > 0.25, true)
end))

test("widget/focus-release-and-reopen", function()
	local before = connections()
	for _ = 1, 2 do
		local closed, captured, lost = false, false, false
		local destroy = vide.root(function()
			local field = pebble.textfield({
				text = "draft",
				focuslost = function(text, enter)
					eq(text, "draft")
					eq(enter, false)
					lost = true
				end,
			})
			local box = field:FindFirstChildOfClass("TextBox")
			H.data[box].methods = {
				CaptureFocus = function()
					captured = true
					H.fire(box.Focused)
				end,
			}
			local widget = pebble.widget({
				title = "Editor",
				bind_to_close = function() closed = true end,
				field,
			})
			H.fire(field.Activated)
			eq(captured, true)
			H.fire(box.FocusLost, false)
			eq(lost, true)
			for _, child in widget:GetDescendants() do
				if child:IsA("ImageButton") and #child.Activated.list > 0 then
					H.fire(child.Activated)
				end
			end
			eq(closed, true)
		end)
		destroy()
		steps(1)
		eq(connections(), before, "connections left after closing")
	end
end)

test("bug/textfield-reactive-disabled", scoped(function()
	local disabled = vide.source(false)
	local field = pebble.textfield({ disabled = disabled })
	eq(field.Interactable, true)
	disabled(true)
	eq(field.Interactable, false)
end))

test("bug/button-has-its-stroke-and-corner", scoped(function()
	local stroke = vide.source(true)
	local button = pebble.button({ text = "a", stroke = stroke })
	eq(button:FindFirstChildOfClass("UICorner") ~= nil, true)
	eq(button:FindFirstChildOfClass("UIStroke") ~= nil, true)
	stroke(false)
	eq(button:FindFirstChildOfClass("UIStroke"), nil)
	stroke(true)
	eq(button:FindFirstChildOfClass("UIStroke") ~= nil, true)
	local plain = pebble.button({ text = "a", stroke = false, corner = false })
	eq(plain:FindFirstChildOfClass("UIStroke"), nil)
	eq(plain:FindFirstChildOfClass("UICorner"), nil)
end))

local function label(name)
	return vide.create("TextLabel")({ Name = name })
end

test("bug/accordion-keeps-all-children", scoped(function()
	local accordion = pebble.accordion({ text = "a", expanded = vide.source(true), set_expanded = function() end, label("one"), label("two") })
	eq(accordion:FindFirstChild("one", true) ~= nil, true)
	eq(accordion:FindFirstChild("two", true) ~= nil, true)
end))

test("bug/widget-keeps-all-children", scoped(function()
	local widget = pebble.widget({ title = "a", label("one"), label("two") })
	eq(widget:FindFirstChild("one", true) ~= nil, true)
	eq(widget:FindFirstChild("two", true) ~= nil, true)
end))

test("bug/virtualscroller-keeps-all-children", scoped(function()
	local frame = pebble.virtualscroller({ item = label, item_size = 20, label("one"), label("two") })
	eq(frame:FindFirstChild("one") ~= nil, true)
	eq(frame:FindFirstChild("two") ~= nil, true)
end))

test("bug/theme-colours-work-in-derive", scoped(function()
	for _, shades in { pebble.theme.bg, pebble.theme.acc } do
		local color = vide.derive(shades[2])
		eq(typeof(color()), "Color3")
		local settings = pebble.theme.settings
		local old, old_accent = settings.background(), settings.accent()
		settings.background({ l = 0.5, c = 0.01, h = 0.6, color = old.color })
		settings.accent({ l = 0.5, c = 0.01, h = 0.6, color = old.color })
		eq(typeof(color()), "Color3")
		settings.background(old)
		settings.accent(old_accent)
	end
end))

test("bug/resizeable-bar-extra-base-splits", scoped(function()
	local splits = vide.source({})
	H.require(source.components.display.resizeable_bar)({
		meaning = vide.source({ "a", "b" }),
		sizes = vide.source({}),
		splits = splits,
		base_splits = { 0.3, 0.6 },
	})
	eq(splits()[1](), 0.3)
end))

test("bug/select-out-of-range", scoped(function()
	local selected = vide.source(1)
	local field = pebble.select({ selected = selected, options = { "a", "b" } })
	eq(field.Name, "a")
	selected(3)
	eq(field.Name, "")
	eq(field:FindFirstChildOfClass("TextLabel").Text, "")
end))

-- A widget of 156x156 with its frame at (200, 200), the mouse is at (mouse.X, mouse.Y) without inset.
local function resizing(run: (H.Proxy, (any) -> (), () -> (), () -> ()) -> ())
	return scoped(function()
		local mouse = Vector2.new(100, 100)
		local methods = H.data[H.services.UserInputService].methods
		local old = methods.GetMouseLocation
		methods.GetMouseLocation = function()
			return mouse + Vector2.new(0, 36)
		end
		local widget = pebble.widget({ title = "a", position = Vector2.new(200, 200) })
		widget.Parent = screen()
		local frame = widget:FindFirstChildOfClass("Frame")
		local function layout()
			frame.AbsolutePosition = Vector2.new(frame.Position.X.Offset, frame.Position.Y.Offset)
			frame.AbsoluteSize = Vector2.new(frame.Size.X.Offset, frame.Size.Y.Offset)
		end
		local input = H.services.UserInputService
		local function event(name: string, kind: string)
			H.fire(input[name], { UserInputType = Enum.UserInputType[kind], Position = roblox.Vector3.new(mouse.X, mouse.Y, 0) })
			layout()
		end
		layout()
		local ok, message = pcall(run, frame, function(position)
			mouse = position
			H.fire(frame.MouseMoved, position.X, position.Y)
			event("InputChanged", "MouseMovement")
		end, function()
			event("InputBegan", "MouseButton1")
		end, function()
			event("InputEnded", "MouseButton1")
		end)
		methods.GetMouseLocation = old
		if not ok then
			error(message, 0)
		end
	end)
end

test("bug/widget-press-inside-does-not-resize", resizing(function(frame, move, press, release)
	local size = frame.Size
	steps(1)
	move(Vector2.new(250, 200 + size.Y.Offset - 20))
	press()
	move(Vector2.new(250, 200 + size.Y.Offset + 100))
	release()
	eq(frame.Size, size)
end))

test("bug/widget-left-and-top-keep-the-size", resizing(function(frame, move, press, release)
	local size, position = frame.Size, frame.Position
	for _ = 1, 3 do
		move(Vector2.new(200, 199))
		steps(1)
		press()
		move(Vector2.new(200, 200))
		release()
	end
	eq(frame.Size, size)
	eq(frame.Position, position)
end))

test("widget/stationary-pointer-rechecks-borders", resizing(function(frame, move, press, release)
	local size = frame.AbsoluteSize
	move(Vector2.new(200 + size.X, 250))
	steps(2)
	frame.AbsoluteSize = size + Vector2.new(50, 0)
	steps(1)
	press()
	move(Vector2.new(200 + size.X + 30, 250))
	release()
	eq(frame.Size.X.Offset, size.X, "old right edge is now inside")
end))

test("widget/resize-right-and-left", resizing(function(frame, move, press, release)
	local size = frame.Size
	move(Vector2.new(200 + size.X.Offset, 250))
	steps(1)
	press()
	move(Vector2.new(200 + size.X.Offset + 50, 250))
	release()
	eq(frame.Size.X.Offset, size.X.Offset + 56)
	eq(frame.Size.Y, size.Y)
	eq(frame.Position.X.Offset, 200)
	local right = 200 + frame.Size.X.Offset
	move(Vector2.new(200, 250))
	steps(1)
	press()
	move(Vector2.new(right, 250))
	release()
	eq(frame.Size.X.Offset, 106, "minimum size")
end))

H.finish("test/tests.json")
