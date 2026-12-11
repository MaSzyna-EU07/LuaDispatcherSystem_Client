-- The theme of the interface (`gui/Theme.lua`): the nine parts of a slice, the whole scale of its pixels, the theme read from its file
-- with the flat colors for what is not there, the slices of the states of a button, and its icon and text.
local T = dofile("tests/helper.lua")
local Theme = require("gui.Theme")
local Root = require("gui.Root")
local Widgets = require("gui.Widgets")

---Returns a stand-in of an image of the given size.
local function image(w, h)
	return {getWidth = function() return w end, getHeight = function() return h end, setFilter = function() end}
end

---Returns the rectangles of the given rects joined, e.g. `"0,0,4,4>10,20,8,8"` for each part: in the image and on the screen.
local function describe(rects)
	local parts = {}
	for i, r in ipairs(rects) do
		parts[i] = string.format("%d,%d,%d,%d>%d,%d,%d,%d", r.sx, r.sy, r.sw, r.sh, r.x, r.y, r.w, r.h)
	end
	return parts
end

T.test("a slice is cut into nine parts: the corners at the whole scale, the edges and the center stretched", function()
	-- An image of 12×12 with margins of 4, over 100×20 at (10, 20).
	local parts = describe(Theme.getSliceRects(12, 12, {4, 4, 4, 4}, 10, 20, 100, 20, 1))
	assert(#parts == 9)
	assert(parts[1] == "0,0,4,4>10,20,4,4", parts[1])
	assert(parts[2] == "4,0,4,4>14,20,92,4", parts[2])
	assert(parts[3] == "8,0,4,4>106,20,4,4", parts[3])
	assert(parts[5] == "4,4,4,4>14,24,92,12", parts[5])
	assert(parts[9] == "8,8,4,4>106,36,4,4", parts[9])
	parts = describe(Theme.getSliceRects(12, 12, {4, 4, 4, 4}, 0, 0, 100, 40, 2))
	assert(parts[1] == "0,0,4,4>0,0,8,8" and parts[5] == "4,4,4,4>8,8,84,24", "at the scale 2")
	-- Uneven margins.
	parts = describe(Theme.getSliceRects(10, 8, {1, 2, 3, 0}, 0, 0, 50, 20, 1))
	assert(#parts == 6, "no bottom row")
	assert(parts[1] == "0,0,1,2>0,0,1,2" and parts[3] == "7,0,3,2>47,0,3,2", table.concat(parts, " "))
end)

T.test("the corners of a slice larger than its element are made smaller, so that they do not overlap", function()
	local rects = Theme.getSliceRects(12, 12, {4, 4, 4, 4}, 0, 0, 6, 20, 2)
	local width = 0
	for i, rect in ipairs(rects) do
		if rect.y == 0 then
			width = width + rect.w
		end
		assert(rect.w > 0)
	end
	assert(width == 6 and #rects == 6, "no middle column: " .. table.concat(describe(rects), " "))
end)

T.test("the images are drawn at the whole part of the scale of the interface, at least 1", function()
	assert(Theme.getPixelScale(0.75) == 1 and Theme.getPixelScale(1) == 1 and Theme.getPixelScale(1.25) == 1)
	assert(Theme.getPixelScale(2) == 2 and Theme.getPixelScale(2.5) == 2)
end)

T.test("the theme is read from its file, and what cannot be read is drawn with the flat colors", function()
	local path = os.tmpname()
	local files = {[path:match("^(.*/)") .. "button.png"] = image(12, 12), [path:match("^(.*/)") .. "close.png"] = image(16, 16)}
	local function load(file) return files[file] end
	_Utils.saveFile(path, [[{
		"slices": {
			"button": {"file": "button.png", "margins": [4, 4, 4, 4]},
			"panel": {"file": "missing.png", "margins": [4, 4, 4, 4]},
			"header": {"file": "button.png", "margins": [6, 4, 6, 4]}
		},
		"icons": {"close": {"file": "close.png"}},
		"colors": {"text": "#ff8000", "panel": [0.1, 0.2, 0.3], "button": [2, 0, 0]}
	}]])
	local theme = Theme(path, load)
	assert(theme.slices.button and not theme.slices.panel and not theme.slices.header, "missing, and margins which do not fit")
	assert(theme.icons.close and #theme.problems == 3, table.concat(theme.problems, "\n"))
	assert(theme:getColor("text")[1] == 1 and math.abs(theme:getColor("text")[2] - 128 / 255) < 1e-9)
	assert(theme:getColor("panel")[3] == 0.3 and theme:getColor("button") == Theme.DEFAULT_COLORS.button, "not a color: the default one")
	assert(select(2, theme:getSlice({"button_hover", "button"})) == "button", "the slice of the button for its state")
	-- The flat color when there is no slice.
	T.printed = {}
	assert(theme:drawSlice({"panel"}, 0, 0, 10, 10, 1) == false)
	-- Read again: the file is gone.
	os.remove(path)
	theme:load()
	assert(next(theme.slices) == nil and theme:getColor("text") == Theme.DEFAULT_COLORS.text and #theme.problems == 1)
	assert(theme:getIcon("close") == nil)
	-- An image of a file, loaded once.
	local loads = 0
	local images = Theme(nil, function() loads = loads + 1 return image(8, 8) end)
	assert(images:getIcon("data/ui/x.png") and images:getIcon("data/ui/x.png") and loads == 1)
end)

T.test("a button is drawn with the slice of its state, and its icon and text are placed together", function()
	local root = Root()
	local button = root:add(Widgets.Button({left = 0, top = 0, width = 4, height = 1}, "Zapisz"))
	root:updateLayout()
	assert(table.concat(button:getSliceNames(), ",") == "button")
	button.hovered = true
	assert(button:getSliceNames()[1] == "button_hover")
	button.held = true
	assert(button:getSliceNames()[1] == "button_pressed")
	button.enabled = false
	assert(button:getSliceNames()[1] == "button_disabled")
	-- An icon of 12×12 and a text of 30 pixels in 100×18, with the margins of the text of 5 and the inset of the icon of 1: the icon as it is.
	local icon, textX, textW = Widgets.placeIconAndText(0, 0, 100, 18, 12, 12, 30, 5, 1)
	assert(icon and icon.w == 12 and icon.h == 12 and icon.x == 27 and icon.y == 3, icon and (icon.x .. "," .. icon.w))
	assert(textX == 44 and textW == 51, textX .. "," .. textW)
	-- Alone in a button of 18×18: centered, not moved by the margin of the text.
	icon = Widgets.placeIconAndText(0, 0, 18, 18, 12, 12, 0, 5, 1)
	assert(icon and icon.x == 3 and icon.y == 3 and icon.w == 12)
	-- Too large: made smaller to fit within the inset.
	icon = Widgets.placeIconAndText(0, 0, 18, 18, 32, 32, 0, 5, 1)
	assert(icon and icon.w == 16 and icon.x == 1)
	assert(Widgets.placeIconAndText(0, 0, 40, 20, nil, nil, 30, 5, 1) == nil)
end)

T.test("a button pressed and released away from it, or hidden while held, is not pressed any more", function()
	local root = Root()
	local clicked = 0
	local button = root:add(Widgets.Button({left = 0, top = 0, width = 4, height = 1}, "Zapisz", function() clicked = clicked + 1 end))
	root:updateLayout()
	root:update(0, 5, 5)
	root:mousepressed(5, 5, 1)
	assert(button.held and button:getSliceNames()[1] == "button_pressed")
	root:update(0.1, 500, 500)
	root:mousereleased(500, 500, 1)
	assert(not button.held and clicked == 0, "released away: not held, and no click")
	root:update(0.1, 5, 5)
	assert(button:getSliceNames()[1] == "button_hover", "back over it: only hovered")
	root:mousepressed(5, 5, 1)
	button:hide()
	assert(not button.held, "hidden while held")
end)

T.test("Ctrl+F5 reads the theme again and tells it", function()
	local UI = require("UI")
	local ui = UI()
	local loaded = 0
	ui.root.theme = {load = function() loaded = loaded + 1 end, problems = {"x"}}
	local isCtrlPressed = _Utils.isCtrlPressed
	_Utils.isCtrlPressed = function() return true end
	T.notifications = {}
	ui:keypressed("f5")
	_Utils.isCtrlPressed = isCtrlPressed
	assert(loaded == 1 and T.notifications[1]:find("problemów: 1"), tostring(T.notifications[1]))
end)

T.finish()
