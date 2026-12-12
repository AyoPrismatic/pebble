> **AI-improved fork.** This is `ayoprismatic/pebble`, a fork of [Pebble](https://github.com/alicesaidhi/pebble) by alicesaidhi.
> Its changes were made with AI assistance (Claude) and checked against a spec with snapshots of every story (`test/spec.luau`).
> It is not affiliated with or endorsed by the upstream author. For the original package, use `alicesaidhi/pebble` on Wally.
>
> The repository is at `1.0.1` (unpublished). To install the published version from Wally, use
>
> ```toml
> pebble = "ayoprismatic/pebble@^1.0.0"
> ```
>
> Every change is listed in [CHANGELOG.md](CHANGELOG.md).

# Pebble

UI components for [Vide](https://github.com/centau/vide): widgets, panes, buttons, text fields, selects,
tables, graphs, a virtual scroller and a theme.

```luau
local pebble = require(ReplicatedStorage.Packages.pebble)

pebble.widget {
	title = "Hello",
	pebble.button { text = "Click", activated = function() print("clicked") end },
}
```

The package needs a client, it adds a `ScreenGui` to `PlayerGui` when it is required.
