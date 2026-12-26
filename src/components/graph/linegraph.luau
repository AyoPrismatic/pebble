--!strict
--!optimize 2

local vide = require(script.Parent.Parent.Parent.Parent.vide)
local bindings = require(script.Parent.Parent.Parent.util.bindings)
local theme = require(script.Parent.Parent.Parent.util.theme)
local container = require(script.Parent.Parent.util.container)

local source = vide.source
local action = vide.action
local effect = vide.effect
local read = vide.read

type can<T> = T | () -> T
type props = {

	position: can<UDim2>?,
	size: can<UDim2>?,
	anchorpoint: can<Vector2>?,

	values: () -> {number},
	max: can<number>?,
	min: can<number>?,

	[number]: Instance
}

return function(props: props)

	local path2d = source(nil :: Path2D?)

	effect(function()
		local path = (path2d :: () -> Path2D?)()
		if not path then return end
		local values = props.values()
		local total = #values
		local points = table.create(total) :: {Path2DControlPoint}
		local max = (read(props.max) :: number?) or 100
		local min = (read(props.min) :: number?) or 0
		local diff = if max == min then 1 else math.abs(max - min)
		local last = math.max(total - 1, 1)

		for index, value in values do
			table.insert(
				points,
				Path2DControlPoint.new(
					UDim2.fromScale(
						(index - 1) / last, 1 - (value - min) / diff
					)
				)
			)
		end

		path:SetControlPoints(points)
	end)

	return container {

		Position = props.position,
		Size = props.size,
		AnchorPoint = props.anchorpoint,
		
		ClipsDescendants = true,

		bindings.create "Path2D" {

			Thickness = 2,
			Color3 = theme.acc[3],

			action(function(instance) path2d(instance :: Path2D) end)

		},

		unpack(props)

	}

end