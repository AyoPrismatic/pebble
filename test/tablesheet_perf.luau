--!strict
--!optimize 2

-- Cell widths of the tablesheet, edge columns included, through drags and column changes.
-- From the repo root after `wally install`: `lune run test/tablesheet_perf` (STRICT=1 too).

local process = require("@lune/process")
local H = require("./harness")

local roblox = H.reflect()
local Vector2 = roblox.Vector2
H.env.server, H.env.client = false, true
local mouse = 0
H.service("UserInputService", { "InputBegan", "InputChanged", "InputEnded" }, {
	GetMouseLocation = function()
		return Vector2.new(mouse, 0)
	end,
	IsMouseButtonPressed = function()
		return true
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

local packages = H.tree("Packages", "Packages", H.services.ReplicatedStorage)
local pebble = H.require(H.tree("src", "pebble", packages))
local vide = H.require(packages.vide)
vide.step(0)
vide.strict = process.env.STRICT ~= nil

local function columns_of(count)
	local columns = {}
	for column = 1, count do
		columns[column] = { `head{column}`, `cell{column}` }
	end
	return columns
end

local function widths(sheet: H.Proxy, expected: {number}, label: string)
	for column, width in expected do
		local cell = sheet:FindFirstChild(`cell{column}`, true)
		local scale = cell.Size.X.Scale
		assert(math.abs(scale - width) < 1e-4, `{label}: column {column} is {scale}, expected {width}`)
	end
end

type Columns = ({{string}}) -> ()
local function sheet_test(id: string, count: number, run: (H.Proxy, Columns, {string}) -> ())
	H.test(id, function()
		local columns = vide.source(columns_of(count))
		local calls: {string} = {}
		local sheet: H.Proxy
		local destroy = vide.root(function()
			sheet = pebble.tablesheet({
				columns = columns,
				on_click = function(column, row)
					table.insert(calls, `left/{column}/{row}`)
				end,
				on_click2 = function(column, row)
					table.insert(calls, `right/{column}/{row}`)
				end,
				read_value = function(column, row)
					local values = columns()[column]
					return values and values[row]
				end,
			})
		end)
		local ok, err = pcall(run, sheet, columns, calls)
		destroy()
		assert(ok, tostring(err))
	end)
end

local function drag(sheet: H.Proxy, from: number, to: number, whileDown: (() -> ())?)
	local bar: H.Proxy?
	for _, descendant in sheet:GetDescendants() do
		if descendant:IsA("TextButton") and #descendant.MouseButton1Down.list > 0 then
			bar = descendant
			break
		end
	end
	assert(bar, "missing resize bar")
	mouse = from
	H.fire(bar.MouseButton1Down, from)
	if whileDown then whileDown() end
	mouse = to
	H.fire(H.services.RunService.Heartbeat, 1 / 60)
	H.fire(bar.MouseButton1Up)
end

sheet_test("tablesheet/drag-both-edge-columns", 5, function(sheet, _, calls)
	widths(sheet, { 0.2, 0.2, 0.2, 0.2, 0.2 }, "mount")
	drag(sheet, 80, 100) -- the first split, 0.2 -> 0.25
	widths(sheet, { 0.25, 0.15, 0.2, 0.2, 0.2 }, "first split")
	drag(sheet, 320, 300) -- the last split, 0.8 -> 0.75
	widths(sheet, { 0.25, 0.15, 0.2, 0.15, 0.25 }, "last split")
	H.fire(sheet:FindFirstChild("cell5", true).Activated)
	H.fire(sheet:FindFirstChild("cell1", true).MouseButton2Click)
	assert(table.concat(calls, ",") == "left/5/3,right/1/3", table.concat(calls, ","))
end)

sheet_test("tablesheet/removed-split-during-drag", 3, function(sheet, columns)
	drag(sheet, 267, 310, function()
		columns(columns_of(1))
	end)
	widths(sheet, { 1 }, "after removing the split")
	columns(columns_of(2))
	drag(sheet, 200, 150)
	widths(sheet, { 0.375, 0.625 }, "next drag")
end)

sheet_test("tablesheet/single-column", 1, function(sheet)
	widths(sheet, { 1 }, "mount")
end)

sheet_test("tablesheet/column-count-changes", 2, function(sheet, columns)
	widths(sheet, { 0.5, 0.5 }, "mount")
	columns(columns_of(4))
	widths(sheet, { 0.25, 0.25, 0.25, 0.25 }, "4 columns") -- the old 0.5 split is capped at 1/4
	columns(columns_of(1))
	widths(sheet, { 1 }, "1 column")
end)

H.finish()
