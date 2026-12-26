local Element = require("gui.Element")
local ScrollBox = require("gui.ScrollBox")
local Widgets = require("gui.Widgets")

---An item of a list: its ID, its text, or its cells in the columns of a table (see `GuiTable`), the color of its text (the one of the theme
---by default) and the ones of its cells, by their columns, which are of another color, its tip, and whether it is a header, e.g. of a group of the rows of a table, drawn across the whole width with the slice
---`header`, which cannot be selected.
---The value is anything the owner of the list keeps with the item, e.g. the train of a row.
---@alias GuiListItem {id: string, text: string?, cells: string[]?, color: number[]?, cellColors: table<integer, number[]>?, tip: string?, header: boolean?, value: any?}

---A list of items, one in a row, scrolled up and down (see `GuiScrollBox`): an item is selected by a click, or by the arrows, Page Up,
---Page Down, Home and End while the list has the focus, and activated by a double click or Enter. The rows are drawn with the slices
---`list_entry`, `list_entry_hover` and `list_entry_selected`. A list may let several items be selected (`multiple`): Ctrl with a click adds one
---or takes it away, Shift with a click or with the arrows and the like selects all from the last one selected without it, and Ctrl+A all of them.
---@class GuiList : GuiScrollBox
---@overload fun(layout: GuiLayout?, onSelect: fun(item: GuiListItem?)?, onActivate: fun(item: GuiListItem)?): GuiList
local List = ScrollBox:derive("GuiList")

---A row of a list, see `GuiList`.
---@class GuiListRow : GuiElement
---@overload fun(list: GuiList, item: GuiListItem): GuiListRow
local Row = Element:derive("GuiListRow")
List.Row = Row

---Creates a row.
---@param list GuiList The list.
---@param item GuiListItem The item.
function Row:new(list, item)
	Element.new(self, {height = 1})
	self.list = list
	self.item = item
	self.hovered = false
	self.tip = item.tip
end

function Row:onMouseEnter()
	self.hovered = true
end

function Row:onMouseLeave()
	self.hovered = false
end

function Row:onMousePressed()
	return true
end

function Row:onClick()
	if not self.item.header then
		-- Exactly `true`, as any other value does not tell that a key is pressed.
		self.list:pick(self.item.id, _Utils.isCtrlPressed() == true, _Utils.isShiftPressed() == true)
	end
	return true
end

function Row:onDoubleClick()
	if not self.item.header then
		self.list:select(self.item.id)
		self.list:activate()
	end
	return true
end

---@param root GuiRoot
function Row:draw(root)
	local item = self.item
	local names
	if item.header then
		names = {"header"}
	elseif self.list:isSelected(item.id) then
		names = {"list_entry_selected", "list_entry"}
	elseif self.hovered then
		names = {"list_entry_hover", "list_entry"}
	else
		names = {"list_entry"}
	end
	root.theme:drawSlice(names, self.x, self.y, self.w, self.h, root:getPixelScale())
	local color = item.color or root.theme:getColor("text")
	love.graphics.setColor(color)
	local anyCut = false
	local spans = not item.header and item.cells and self.list:getSpans(self.w) or nil
	if spans then
		for i, cell in ipairs(item.cells) do
			local span = spans[i]
			if span then
				love.graphics.setColor(item.cellColors and item.cellColors[i] or color)
				anyCut = Widgets.drawText(root, cell, self.x + span.x, self.y, span.w, self.h, "left") or anyCut
			end
		end
	else
		anyCut = Widgets.drawText(root, item.text or table.concat(item.cells or {}, " | "), self.x, self.y, self.w, self.h, "left")
	end
	-- The whole text of a row which has been cut, unless it has a tip of its own.
	self.tip = item.tip or (anyCut and List.getFullText(item)) or nil
end

---Returns the whole text of the given item: its text, or its cells given, separated by `|`.
---@param item GuiListItem The item.
---@return string
function List.getFullText(item)
	if item.text then
		return item.text
	end
	local given = {}
	if item.cells then
		for i, cell in ipairs(item.cells) do
			if cell ~= "" then
				table.insert(given, cell)
			end
		end
	end
	return table.concat(given, " | ")
end

