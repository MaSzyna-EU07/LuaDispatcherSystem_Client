-- The controls of the interface (`gui`): the checkbox, the text field, the scrolled container, the list, the table, the window and the dialog,
-- the layers of the windows and the panes, and the windows moved onto them: the dialog and the list of the projects.
local T = dofile("tests/helper.lua")
local Root = require("gui.Root")
local Element = require("gui.Element")
local Widgets = require("gui.Widgets")
local Checkbox = require("gui.Checkbox")
local TextInput = require("gui.TextInput")
local ScrollBox = require("gui.ScrollBox")
local List = require("gui.List")
local Table = require("gui.Table")
local Window = require("gui.Window")
local Dialog = require("gui.Dialog")

---A font of 10 pixels a byte, 10 pixels high.
local FONT = {getWidth = function(_, text) return #text * 10 end, getHeight = function() return 10 end}

---Returns a root with the font above.
---@return GuiRoot
local function newRoot()
	local root = Root()
	---@diagnostic disable-next-line: duplicate-set-field
	root.getFont = function() return FONT end
	return root
end

local CTRL, SHIFT, CTRL_SHIFT = {ctrl = true}, {shift = true}, {ctrl = true, shift = true}

T.test("a checkbox goes from mixed to checked, and is switched by a click and by Space", function()
	local root = newRoot()
	local values = {}
	local box = root:add(Checkbox({left = 0, top = 0, width = 5, height = 1}, "Zelektryfikowany", "mixed", function(value) table.insert(values, tostring(value)) end))
	root:updateLayout()
	root:mousepressed(5, 5, 1)
	root:mousereleased(5, 5, 1)
	assert(box.value == true and root.focus == box)
	root:keypressed("space")
	assert(box.value == false)
	box:setValue("mixed")
	assert(table.concat(values, ",") == "true,false", "set by the program: not told")
	-- A short text in a narrow checkbox: right after the box, without the margins of the other texts.
	local narrow = root:add(Checkbox({left = 0, top = 2, width = 4, height = 1}, "man."))
	root:updateLayout()
	T.printed = {}
	narrow:draw(root)
	local text = T.printed[#T.printed]
	assert(text.text == "man." and text.x == 20 + 2, tostring(text.text) .. " at " .. tostring(text.x))
	root:draw()
end)

T.test("a text field takes the characters of UTF-8, deletes them whole, and moves by characters and words", function()
	local changes = {}
	local input = TextInput(nil, "", function(text) table.insert(changes, text) end)
	input:onTextInput("Ł")
	input:onTextInput("ó")
	input:onTextInput("dź")
	assert(input.text == "Łódź" and input.cursor == #"Łódź")
	input:onKeyPressed("backspace", {})
	assert(input.text == "Łód" and input.cursor == #"Łód", input.text)
	input:onKeyPressed("left", {})
	input:onKeyPressed("left", {})
	assert(input.cursor == #"Ł")
	input:onKeyPressed("delete", {})
	assert(input.text == "Łd")
	assert(TextInput.length("Łódź") == 4)
	input:setText("Warszawa Wschodnia tor 4")
	input:onKeyPressed("left", CTRL)
	assert(input.cursor == #"Warszawa Wschodnia tor ")
	input:onKeyPressed("left", CTRL)
	input:onKeyPressed("backspace", CTRL)
	assert(input.text == "Warszawa tor 4", input.text)
	input:onKeyPressed("home", {})
	input:onKeyPressed("right", CTRL)
	assert(input.cursor == #"Warszawa")
	assert(table.concat(changes, "|") == "Ł|Łó|Łódź|Łód|Łd|Warszawa tor 4", table.concat(changes, "|"))
end)

T.test("the text is selected with Shift and Ctrl+A, and cut, copied and pasted through the clipboard", function()
	local clipboard = TextInput.clipboard
	local copied = ""
	TextInput.clipboard = {get = function() return "Rem\nbertów" end, set = function(text) copied = text end}
	local input = TextInput(nil, "tor 4")
	input:onKeyPressed("home", {})
	input:onKeyPressed("right", SHIFT)
	input:onKeyPressed("right", SHIFT)
	assert(input:getSelectedText() == "to")
	input:onKeyPressed("c", CTRL)
	assert(copied == "to" and input.text == "tor 4")
	input:onKeyPressed("x", CTRL)
	assert(input.text == "r 4" and input.cursor == 0 and not input:getSelection())
	input:onKeyPressed("v", CTRL)
	assert(input.text == "Rem bertówr 4", "the end of the line becomes a space: " .. input.text)
	input:onKeyPressed("a", CTRL)
	input:onTextInput("X")
	assert(input.text == "X", "typed over the selection")
	TextInput.clipboard = clipboard
end)

T.test("the changes are undone and redone", function()
	local input = TextInput(nil, "")
	input:onTextInput("a")
	input:onTextInput("b")
	input:onKeyPressed("z", CTRL)
	assert(input.text == "a")
	input:onKeyPressed("z", CTRL)
	assert(input.text == "")
	input:onKeyPressed("y", CTRL)
	assert(input.text == "a")
	input:onKeyPressed("z", CTRL_SHIFT)
	assert(input.text == "ab")
	input:onTextInput("c")
	input:onKeyPressed("y", CTRL)
	assert(input.text == "abc", "nothing to redo after a new change")
end)

T.test("a mixed field shows ..., is replaced by the first character or cleared, and does not submit untouched", function()
	local submits, changes = {}, {}
	local input = TextInput(nil, "", function(text) table.insert(changes, text) end, function(text) table.insert(submits, text) end)
	input:setMixed()
	input:onKeyPressed("left", {})
	input:onSubmit()
	assert(#changes == 0 and #submits == 0 and input.mixed, "untouched")
	input:onTextInput("5")
	assert(input.text == "5" and not input.mixed and changes[1] == "5")
	input:onSubmit()
	assert(submits[1] == "5")
	input:setMixed()
	input:onKeyPressed("backspace", {})
	assert(input.text == "" and not input.mixed and changes[2] == "")
end)

T.test("an empty field shows its placeholder grayed, which is not its text", function()
	local root = newRoot()
	local field = root:add(TextInput({left = 0, top = 0, width = 10, height = 1}))
	field.placeholder = "30"
	root:updateLayout()
	T.printed = {}
	field:draw(root)
	assert(T.printed[1] and T.printed[1].text == "30" and field.text == "", "the placeholder")
	field:setText("5")
	T.printed = {}
	field:draw(root)
	for _, printed in ipairs(T.printed) do
		assert(printed.text ~= "30", "a field with a text shows no placeholder")
	end
end)

T.test("a filter and the most characters keep out what does not fit", function()
	local input = TextInput(nil, "")
	input.filter = function(char) return char:find("%d") ~= nil end
	input.maxLength = 3
	input:insert("1a2b3c4")
	assert(input.text == "123", input.text)
	input:onTextInput("5")
	assert(input.text == "123")
end)

T.test("the mouse places the cursor, selects by dragging and a word by a double click, and a long text scrolls with the cursor", function()
	local root = newRoot()
	-- 10 units of 20 pixels, the margin of 5: 190 pixels for 19 characters.
	local input = root:add(TextInput({left = 0, top = 0, width = 10, height = 1}, "Warszawa Rembertow"))
	root:updateLayout()
	root:mousepressed(5 + 32, 5, 1)
	assert(root.focus == input and input.cursor == 3, tostring(input.cursor))
	root:update(0.1, 5 + 72, 5)
	root:mousereleased(5 + 72, 5, 1)
	assert(input:getSelectedText() == "szaw", tostring(input:getSelectedText()))
	root:update(1, 5 + 120, 5)
	root:mousepressed(5 + 120, 5, 1)
	root:mousereleased(5 + 120, 5, 1)
	root:mousepressed(5 + 120, 5, 1)
	root:mousereleased(5 + 120, 5, 1)
	assert(input:getSelectedText() == "Rembertow", tostring(input:getSelectedText()))
	input:setText(string.rep("x", 30))
	input:scrollToCursor(FONT, 190)
	assert(input.scroll == 110, "the end of the text at the right of the field")
	input:onKeyPressed("home", {})
	input:scrollToCursor(FONT, 190)
	assert(input.scroll == 0)
	T.printed = {}
	root:draw()
end)

T.test("a scrolled container scrolls by the wheel anywhere over it, by its thumb and its track, and to the element with the focus", function()
	local root = newRoot()
	local box = root:add(ScrollBox({left = 0, top = 0, width = 10, height = 5}))
	local fields = {}
	for i = 1, 20 do
		local field = box:add(TextInput({left = 0, top = i - 1, right = 0, height = 1}, tostring(i)))
		fields[i] = field
	end
	root:updateLayout()
	assert(box.contentHeight == 400 and box:getMaxScroll() == 300 and box.barWidth == 15)
	assert(root:wheelmoved(10, 10, 0, -1) and box.scroll == 60, "over a field: " .. box.scroll)
	root:updateLayout()
	assert(fields[4].y == 0)
	-- The track below the thumb: a page down.
	local thumb = assert(box:getThumb())
	root:mousepressed(thumb.x + 2, thumb.y + thumb.h + 5, 1)
	root:mousereleased(thumb.x + 2, thumb.y + thumb.h + 5, 1)
	assert(box.scroll == 160, tostring(box.scroll))
	-- The thumb dragged to the bottom.
	thumb = assert(box:getThumb())
	root:update(0.5, thumb.x + 2, thumb.y + 2)
	assert(box:getThumbSliceNames(thumb.x + 2, thumb.y + 2)[1] == "scrollbar_thumb_hover")
	root:mousepressed(thumb.x + 2, thumb.y + 2, 1)
	assert(box:getThumbSliceNames(0, 0)[1] == "scrollbar_thumb_pressed", "pressed, also when the mouse leaves it")
	root:update(0.1, thumb.x + 2, thumb.y + 2 + 100)
	root:mousereleased(thumb.x + 2, thumb.y + 102, 1)
	assert(box.scroll == 300 and box:getThumbSliceNames(0, 0)[1] == "scrollbar_thumb", tostring(box.scroll))
	-- Tab to the first field: scrolled to it.
	root:setFocus(fields[1])
	assert(box.scroll == 0)
	-- Nothing to scroll: the wheel goes on.
	local small = root:add(ScrollBox({left = 20, top = 0, width = 5, height = 5}))
	small:add(Element({left = 0, top = 0, height = 1}))
	root:updateLayout()
	assert(small.barWidth == 0 and small:onWheel(0, 1) == nil)
	root:draw()
end)

---Returns the items of a list: `n` rows, with a header before the third one if asked.
local function items(n, header)
	local list = {}
	for i = 1, n do
		if header and i == 3 then
			table.insert(list, {id = "h", text = "Blokada", header = true})
		end
		table.insert(list, {id = tostring(i), text = "Projekt " .. i})
	end
	return list
end

T.test("a list selects its items by a click and the keys, skipping the headers, activates them, and keeps the selection", function()
	local root = newRoot()
	local selected, activated = {}, {}
	local list = root:add(List({left = 0, top = 0, width = 10, height = 5}, function(item) table.insert(selected, item and item.id or "-") end,
		function(item) table.insert(activated, item.id) end))
	list:setItems(items(30, true))
	root:updateLayout()
	root:mousepressed(5, 25, 1)
	root:mousereleased(5, 25, 1)
	assert(list.selected == "2" and root.focus == list)
	root:keypressed("down")
	assert(list.selected == "3", "over the header: " .. tostring(list.selected))
	root:keypressed("up")
	assert(list.selected == "2")
	root:keypressed("end")
	root:updateLayout()
	assert(list.selected == "30" and list.scroll == list:getMaxScroll(), "scrolled to it")
	root:keypressed("pageup")
	assert(list.selected == "26", tostring(list.selected))
	root:keypressed("return")
	assert(activated[1] == "26")
	root:keypressed("home")
	root:updateLayout()
	-- A double click.
	root:update(1, 5, 5)
	root:mousepressed(5, 5, 1)
	root:mousereleased(5, 5, 1)
	root:mousepressed(5, 5, 1)
	root:mousereleased(5, 5, 1)
	assert(activated[2] == "1")
	-- The rows from the edges, and the frame of the focus over them, drawn after them.
	assert(list.clipInset == 0 and list.rows.x == 0)
	T.printed = {}
	local order = {}
	local drawOver, drawRow = list.drawOver, List.Row.draw
	list.drawOver = function(this, r) table.insert(order, "over") drawOver(this, r) end
	List.Row.draw = function(this, r) table.insert(order, "row") drawRow(this, r) end
	root:draw()
	list.drawOver, List.Row.draw = drawOver, drawRow
	assert(order[#order] == "over" and order[1] == "row", table.concat(order, ","))
	root:setFocus(nil)
	list:setItems(items(5))
	assert(list.selected == "1", "still there")
	list:setItems({{id = "x", text = "x"}})
	assert(list.selected == nil, "gone")
	root:draw()
end)

T.test("a field submits its text changed when it loses the focus, and the row pressed meanwhile, its items set again, is still clicked", function()
	local root = newRoot()
	local submitted, selected = {}, {}
	local list
	local field = root:add(TextInput({left = 0, top = 0, width = 10, height = 1}, "A", nil, function(text)
		table.insert(submitted, text)
		-- The lists are shown again as the text is saved.
		list:setItems(items(5))
	end))
	field.submitOnBlur = true
	list = root:add(List({left = 0, top = 1, width = 10, height = 5}, function(item) table.insert(selected, item and item.id or "-") end))
	list:setItems(items(5))
	root:updateLayout()
	root:setFocus(field)
	root:setFocus(nil)
	assert(#submitted == 0, "not changed: nothing submitted")
	root:setFocus(field)
	root:textinput("B")
	root:mousepressed(5, 65, 1)
	root:mousereleased(5, 65, 1)
	assert(table.concat(submitted, ",") == "AB" and list.selected == "3", table.concat(submitted, ",") .. " " .. tostring(list.selected))
	-- Submitted by Enter: not again.
	root:setFocus(field)
	root:textinput("C")
	root:keypressed("return")
	root:setFocus(nil)
	assert(table.concat(submitted, ",") == "AB,ABC", table.concat(submitted, ","))
end)

T.test("a table places its cells in its columns, cuts the long ones with their row as the tip, and sorts the rows of each group", function()
	local root = newRoot()
	local tbl = root:add(Table({left = 0, top = 0, width = 20, height = 10}, {{title = "Pociąg", width = 4}, {title = "Stan"}, {title = "Od", width = 3}}))
	tbl:setItems({
		{id = "b", text = "Blokada B", header = true},
		{id = "R10", cells = {"R10", "czeka", "10:05"}},
		{id = "R9", cells = {"R9", "jedzie", "9:59"}},
		{id = "c", text = "Blokada C", header = true},
		{id = "R2", cells = {"R2", string.rep("x", 40), "10:00"}},
		{id = "R1", cells = {"R1", "czeka", ""}},
	})
	root:updateLayout()
	assert(tbl.spans[1].x == 0 and tbl.spans[1].w == 80 and tbl.spans[2].w == 400 - 15 - 80 - 60 and tbl.spans[3].x == 80 + 245)
	local title = tbl.titles[1]
	assert(title.x == 0 and title.w == 80)
	-- Each title its own part of the header, the last one to the right end of the table, over the scroll bar too.
	assert(tbl.titles[2].x == 80 and tbl.titles[2].w == 245 and tbl.titles[3].x == 80 + 245 and tbl.titles[3].w == 60 + 15)
	-- The arrow of the sorting: drawn from the icon, or as a character without it.
	local drawn = {}
	root.theme.icons.sort_ascending = {getWidth = function() return 10 end, getHeight = function() return 10 end}
	local draw = love.graphics.draw
	---@diagnostic disable-next-line: duplicate-set-field
	love.graphics.draw = function(image) table.insert(drawn, image) end
	tbl:sortBy(2)
	T.printed = {}
	tbl.titles[2]:draw(root)
	love.graphics.draw = draw
	assert(drawn[1] == root.theme.icons.sort_ascending and T.printed[1].text == "Stan", "the icon, and the title without a character")
	root.theme.icons.sort_ascending = nil
	T.printed = {}
	tbl.titles[2]:draw(root)
	assert(T.printed[1].text == "Stan ▲", T.printed[1].text)
	tbl.sortColumn = nil
	root:mousepressed(5, 5, 1)
	root:mousereleased(5, 5, 1)
	local order = {}
	for i, item in ipairs(tbl.list.items) do
		order[i] = item.id
	end
	assert(table.concat(order, ",") == "b,R9,R10,c,R1,R2", "the numbers within the texts as numbers: " .. table.concat(order, ","))
	root:update(1, 5, 5)
	root:mousepressed(5, 5, 1)
	root:mousereleased(5, 5, 1)
	order = {}
	for i, item in ipairs(tbl.list.items) do
		order[i] = item.id
	end
	assert(table.concat(order, ",") == "b,R10,R9,c,R2,R1", table.concat(order, ","))
	assert(Table.compareCells("9", "10") == true and Table.compareCells("a", "B") == true and Table.compareCells("1", "a") == true)
	assert(Table.compareCells("9:59", "10:05") == true and Table.compareCells("ROJ10898", "ROJ9") == false and Table.compareCells("R1", "r1") == nil)
	assert(Table.compareCells("R1", "R1a") == true, "the shorter first")
	T.printed = {}
	root:draw()
	local row = assert(tbl.list.rows:find("R2"))
	assert(row.tip == "R2 | " .. string.rep("x", 40) .. " | 10:00", tostring(row.tip))
	local whole = assert(tbl.list.rows:find("R1"))
	assert(whole.tip == nil, "nothing cut")
end)

T.test("a window is moved by its title bar within the screen, comes on top when pressed, and is closed by its button", function()
	local root = newRoot()
	local a = root.windows:add(Window("A", 10, 5))
	local b = root.windows:add(Window("B", 10, 5))
	local closed = false
	a.closeAction = function() closed = true end
	root:updateLayout()
	assert(a.x == 700 and a.y == 400, "centered")
	-- B is on top; a click on A brings it there.
	b:moveBy(300, 0)
	root:updateLayout()
	root:mousepressed(a.x + 5, a.y + 30, 1)
	assert(root.windows.children[#root.windows.children] == a)
	root:mousereleased(a.x + 5, a.y + 30, 1)
	-- Dragged by the title bar, not beyond the screen.
	root:update(0, a.x + 5, a.y + 5)
	root:mousepressed(a.x + 5, a.y + 5, 1)
	root:update(0.1, a.x + 5 - 2000, a.y + 5 - 2000)
	root:mousereleased(0, 0, 1)
	root:updateLayout()
	local o = Window.BACKGROUND_MARGIN
	assert(a.x == o and a.y == o, "with its background on the screen: " .. a.x .. "," .. a.y)
	assert(root:getElementAt(1, 1) == a, "its background takes the mouse")
	-- The screen becomes smaller: the window stays on it.
	a:moveBy(1400, 800)
	root:setSize(1000, 700)
	root:updateLayout()
	assert(a.x + a.w + o <= 1000 and a.y + a.h + o <= 700, a.x .. "," .. a.y)
	-- A window wider and higher than the window of the program: made as large as it, with its close button on it.
	local wide = root.windows:add(Window("Wide", 100, 60))
	root:updateLayout()
	local wideClose = assert(wide:find("close"))
	assert(wide.x == o and wide.w == 1000 - o * 2 and wide.y == o and wide.h == 700 - o * 2, wide.x .. "," .. wide.w .. "," .. wide.h)
	assert(wideClose.x + wideClose.w <= 1000 and root:getElementAt(wideClose.x + 2, wideClose.y + 2) == wideClose, "the close button can be reached")
	wide:remove()
	root:updateLayout()
	local close = assert(a:find("close"))
	root:mousepressed(close.x + 2, close.y + 2, 1)
	root:mousereleased(close.x + 2, close.y + 2, 1)
	assert(not a.visible and closed)
	root:draw()
end)

T.test("the elements of a window stand 2 pixels apart, the rows and the titles of a table touch, and the panes have no space", function()
	local root = newRoot()
	local window = root.windows:add(Window("W", 20, 10))
	local a = window.content:add(Widgets.Button({left = 0, top = 0, width = 4, height = 1}, "A"))
	local b = window.content:add(Widgets.Button({left = 4, top = 0, width = 4, height = 1}, "B"))
	local stack = window.content:add(Widgets.Stack({left = 0, top = 1, width = 8, height = 1}, "horizontal"))
	local c = stack:add(Widgets.Button({width = 4}, "C"))
	local d = stack:add(Widgets.Button({width = 4}, "D"))
	local tbl = window.content:add(Table({left = 0, top = 2, right = 0, bottom = 0}, {{title = "X"}}))
	tbl:setItems(items(3))
	local pane = root.panes:add(Widgets.Stack({left = 0, top = 0, width = 8, height = 1}, "horizontal"))
	local e = pane:add(Widgets.Button({width = 4}, "E"))
	local f = pane:add(Widgets.Button({width = 4}, "F"))
	root:updateLayout()
	assert(b.x - (a.x + a.w) == 2 and a.w == 78 and a.y == window.y + 20 + 1, "in the content: " .. b.x - (a.x + a.w))
	assert(d.x - (c.x + c.w) == 2, "in a stack of the content too")
	assert(window.titleBar.x == window.x and window.titleBar.w == window.w, "the title bar across the window")
	local first, second = assert(tbl.list.rows:find("1")), assert(tbl.list.rows:find("2"))
	assert(second.y == first.y + first.h and tbl.list.y == tbl.header.y + tbl.header.h, "the rows and the titles touch")
	assert(f.x == e.x + e.w and e.w == 80, "the panes")
	root:setScaleSetting(2)
	root:updateLayout()
	assert(b.x - (a.x + a.w) == 4, "at the scale of the images")
end)

T.test("a dialog puts its buttons in their places, is as wide as its text, takes the mouse and the keys, Enter its first button, Escape the last", function()
	local root = newRoot()
	local dialog = root.windows:add(Dialog())
	local behind = root.panes:add(Widgets.Button({left = 0, top = 0, width = 80, height = 45}, "behind", function() error("clicked behind the dialog") end))
	local chosen = {}
	local function places(count)
		local choices = {}
		for i = 1, count do
			choices[i] = {text = tostring(i)}
		end
		dialog:show("T", {}, choices)
		local shown = {}
		for i = 1, 3 do
			table.insert(shown, dialog.buttons[i].visible and dialog.buttons[i].text or "-")
		end
		return table.concat(shown, " ")
	end
	assert(places(1) == "- 1 -" and places(2) == "1 - 2" and places(3) == "1 2 3")
	dialog:show("Zapis", {"short"}, {{text = "A", action = function() table.insert(chosen, "A") end}, {text = "B", action = function() table.insert(chosen, "B") end}})
	root:updateLayout()
	assert(dialog.window.w == 18 * 20 and dialog.buttons[3].x == dialog.window.x + 12 * 20 + 1, "the smallest width, and a pixel of the margin")
	assert(dialog.buttons[3].w == 4 * 20 - 2)
	-- 60 characters of 10 pixels: 30 units, with the margins of the label half a unit more, and a unit at each side.
	dialog:show("Zapis", {string.rep("x", 60)}, {{text = "A", action = function() table.insert(chosen, "A") end}, {text = "B", action = function() table.insert(chosen, "B") return false end}})
	root:updateLayout()
	assert(dialog.window.w == 33 * 20 and dialog.window.x == (1600 - 33 * 20) / 2, tostring(dialog.window.w))
	assert(root:getElementAt(5, 5) == dialog and root.focus == dialog, "over the whole screen")
	root:mousepressed(5, 5, 1)
	root:mousereleased(5, 5, 1)
	assert(root.focus == dialog, "the focus stays with it")
	root:keypressed("escape")
	assert(chosen[1] == "B" and dialog.visible, "B keeps it open")
	root:keypressed("return")
	assert(chosen[2] == "A" and not dialog.visible)
	assert(root:getElementAt(5, 5) == behind, "hidden: the panes take the mouse again")
	-- The close button closes it without a choice.
	dialog:show("T", {}, {{text = "A"}})
	root:updateLayout()
	local close = assert(dialog.window:find("close"))
	root:mousepressed(close.x + 2, close.y + 2, 1)
	root:mousereleased(close.x + 2, close.y + 2, 1)
	assert(not dialog.visible and #chosen == 2)
	-- Shown again: no button is under the mouse any more.
	for i, button in ipairs(dialog.buttons) do
		button.hovered = true
	end
	root.hovered = dialog.buttons[1]
	dialog:hide()
	dialog:show("T", {}, {{text = "A"}, {text = "B"}})
	assert(not dialog.buttons[1].hovered, "the mouse has left it when it has been hidden")
	root:draw()
end)

T.test("the mouse over a window or a pane is over the interface, and over the rest of the screen over the schematic", function()
	local UI = require("UI")
	local ui = UI()
	local window = ui.root.windows:add(Window("W", 10, 5))
	local pane = ui.root.panes:add(Widgets.Panel({left = 0, top = 0, width = 10, height = 1}))
	ui.root:updateLayout()
	_MouseX, _MouseY = window.x + 5, window.y + 5
	assert(ui:isMouseInUI())
	_MouseX, _MouseY = pane.x + 5, pane.y + 5
	assert(ui:isMouseInUI())
	_MouseX, _MouseY = 5, 600
	assert(not ui:isMouseInUI())
	_MouseX, _MouseY = 0, 0
end)

T.test("the dialog and the list of the projects work on the tree of the interface", function()
	local UI = require("UI")
	local UIDialog = require("UIDialog")
	local UIProjectList = require("UIProjectList")
	local ui = UI()
	ui.root.fonts[12] = FONT
	local dialog = UIDialog(ui)
	local chosen = nil
	dialog:show("Wyjście", {"Czy chcesz zapisać projekt?"}, {{text = "Zapisz", action = function() chosen = "save" end}, {text = "Anuluj"}})
	assert(dialog:isShown() and ui:getFocus() == dialog.dialog)
	ui.root:keypressed("return")
	assert(chosen == "save" and not dialog:isShown())
	local previousManager, previousProject, previousCommands = _ProjectManager, _Project, _Commands
	_ProjectManager = {getProjectList = function() return {"aetczewo", "lk2dev"} end}
	local loaded, created = nil, nil
	_Project = {name = "lk2dev", load = function(_, name) loaded = name end, create = function(_, name) created = name end,
		getNewNameProblem = function(name, existing) return name == "" and "Nazwa jest pusta." or nil end}
	_Commands = {afterUnsavedChanges = function(_, title, action) action() end}
	local projects = UIProjectList(ui)
	projects:show()
	ui.root:updateLayout()
	assert(projects.window.visible and #projects.projects.items == 2 and projects.projects.selected == "lk2dev")
	projects.projects:select("aetczewo")
	projects.projects:activate()
	assert(loaded == "aetczewo" and not projects.window.visible)
	projects:show()
	T.notifications = {}
	projects:createProject()
	assert(T.notifications[1] == "Nazwa jest pusta." and projects.window.visible)
	projects.newName:onTextInput("nowy")
	projects.newName:onSubmit()
	assert(created == "nowy" and projects.newName.text == "" and not projects.window.visible)
	_ProjectManager, _Project, _Commands = previousManager, previousProject, previousCommands
end)

T.finish()
