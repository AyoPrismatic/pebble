--!strict
--!optimize 2

-- Wally's forwarding module returns Vide's values but doesn't re-export its types.
-- Keep the actual functions so binding properties costs no extra callbacks.
local vide = require(script.Parent.Parent.Parent.vide)

export type Source<T> = (() -> T) & ((T) -> T)
type Action = typeof(vide.action(function() end))
type Can<T> = T | () -> T

type function Props(constructor: type)
	return assert(constructor:parameters().head)[1]
end

export type FrameProps = Props<typeof(vide.create("Frame"))>
export type ScrollProps = Props<typeof(vide.create("ScrollingFrame"))>

-- Additional classes supported at runtime but absent from Vide 1.0's create type.
type StrokeProps = {
	Color: Can<Color3>?,
	Thickness: Can<number>?,
	Transparency: Can<number>?,
	Enabled: Can<boolean>?,
	ApplyStrokeMode: Can<Enum.ApplyStrokeMode>?,
	[number]: unknown,
}

type PaddingProps = {
	PaddingTop: Can<UDim>?,
	PaddingRight: Can<UDim>?,
	PaddingBottom: Can<UDim>?,
	PaddingLeft: Can<UDim>?,
}

type Create =
	(("UIStroke") -> (StrokeProps) -> UIStroke)
	& (("UIFlexItem") -> ({ FlexMode: Can<Enum.UIFlexMode>?, ShrinkRatio: Can<number>?, [number]: unknown }) -> UIFlexItem)
	& (("UIPadding") -> (PaddingProps) -> UIPadding)
	& (("Path2D") -> ({ Thickness: Can<number>?, Color3: Can<Color3>?, [number]: unknown }) -> Path2D)
	& (("Configuration") -> ({ Name: string?, AncestryChanged: (() -> ())?, [number]: unknown }) -> Configuration)

return {
	create = (vide.create :: unknown) :: Create,
	-- A source setter returns the assigned value. changed ignores that result.
	changed = vide.changed :: <T>(string, Source<T>) -> Action,
}