---Creates a list.
---@param layout GuiLayout? Where it is placed.
---@param onSelect fun(item: GuiListItem?)? Called when an item is selected by the user.
---@param onActivate fun(item: GuiListItem)? Called when an item is activated: by a double click or Enter.
function List:new(layout, onSelect, onActivate)
	ScrollBox.new(self, layout)
	self.focusable = true
	self.style = "list"
	-- The rows touching one another.
	self.childMargin = 0
	self.selectAction = onSelect
	self.activateAction = onActivate
	---The items, in their order.
	---@type GuiListItem[]
	self.items = {}
	---The ID of the item selected, if any.
	---@type string?
	self.selected = nil
	---Whether several items can be selected, see `:getSelectedItems()`. `selected` is then the one selected last.
	self.multiple = false
	---The IDs of the items selected, as the keys of a table, if several can be.
	---@type table<string, true>
	self.chosen = {}
	---The ID of the item from which Shift selects.
	---@type string?
	self.anchor = nil
	---The rows, one under another.
	self.rows = self:add(Widgets.Stack({left = 0, top = 0, right = 0}), "rows")
	---Returns where the cells of the rows are, in pixels from the left of a row of the given width; set by a table.
	---@type (fun(width: number): {x: number, w: number}[])?
	self.spansFunction = nil
end

---Returns where the cells of a row of the given width are, see `spansFunction`, or `nil` for the whole text across the row.
---@param width number The width of the row, in pixels.
---@return {x: number, w: number}[]?
function List:getSpans(width)
	return self.spansFunction and self.spansFunction(width)
end

---Sets the items. The item selected stays selected if it is still there, and otherwise nothing is. The row of an item which has been there
---before stays, so that the mouse pressed on it, e.g. while the text of a field is submitted as it loses the focus, still clicks it.
---@param items GuiListItem[] The items.
function List:setItems(items)
	self.items = items
	local old = {}
	for i, row in ipairs(self.rows.children) do
		local item = (row --[[@as GuiListRow]]).item
		if item then
			old[item.id] = row
		end
	end
	local rows, found = {}, false
	local chosen = {}
	for i, item in ipairs(items) do
		local row = old[item.id] --[[@as GuiListRow?]]
		if row then
			old[item.id] = nil
			row.item, row.tip = item, item.tip
		else
			row = Row(self, item)
			row.parent, row.id = self.rows, item.id
		end
		rows[i] = row
		found = found or (item.id == self.selected and not item.header)
		chosen[item.id] = not item.header and self.chosen[item.id] or nil
	end
	for id, row in pairs(old) do
		row:remove()
	end
	self.rows.children = rows
	self.rows:invalidate()
	self.chosen = chosen
	if not found then
		self.selected = nil
	end
end

---Returns the item of the given ID, and its place, or `nil` if there is none.
---@param id string? The ID.
---@return GuiListItem?, integer?
function List:getItem(id)
	for i, item in ipairs(self.items) do
		if item.id == id then
			return item, i
		end
	end
	return nil
end

---Returns the item selected, if any.
---@return GuiListItem?
function List:getSelectedItem()
	return (self:getItem(self.selected))
end

---Returns whether the item of the given ID is selected.
---@param id string The ID.
---@return boolean
function List:isSelected(id)
	if self.multiple then
		return self.chosen[id] == true
	end
	return self.selected == id
end

---Returns the items selected, in the order of the list.
---@return GuiListItem[]
function List:getSelectedItems()
	local items = {}
	for i, item in ipairs(self.items) do
		if self:isSelected(item.id) then
			table.insert(items, item)
		end
	end
	return items
end

