--!strict
--!optimize 2

local vide = require(script.Parent.Parent.Parent.vide)
local tablesheet = require(script.Parent.Parent.components.display.tablesheet)

return function(target)

	return vide.mount(function()

		local columns = vide.source {
			{"header", "meow", "mraow", "mrrrp", "purr", "ewewasfasdfasfwafweafweafweerwe", "a", "b", "c", "d"},
			{"header", "meow", "mraow", "mrrrp", "purr", "ewewasfasdfasfwafweafweafweerwe", "a", "b", "c", "d"},
			{"header", "meow", "mraow", "mrrrp", "purr", "ewewasfasdfasfwafweafweafweerwe", "a", "b", "c", "d"}
		}

		return tablesheet {
			suggested_column_sizes = { 0.1},
			columns = columns,

			read_value = function(column, row)
				return columns()[column][row]
			end,
			on_click = print,
			on_click2 = print,
		}

	end, target)

end