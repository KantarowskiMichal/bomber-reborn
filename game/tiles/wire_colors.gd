class_name WireColors
## The colors of button channels (LevelData.Tile.BUTTON's "channel"): a
## button, the lamp on a gate and the wires in the level editor show their
## channel's color, so what's wired together looks it.

const COLORS: Array[Color] = [
	Color("ff5d5d"), Color("4ab8f2"), Color("7bd84a"), Color("f2b632"),
	Color("c77dff"), Color("ff8fd1"), Color("3de0c8"), Color("ff9f45"),
]
## A wired tile's lamp when it's not wired to anything (channel 0).
const NONE := Color("6d7594")


## Channel `channel`'s color (0: none).
static func of(channel: int) -> Color:
	if channel <= 0:
		return NONE
	return COLORS[(channel - 1) % COLORS.size()]
