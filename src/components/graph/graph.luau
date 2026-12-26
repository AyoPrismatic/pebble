--!strict
--!optimize 2

local vide = require(script.Parent.Parent.Parent.Parent.vide)
local bindings = require(script.Parent.Parent.Parent.util.bindings)
local theme = require(script.Parent.Parent.Parent.util.theme)
local container = require(script.Parent.Parent.util.container)

local source = vide.source
local action = vide.action
local effect = vide.effect

type can<T> = T | () -> T
type props = {

	position: can<UDim2>?,
	size: can<UDim2>?,
	anchorpoint: can<Vector2>?,

	values: () -> {Path2DControlPoint},

	[number]: Instance

}

return function(props: props)

	local path2d = source(nil :: Path2D?)

	effect(function()
		local path = (path2d :: () -> Path2D?)()
		if not path then return end
		path:SetControlPoints(props.values())
	end)

	return container {

		Position = props.position,
		Size = props.size,
		AnchorPoint = props.anchorpoint,

		bindings.create "Path2D" {

			Thickness = 2,
			Color3 = theme.acc[3],

			action(function(instance) path2d(instance :: Path2D) end)

		},

		unpack(props)

	}

end