--!strict
--!optimize 2

--[[

Returns the getter for a property if any option it reads is a function, or else
its value, so that a fixed option costs no effect.

]]

type can<T> = T | () -> T

return function<T>(get: () -> T, a: unknown, b: unknown): can<T>
	return if type(a) == "function" or type(b) == "function" then get else get()
end
