--!strict
--!optimize 2

local RunService = game:GetService("RunService")

local vide = require(script.Parent.Parent.Parent.vide)

local source = vide.source
local effect = vide.effect
local cleanup = vide.cleanup

return function<T>(delay: number, input: () -> T): () -> T
	local output = source(input())

	effect(function()
			local v = input()
			local t = delay

			local connection: RBXScriptConnection
			connection = RunService.Heartbeat:Connect(function(dt)
				t -= dt
				if t > 0 then return end
				connection:Disconnect()
				output(v)
			end)
			cleanup(connection)

	end)

	return output
end