---Selects the items of the given IDs instead of the ones selected, without calling `onSelect`, e.g. the rows just added.
---@param ids string[] The IDs.
function List:setSelection(ids)
	self.chosen = {}
	for i, id in ipairs(ids) do
		self.chosen[id] = true
	end
	self.selected, self.anchor = ids[#ids], ids[1]
	self:showSelected()
end

---Selects the item of the given ID as a click with the given keys does, see the description of the class.
---@param id string The ID.
---@param toggle boolean Whether it is added to the ones selected, or taken away from them.
---@param range boolean Whether all the items from the anchor to it are selected.
function List:pick(id, toggle, range)
	local _, from = self:getItem(self.anchor)
	local _, to = self:getItem(id)
	if not self.multiple or not to or not (toggle or (range and from)) then
		self:select(id)
		return
	end
	if range and from then
		if not toggle then
			self.chosen = {}
		end
		for i = math.min(from, to), math.max(from, to) do
			if not self.items[i].header then
				self.chosen[self.items[i].id] = true
			end
		end
	else
		self.chosen[id] = not self.chosen[id] or nil
		self.anchor = id
	end
	self.selected = id
	self:showSelected()
	if self.selectAction then
		self.selectAction(self:getSelectedItem())
	end
end

---Scrolls the item selected last into view.
function List:showSelected()
	local root = self:getRoot()
	local row = self.selected and self.rows:find(self.selected)
	if root and row then
		root:updateLayout()
		self:scrollIntoView(row)
	end
end

---Scrolls so that the item of the given ID is at the top, or as near to it as it can be.
---@param id string The ID.
function List:scrollToItem(id)
	local root = self:getRoot()
	local row = self.rows:find(id)
	if root and row then
		root:updateLayout()
		local _, y = self:getInner()
		self:setScroll(self.scroll + row.y - y)
	end
end

---Selects the item of the given ID, as the user does: it is scrolled into view, and `onSelect` is called.
---@param id string? The ID, or `nil` for none.
function List:select(id)
	self.selected, self.anchor = id, id
	self.chosen = id and {[id] = true} or {}
	self:showSelected()
	if self.selectAction then
		self.selectAction(self:getSelectedItem())
	end
end

---Activates the item selected, as a double click or Enter does.
function List:activate()
	local item = self:getSelectedItem()
	if item and self.activateAction then
		self.activateAction(item)
	end
end

---Returns how many rows the list shows at a time.
---@return integer
function List:getPageSize()
	local root = self:getRoot()
	return math.max(math.floor(self.h / (root and root.unit or 20)) - 1, 1)
end

---Selects the item which can be selected nearest to the given place, going the given way, or the last one going that way.
---@param index integer The place.
---@param step integer 1 going down, -1 going up.
---@param range boolean? Whether all the items from the anchor to it are selected, if several can be.
function List:selectNear(index, step, range)
	index = math.max(1, math.min(index, #self.items))
	local last = nil
	local i = index
	while i >= 1 and i <= #self.items do
		if not self.items[i].header then
			self:pick(self.items[i].id, false, range == true)
			return
		end
		i = i + step
	end
	-- Only headers that way: the nearest one the other way.
	i = index
	while i >= 1 and i <= #self.items do
		if not self.items[i].header then
			last = self.items[i]
			break
		end
		i = i - step
	end
	if last then
		self:pick(last.id, false, range == true)
	end
end

---@param key string
---@param modifiers {shift: boolean?, ctrl: boolean?}?
function List:onKeyPressed(key, modifiers)
	if #self.items == 0 then
		return nil
	end
	local shift = modifiers and modifiers.shift
	if self.multiple and modifiers and modifiers.ctrl then
		if key == "a" then
			local ids = {}
			for i, item in ipairs(self.items) do
				if not item.header then
					table.insert(ids, item.id)
				end
			end
			self:setSelection(ids)
			if self.selectAction then
				self.selectAction(self:getSelectedItem())
			end
			return true
		end
		-- The other ones are left for the owner of the list, e.g. to move the rows selected.
		return nil
	end
	local _, index = self:getItem(self.selected)
	if key == "down" then
		self:selectNear(index and index + 1 or 1, 1, shift)
	elseif key == "up" then
		self:selectNear(index and index - 1 or #self.items, -1, shift)
	elseif key == "pagedown" then
		self:selectNear((index or 0) + self:getPageSize(), 1, shift)
	elseif key == "pageup" then
		self:selectNear((index or 1) - self:getPageSize(), -1, shift)
	elseif key == "home" then
		self:selectNear(1, 1, shift)
	elseif key == "end" then
		self:selectNear(#self.items, -1, shift)
	elseif key == "return" or key == "kpenter" then
		self:activate()
	else
		return nil
	end
	return true
end

---While the list has the focus, the slice `list_focus` is drawn over its rows, e.g. a frame; without it, a frame of the color `focus`.
---@param root GuiRoot
function List:drawOver(root)
	if root.focus ~= self then
		return
	end
	if root.theme:getSlice({"list_focus"}) then
		root.theme:drawSlice({"list_focus"}, self.x, self.y, self.w, self.h, root:getPixelScale())
	else
		love.graphics.setColor(root.theme:getColor("focus"))
		love.graphics.rectangle("line", self.x + 0.5, self.y + 0.5, self.w - 1, self.h - 1)
	end
end

return List
