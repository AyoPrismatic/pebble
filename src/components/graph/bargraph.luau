--!strict
--!optimize 2

local vide = require(script.Parent.Parent.Parent.Parent.vide)
local theme = require(script.Parent.Parent.Parent.util.theme)
local container = require(script.Parent.Parent.util.container)

local create = vide.create
local derive = vide.derive
local indexes = vide.indexes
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

	local max = props.max or derive(function()
		local values = props.values()
		local max = values[1] or 0
		for _, value in values do
			max = math.max(max, value)
		end
		return max
	end)

	local total = derive(function()
		return #props.values()
	end)

	return container {

		Position = props.position,
		Size = props.size,
		AnchorPoint = props.anchorpoint,

		ClipsDescendants = true,

		indexes(props.values, function(value: () -> number, index: number)
			
			return create "Frame" {
				AutoLocalize = false,

				Position = function()
					return UDim2.fromScale((index - 1) / total(), 1)
				end,
				Size = function()
					local max = read(max) :: number
					return UDim2.fromScale(
						1/total(),
						if max == 0 then 0 else value() / max
					)
				end,
				AnchorPoint = Vector2.new(0, 1),

				create "UIGradient" {
					Color = function()
						return ColorSequence.new(
							theme.acc[10](),
							theme.acc[-3]()
						)
					end,

					Rotation = 90
				}

			}

		end),

		unpack(props)

	}

end