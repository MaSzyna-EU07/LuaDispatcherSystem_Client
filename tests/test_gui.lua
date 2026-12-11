-- The core of the interface (`gui`): the tree of the elements, the layout at the scale of the window, the events going up the tree,
-- the focus moved with Tab, the tips, and the top pane built on it.
local T = dofile("tests/helper.lua")
local Root = require("gui.Root")
local Element = require("gui.Element")
local Layout = require("gui.Layout")
local Widgets = require("gui.Widgets")

---An element which records its events, and handles the ones given.
---@param handled table<string, boolean>? The events it handles.
---@param layout GuiLayout?
local function recorder(handled, layout)
	local element = Element(layout) --[[@as table]]
	element.events = {}
	for _, name in ipairs({"onMousePressed", "onMouseReleased", "onClick", "onDoubleClick", "onWheel", "onKeyPressed", "onTextInput", "onSubmit", "onFocus", "onBlur", "onDrag"}) do
		element[name] = function(this, ...)
			table.insert(this.events, name)
			return handled and handled[name]
		end
	end
	return element
end

T.test("the elements are added, found by their IDs, and removed with their children, also again", function()
	local root = Root()
	local window = root:add(Element(), "window")
	local form = window:add(Element(), "form")
	local field = form:add(Element(), "start")
	assert(root:find("window/form/start") == field and root:find("window/x") == nil)
	assert(field:getRoot() == root)
	root.focus = field
	form:remove()
	assert(#window.children == 0 and form.parent == nil and root.focus == nil, "the focus on a removed element is forgotten")
	form:remove()
	assert(#window.children == 0, "removed again: nothing else is removed")
	assert(field:getRoot() == nil)
	window:add(Element(), "a")
	window:add(Element(), "b")
	window:clear()
	assert(#window.children == 0)
end)

T.test("the layout places an element by its edges and size, stretches it between two edges, or centers it, in whole pixels", function()
	local x, y, w, h = Layout.place({left = 1, top = 2, width = 3, height = 1}, 100, 50, 400, 300, 20)
	assert(x == 120 and y == 90 and w == 60 and h == 20)
	x, y, w, h = Layout.place({left = 1, right = 2, top = 0, bottom = 0}, 100, 50, 400, 300, 20)
	assert(x == 120 and w == 340 and y == 50 and h == 300, "stretched")
	x, y, w, h = Layout.place({right = 1, bottom = 1, width = 2, height = 2}, 0, 0, 400, 300, 20)
	assert(x == 340 and y == 240)
	x, y, w, h = Layout.place({width = 10, height = 5, center = true}, 0, 0, 400, 300, 20)
	assert(x == 100 and y == 100)
	x, y, w, h = Layout.place({}, 10, 10, 400, 300, 20)
	assert(x == 10 and y == 10 and w == 400 and h == 300, "the whole parent")
	x, y, w, h = Layout.place({left = 0.33, width = 1.33}, 0, 0, 400, 300, 15)
	assert(x == 5 and w == 20, "whole pixels")
end)

T.test("the scale follows the size of the window in steps, or the setting, and the layout follows the scale", function()
	assert(Root.getAutoScale(1600, 900) == 1 and Root.getAutoScale(1920, 1080) == 1.25 and Root.getAutoScale(3840, 2160) == 2.5)
	assert(Root.getAutoScale(2560, 900) == 1, "the smaller side")
	assert(Root.getAutoScale(800, 600) == 0.75, "not smaller than the smallest scale")
	local root = Root(1600, 900)
	local pane = root:add(Element({left = 0, top = 0, right = 14, height = 1}))
	root:updateLayout()
	assert(pane.w == 1320 and pane.h == 20)
	root:setSize(1920, 1080)
	root:updateLayout()
	assert(root.scale == 1.25 and root.unit == 25 and pane.h == 25 and pane.w == 1920 - 14 * 25)
	root:setScaleSetting(2)
	root:updateLayout()
	assert(root.scale == 2 and pane.h == 40)
	root:setScaleSetting("auto")
	assert(root.scale == 1.25)
end)

T.test("a stack places its children one after another, with the space between them", function()
	local root = Root()
	local stack = root:add(Widgets.Stack({left = 1, top = 1, width = 20, height = 1}, "horizontal", 0.5))
	local a = stack:add(Element({width = 4}))
	local hidden = stack:add(Element({width = 3}))
	hidden.visible = false
	local b = stack:add(Element({width = 2, height = 0.5}))
	root:updateLayout()
	assert(a.x == 20 and a.w == 80 and a.h == 20)
	assert(b.x == 20 + 80 + 10 and b.w == 40 and b.h == 10, "the hidden one is skipped")
	local column = root:add(Widgets.Stack({left = 0, top = 5, width = 10, height = 10}))
	local c = column:add(Element({height = 2}))
	local d = column:add(Element())
	root:updateLayout()
	assert(c.y == 100 and c.h == 40 and c.w == 200 and d.y == 140 and d.h == 20)
end)

T.test("the mouse finds the topmost element, not within a transparent one, nor cut off by an element clipping it", function()
	local root = Root()
	local list = root:add(Element({left = 0, top = 0, width = 10, height = 5}))
	list.clip = true
	local entry = list:add(Element({left = 0, top = 4, width = 10, height = 2}))
	local over = root:add(Element({left = 5, top = 0, width = 2, height = 2}))
	root:updateLayout()
	assert(root:getElementAt(110, 10) == over, "the last one is on top")
	assert(root:getElementAt(10, 90) == entry)
	assert(root:getElementAt(10, 110) == nil, "the part of the entry cut off by the list")
	assert(root:getElementAt(500, 500) == nil and not root:isMouseIn(500, 500), "the root lets the mouse through")
	local stack = root:add(Widgets.Stack({left = 20, top = 0, width = 5, height = 5}))
	root:updateLayout()
	assert(root:getElementAt(410, 10) == nil, "a stack lets the mouse through")
	over.visible = false
	assert(root:getElementAt(110, 10) == list)
end)

T.test("the events go up the tree until one handles them: the wheel over an entry scrolls its list", function()
	local root = Root()
	local list = root:add(recorder({onWheel = true}, {left = 0, top = 0, width = 10, height = 10}))
	local entry = list:add(recorder(nil, {left = 0, top = 0, width = 10, height = 1}))
	root:updateLayout()
	assert(root:wheelmoved(10, 10, 0, 1))
	assert(entry.events[1] == "onWheel" and list.events[1] == "onWheel")
	assert(not root:wheelmoved(500, 500, 0, 1), "not over the interface")
	entry.enabled = false
	root:wheelmoved(10, 10, 0, -1)
	assert(#entry.events == 1 and #list.events == 2, "a disabled element is skipped")
end)

T.test("a click is a press and a release over the same element, and a second one soon after is a double click", function()
	local root = Root()
	local a = root:add(recorder({onDoubleClick = true}, {left = 0, top = 0, width = 2, height = 1}))
	local b = root:add(recorder(nil, {left = 5, top = 0, width = 2, height = 1}))
	root:updateLayout()
	root:mousepressed(5, 5, 1)
	root:mousereleased(5, 5, 1)
	assert(table.concat(a.events, ",") == "onMousePressed,onMouseReleased,onClick")
	root:update(0.1, 5, 5)
	root:mousepressed(5, 5, 1)
	root:mousereleased(5, 5, 1)
	assert(a.events[#a.events] == "onDoubleClick")
	root:update(0.1, 5, 5)
	root:mousepressed(5, 5, 1)
	root:mousereleased(5, 5, 1)
	assert(a.events[#a.events] == "onClick", "a third one is a click again")
	root:update(1, 5, 5)
	root:mousepressed(5, 5, 1)
	root:mousereleased(5, 5, 1)
	assert(a.events[#a.events] == "onClick", "too late for a double click")
	root:mousepressed(5, 5, 1)
	root:mousereleased(105, 5, 1)
	assert(a.events[#a.events] == "onMousePressed" and b.events[#b.events] == "onMouseReleased", "released elsewhere: no click")
	-- A double click not handled is a click.
	root:update(1, 105, 5)
	root:mousepressed(105, 5, 1)
	root:mousereleased(105, 5, 1)
	root:mousepressed(105, 5, 1)
	root:mousereleased(105, 5, 1)
	assert(b.events[#b.events] == "onClick" and b.events[#b.events - 1] == "onDoubleClick")
	-- Dragging goes to the element pressed.
	root:mousepressed(5, 5, 1)
	root:update(0.1, 50, 30)
	assert(a.events[#a.events] == "onDrag")
	root:mousereleased(50, 30, 1)
end)

T.test("Tab moves the focus to the next element in the order of the tree within its window, around, and Shift+Tab back", function()
	local root = Root()
	local window = root:add(Element({left = 0, top = 0, width = 20, height = 10}))
	window.focusScope = true
	local fields = {}
	for i = 1, 3 do
		local field = window:add(recorder(nil, {left = 0, top = i, width = 5, height = 1}))
		field.focusable = true
		fields[i] = field
	end
	local hidden = window:add(recorder(nil, {left = 0, top = 5, width = 5, height = 1}))
	hidden.focusable, hidden.visible = true, false
	local other = root:add(recorder(nil, {left = 30, top = 0, width = 5, height = 1}))
	other.focusable = true
	root:updateLayout()
	root:mousepressed(10, 30, 1)
	assert(root.focus == fields[1] and fields[1].events[1] == "onFocus", "clicked")
	root:keypressed("tab")
	assert(root.focus == fields[2] and fields[1].events[#fields[1].events] == "onBlur")
	root:keypressed("tab")
	root:keypressed("tab")
	assert(root.focus == fields[1], "around, without the hidden one and the one of another window")
	root:keypressed("tab", {shift = true})
	assert(root.focus == fields[3], "back")
	-- An element taking Tab, e.g. to complete a name.
	fields[3].onKeyPressed = function(_, key) return key == "tab" end
	root:keypressed("tab")
	assert(root.focus == fields[3])
	root:keypressed("return")
	assert(fields[3].events[#fields[3].events] == "onSubmit")
	assert(root:textinput("x") and fields[3].events[#fields[3].events] == "onTextInput")
	root:keypressed("escape")
	assert(root.focus == nil and not root:keypressed("a") and not root:textinput("a"), "nothing has the focus")
	root:mousepressed(10, 30, 1)
	root:mousepressed(500, 500, 1)
	assert(root.focus == nil, "a click elsewhere takes the focus away")
end)

T.test("the tip of the element under the mouse, or of its ancestor, is shown after a while", function()
	local root = Root()
	local button = root:add(Widgets.Button({left = 0, top = 0, width = 4, height = 1}, "Zapisz"))
	button.tip = "Zapisuje."
	root:update(0, 10, 10)
	assert(root:getTip() == nil)
	root:update(0.6, 10, 10)
	assert(root:getTip() == "Zapisuje.")
	root:update(0.1, 500, 500)
	assert(root:getTip() == nil)
end)

T.test("a button calls its action when clicked, and a cut label shows its whole text as its tip", function()
	local root = Root()
	local clicked = 0
	local button = root:add(Widgets.Button({left = 0, top = 0, width = 4, height = 1}, "Zapisz", function() clicked = clicked + 1 end))
	local label = root:add(Widgets.Label({left = 5, top = 0, width = 1, height = 1}, "Projekt: lk2dev"))
	root:updateLayout()
	root:mousepressed(5, 5, 1)
	root:mousereleased(5, 5, 1)
	assert(clicked == 1)
	button.enabled = false
	root:mousepressed(5, 5, 1)
	root:mousereleased(5, 5, 1)
	assert(clicked == 1, "disabled")
	-- A font of 1 pixel a byte.
	root.fonts[12] = {getWidth = function(_, text) return #text end, getHeight = function() return 10 end}
	T.printed = {}
	root:draw()
	assert(label.tip == "Projekt: lk2dev" and not label.transparent, "cut: its tip, and it takes the mouse")
	local text = T.printed[#T.printed].text
	assert(text:find("…$") and #text <= 20 - 10, text)
end)

T.test("the top pane is stretched up to the right pane at the scale of the window, and its buttons do what they did", function()
	local UI = require("UI")
	local shown = {}
	local ui = UI()
	ui.showTrains = function() table.insert(shown, "trains") end
	ui.showTimetables = function() table.insert(shown, "timetables") end
	local previous = _Project
	_Project = {getSavePath = function() return "projects/lk2dev.json" end, isUnsaved = function() return true end}
	local UITopPane = require("UITopPane")
	ui.topPane = UITopPane(ui)
	ui.root:updateLayout()
	local pane = assert(ui.root:find("panes/top"))
	assert(pane.x == 0 and pane.w == 1600 - 280 and pane.h == 20)
	local project = ui.root:find("panes/top/project") --[[@as GuiLabel]]
	assert(project.text == "Projekt: projects/lk2dev.json *")
	local trains = assert(ui.root:find("panes/top/buttons/trains"))
	ui.root:mousepressed(trains.x + 2, trains.y + 2, 1)
	ui.root:mousereleased(trains.x + 2, trains.y + 2, 1)
	local timetables = assert(ui.root:find("panes/top/buttons/timetables"))
	ui.root:mousepressed(timetables.x + 2, 2, 1)
	ui.root:mousereleased(timetables.x + 2, 2, 1)
	assert(table.concat(shown, ",") == "trains,timetables", table.concat(shown, ","))
	_MouseX, _MouseY = trains.x + 2, 2
	assert(ui:isMouseInUI(), "the schematic does not take the mouse over the pane")
	ui:resize(1920, 1080)
	ui.root:updateLayout()
	assert(pane.h == 25 and pane.w == 1920 - 14 * 25, "up to the right pane, which grows with the scale too")
	assert(trains.w == 4 * 25 - 2, "with the spacing of the panes")
	_MouseX, _MouseY = 0, 0
	_Project = previous
end)

T.finish()
