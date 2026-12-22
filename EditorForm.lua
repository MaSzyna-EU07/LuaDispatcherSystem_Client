local Element = require("gui.Element")
local Widgets = require("gui.Widgets")

---What the forms of the tabs of the editor of the timetables (see `UITimetableEditor`, `UICirculationsTab`, `UIShuntingTab`) have in common:
---the titles above their rows, the buttons at the end of each row, and a field whose text has been refused.
local EditorForm = {}

---The color of the problems, and of the rows with a problem.
EditorForm.PROBLEM_COLOR = {1, 0.4, 0.4}

---Adds the titles of the given columns to the given form: they touch one another, each on its own part of the header. A column without a width
---takes the rest of it.
---@param form GuiElement The form.
---@param top number The row of the titles, in units.
---@param columns {title: string, width: number?, tip: string?}[] The columns.
---@param fillLast boolean? Whether the last column goes on to the right end, whatever its width, e.g. over the buttons of the rows.
---@return number[] #The left edge of each column, and the right one of the last column, in units.
function EditorForm.addTitles(form, top, columns, fillLast)
	local titles = form:add(Element({left = 0, top = top, right = 0, height = 1}), "titles")
	titles.childMargin, titles.transparent = 0, true
	local x = 0
	local columnX = {}
	for i, column in ipairs(columns) do
		columnX[i] = x
		local toEnd = not column.width or (fillLast and i == #columns)
		local title = titles:add(Widgets.Panel(toEnd and {left = x, top = 0, bottom = 0, right = 0} or {left = x, top = 0, bottom = 0, width = column.width}, "header"))
		title:add(Widgets.Label({}, column.title))
		title.tip = column.tip
		x = x + (column.width or 0)
	end
	columnX[#columns + 1] = x
	return columnX
end

---Adds the buttons changing the order of the rows and the like to the given row, one after another: `b1`, `b2`...
---@param row GuiElement The row.
---@param x number The left edge of the first one, in units.
---@param definitions {icon: string, text: string, tip: string, action: fun(): any}[] The buttons: their icons, the texts shown without them,
---their tips, and what they do, returning whether anything has changed.
---@param onChanged fun(result: any) Called after an action which has changed anything, with what it has returned.
function EditorForm.addRowButtons(row, x, definitions, onChanged)
	for i, definition in ipairs(definitions) do
		local button = row:add(Widgets.Button({left = x + i - 1, top = 0, width = 1, height = 1}, "", function()
			local result = definition.action()
			if result then
				onChanged(result)
			end
		end, definition.icon), "b" .. i)
		button.fallbackText, button.tip = definition.text, definition.tip
	end
end

---Tells why the text entered in the given field, e.g. a new name, has been refused, and shows the one it had before.
---@param form GuiElement The form.
---@param id string The ID of the field.
---@param text string The text it had.
---@param problem string Why.
function EditorForm.refuse(form, id, text, problem)
	_Notifications:post(problem, NotificationColor.RED)
	local field = form:find(id) --[[@as GuiTextInput?]]
	if field then
		field:setText(text)
	end
end

return EditorForm
