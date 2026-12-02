local vide = require(script.Parent.Parent.Parent.vide)
local reduced_motion = require(script.Parent.reduced_motion)

local source = vide.source
local spring = vide.spring
local untrack = vide.untrack

type Animation = "move" | ""

return function<T>(s: () -> T)
	if reduced_motion:consume() then
		local type = typeof(untrack(s))
		if type == "UDim" or type == "UDim2" or type == "Vector2" then
			return function()
				return s()
			end
		end
	end

	local spr = spring(s, 0.1)
	return function()
		return spr()
	end
end