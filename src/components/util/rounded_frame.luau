--!strict
--!optimize 2

--[[

rounded_frame is a special kind of frame with UICorner controls for every
single corner.

]]

local vide = require(script.Parent.Parent.Parent.Parent.vide)
local bindings = require(script.Parent.Parent.Parent.util.bindings)
local fixed = require(script.Parent.Parent.Parent.util.fixed)
local container = require(script.Parent.container)

local create = vide.create
local read = vide.read :: (UDim | () -> UDim) -> UDim

type can<T> = T | () -> T
type rounded_frame = {
	name: can<string>?,
	size: can<UDim2>?,
	position: can<UDim2>?,
	anchor_point: can<Vector2>?,

	topleft: can<UDim>?,
	topright: can<UDim>?,
	bottomleft: can<UDim>?,
	bottomright: can<UDim>?,

	color: can<Color3>?,

	layout: bindings.FrameProps?,

	[number]: any,
}

local function rounded_frame(props: rounded_frame)
	local topleft = props.topleft or UDim.new()
	local topright = props.topright or UDim.new()
	local bottomleft = props.bottomleft or UDim.new()
	local bottomright = props.bottomright or UDim.new()

	local function corner(name: string, position: UDim2, anchor_point: Vector2, udim: can<UDim>)
		return create "Frame" {
			Name = name,
			AutoLocalize = false,

			Size = fixed(function()
				local udim = read(udim)
				return UDim2.new(udim, udim)
			end, udim),
			Position = position,
			AnchorPoint = anchor_point,

			BackgroundTransparency = 1,
			ClipsDescendants = true,

			create "Frame" {
				Name = "TopLeft",
				AutoLocalize = false,
	
				Size = UDim2.fromScale(2, 2),
				Position = UDim2.fromScale(-anchor_point.X, -anchor_point.Y),
	
				BackgroundColor3 = props.color,
				ClipsDescendants = true,
	
				create "UICorner" {
					CornerRadius = udim
				}
			}

		}
	end

	return create "Frame" {

		Name = props.name or "RoundedFrame",
		Size = props.size,
		Position = props.position,
		AnchorPoint = props.anchor_point,

		BackgroundColor3 = props.color,

		BackgroundTransparency = 1,

		create "Folder" {
			Name = "Corner",
			
			corner("TopLeft", UDim2.fromScale(0, 0), Vector2.new(0, 0), topleft),
			corner("TopRight", UDim2.fromScale(1, 0), Vector2.new(1, 0), topright),
			corner("BottomLeft", UDim2.fromScale(0, 1), Vector2.new(0, 1), bottomleft),
			corner("BottomRight", UDim2.fromScale(1, 1), Vector2.new(1, 1), bottomright),
		
			create "Frame" {
				AutoLocalize = false,
				
				Name = "FrameLeft",

				Size = fixed(function()
					local a, b = read(topleft), read(bottomleft)
					return UDim2.new(
						0.5,
						0,
						1 - a.Scale - b.Scale,
						- (a.Offset + b.Offset)
					)
				end, topleft, bottomleft),
				Position = fixed(function()
					local a, b = read(topleft), read(bottomleft)
					return UDim2.new(
						0, 0,
						0.5 + a.Scale / 2 - b.Scale / 2,
						0 + a.Offset / 2 - b.Offset / 2
					)
				end, topleft, bottomleft),
				AnchorPoint = Vector2.new(0, 0.5),

				BackgroundColor3 = props.color,
			},

			create "Frame" {
				
				Name = "FrameRight",
				AutoLocalize = false,

				Size = fixed(function()
					local a, b = read(topright), read(bottomright)
					return UDim2.new(
						0.5,
						0,
						1 - a.Scale - b.Scale,
						- (a.Offset + b.Offset)
					)
				end, topright, bottomright),
				Position = fixed(function()
					local a, b = read(topright), read(bottomright)
					return UDim2.new(
						1, 0,
						0.5 + a.Scale / 2 - b.Scale / 2,
						0 + a.Offset / 2 - b.Offset / 2
					)
				end, topright, bottomright),
				AnchorPoint = Vector2.new(1, 0.5),

				BackgroundColor3 = props.color,
			},

			create "Frame" {
				
				Name = "FrameTop",
				AutoLocalize = false,

				Size = fixed(function()
					local a, b = read(topleft), read(topright)
					return UDim2.new(
						1 - a.Scale - b.Scale,
						- (a.Offset + b.Offset),
						0.5,
						0
					)
				end, topleft, topright),
				Position = fixed(function()
					local a, b = read(topleft), read(topright)
					return UDim2.new(
						0.5 + a.Scale / 2 - b.Scale / 2,
						0 + a.Offset / 2 - b.Offset / 2,
						0, 0
					)
				end, topleft, topright),
				AnchorPoint = Vector2.new(0.5, 0),

				BackgroundColor3 = props.color,
			},

			create "Frame" {
				
				Name = "FrameBottom",
				AutoLocalize = false,

				Size = fixed(function()
					local a, b = read(bottomleft), read(bottomright)
					return UDim2.new(
						1 - a.Scale - b.Scale,
						- (a.Offset + b.Offset),
						0.5,
						0
					)
				end, bottomleft, bottomright),
				Position = fixed(function()
					local a, b = read(bottomleft), read(bottomright)
					return UDim2.new(
						0.5 + a.Scale / 2 - b.Scale / 2,
						0 + a.Offset / 2 - b.Offset / 2,
						1, 0
					)
				end, bottomleft, bottomright),
				AnchorPoint = Vector2.new(0.5, 1),

				BackgroundColor3 = props.color,
			},
		},

		container {
			unpack(props)
		},

		props.layout

	}
	
end

return rounded_frame