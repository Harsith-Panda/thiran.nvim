-- The look this config ships. It is the Ghostty terminal and Obsidian v4 palette.
--
-- Another theme:
--   1. Add that colorscheme under lua/thiran/plugins/.
--   2. Set `colorscheme` to its name.
--   Set `colorscheme` to false to leave colors alone.
--
-- `border` is the frame around floats. "single" is square. "rounded" is the curve.
-- :ThiranSetup can change the frame. That answer overrides the value below.
local border = require("thiran.config.setup").border("single")

return {
	colorscheme = "thiran",
	border = border,
}
