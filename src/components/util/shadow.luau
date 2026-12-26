--!strict
--!optimize 2

local bindings = require(script.Parent.Parent.Parent.util.bindings)


type can<T> = T | () -> T
type props = {
	zindex: can<number>?,
	transparency: can<number>?
}

return function(props: props)
	
	return bindings.create "UIStroke" {

		Thickness = 2,
		Color = Color3.new(0, 0, 0),
		Transparency = 0.8

	}
end