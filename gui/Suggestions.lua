local Element = require("gui.Element")
local Widgets = require("gui.Widgets")

---A list of suggestions shown under a text field (see `GuiTextInput.suggest`), over everything else: the arrows move the suggestion selected,
---Enter or a click puts it in the field, and Escape closes the list. Pressing it does not take the focus from the field. It is drawn
---with the slice `list`, and its rows with `list_entry` and `list_entry_selected`.
---@class GuiSuggestions : GuiElement
---@overload fun(input: GuiTextInput): GuiSuggestions
local Suggestions = Element:derive("GuiSuggestions")

---The most suggestions shown at a time.
Suggestions.MAX_ROWS = 8

---Creates the list, hidden.
---@param input GuiTextInput The field.
function Suggestions:new(input)
	Element.new(self)
	self.input = input
	self.visible = false
	self.keepsFocus = true
	---The suggestions.
	---@type string[]
	self.items = {}
	---The place of the suggestion selected.
	self.index = 1
	---The first suggestion shown, when there are more than `MAX_ROWS`.
	self.first = 1
end

---Shows the given suggestions under the field, the first one selected, or hides the list if there are none.
---@param items string[] The suggestions.
function Suggestions:setItems(items)
	self.items = items
	self.index, self.first = 1, 1
	self.visible = #items > 0
	self:place()
end

---Places the list under its field, as wide as the field or its longest suggestion.
function Suggestions:place()
	local root = self.input:getRoot()
	if not root or not self.visible then
		return
	end
	local font = root:getFont()
	local width = self.input.w
	for i, item in ipairs(self.items) do
		width = math.max(width, font:getWidth(item) + math.floor(root.unit / 2))
	end
	local rows = math.min(#self.items, Suggestions.MAX_ROWS)
	local unit = root.unit
	local layout = {left = self.input.x / unit, top = (self.input.y + self.input.h) / unit, width = width / unit, height = rows}
	local old = self.layout
	-- Only when it has moved, as it is placed each time the field is drawn.
	if old.left ~= layout.left or old.top ~= layout.top or old.width ~= layout.width or old.height ~= layout.height then
		self:setLayout(layout)
	end
end

---Moves the selection by the given number of suggestions, keeping it shown.
---@param step integer
function Suggestions:move(step)
	if #self.items == 0 then
		return
	end
	self.index = math.max(1, math.min(self.index + step, #self.items))
	if self.index < self.first then
		self.first = self.index
	elseif self.index >= self.first + Suggestions.MAX_ROWS then
		self.first = self.index - Suggestions.MAX_ROWS + 1
	end
end

---Returns the suggestion selected, if any.
---@return string?
function Suggestions:getSelected()
	return self.visible and self.items[self.index] or nil
end

---Hides the list.
function Suggestions:close()
	self.visible = false
end

---Returns the place of the suggestion at the given point, or `nil`.
---@param y number
---@return integer?
function Suggestions:getIndexAt(y)
	local root = self:getRoot()
	if not root then
		return nil
	end
	local index = self.first + math.floor((y - self.y) / root.unit)
	return self.items[index] and index or nil
end

---@param x number
---@param y number
function Suggestions:onMousePressed(x, y)
	return true
end

---@param x number
---@param y number
function Suggestions:onClick(x, y)
	local index = self:getIndexAt(y)
	if index then
		self.index = index
		self.input:acceptSuggestion()
	end
	return true
end

---@param dx number
---@param dy number
function Suggestions:onWheel(dx, dy)
	self.first = math.max(1, math.min(self.first - dy, #self.items - Suggestions.MAX_ROWS + 1))
	return true
end

---@param root GuiRoot
function Suggestions:draw(root)
	local pixelScale = root:getPixelScale()
	root.theme:drawSlice({"list"}, self.x, self.y, self.w, self.h, pixelScale)
	local hovered = root.hovered == self and self:getIndexAt(root.mouseY) or nil
	for row = 0, Suggestions.MAX_ROWS - 1 do
		local index = self.first + row
		local item = self.items[index]
		if not item then
			break
		end
		local y = self.y + row * root.unit
		local names = index == self.index and {"list_entry_selected", "list_entry"} or (index == hovered and {"list_entry_hover", "list_entry"} or {"list_entry"})
		root.theme:drawSlice(names, self.x, y, self.w, root.unit, pixelScale)
		love.graphics.setColor(root.theme:getColor("text"))
		Widgets.drawText(root, item, self.x, y, self.w, root.unit, "left")
	end
end

return Suggestions
