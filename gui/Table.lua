local Element = require("gui.Element")
local Widgets = require("gui.Widgets")
local List = require("gui.List")
local ScrollBox = require("gui.ScrollBox")

---A column of a table: its title, its width in units, or none for the columns which share the rest equally, and whether the table can be sorted by it
---(by default it can).
---@alias GuiTableColumn {title: string, width: number?, sortable: boolean?}

---A table: the titles of its columns above a list of its rows, each title on its own slice `header`, with the icon `sort_ascending`
---or `sort_descending` at the column the rows are sorted by (see `GuiList`), each item with its cells. A cell too long
---for its column is cut with `…`, and the whole row shown as its tip. A click on the title of a column sorts the rows by it, and another one
---the other way: the rows of each group (the rows after a header, see `GuiListItem`) are sorted among themselves, the numbers in the texts
---as numbers (see `Table.compareCells()`).
---@class GuiTable : GuiElement
---@overload fun(layout: GuiLayout?, columns: GuiTableColumn[], onSelect: fun(item: GuiListItem?)?, onActivate: fun(item: GuiListItem)?): GuiTable
local Table = Element:derive("GuiTable")

---The title of a column, see `GuiTable`.
---@class GuiTableTitle : GuiElement
---@overload fun(table: GuiTable, index: integer): GuiTableTitle
local Title = Element:derive("GuiTableTitle")

---Creates the title of a column.
---@param owner GuiTable The table.
---@param index integer The column.
function Title:new(owner, index)
	Element.new(self)
	self.owner = owner
	self.index = index
	self.tip = owner.columns[index].sortable ~= false and "Kliknij, aby posortować." or nil
end

function Title:onMousePressed()
	return true
end

function Title:onClick()
	self.owner:sortBy(self.index)
	return true
end

---Returns the names of the icons of the arrow of the sorting, the one wanted first: `sort_descending` or `sort_ascending`, and then the arrows
---of the scroll bar.
---@param descending boolean Whether the rows are sorted the other way.
---@return string[]
function Title.getArrowNames(descending)
	return descending and {"sort_descending", "arrow_down"} or {"sort_ascending", "arrow_up"}
end

---@param root GuiRoot
function Title:draw(root)
	root.theme:drawSlice({"header"}, self.x, self.y, self.w, self.h, root:getPixelScale())
	local column = self.owner.columns[self.index]
	local text = column.title
	local arrow = nil
	if self.owner.sortColumn == self.index then
		for i, name in ipairs(Title.getArrowNames(self.owner.sortDescending)) do
			arrow = arrow or root.theme:getIcon(name)
		end
		if not arrow then
			text = text .. (self.owner.sortDescending and " ▼" or " ▲")
		end
	end
	local width = self.w
	if arrow then
		-- The arrow at the right edge, made smaller only if it does not fit in the title with a small inset, as the icons of the buttons.
		local margin = math.floor(root.unit / 4)
		local pixelScale = root:getPixelScale()
		local scale = math.min(pixelScale, (self.h - pixelScale * 2) / arrow:getHeight())
		local aw, ah = arrow:getWidth() * scale, arrow:getHeight() * scale
		love.graphics.setColor(1, 1, 1)
		love.graphics.draw(arrow, math.floor(self.x + self.w - margin - aw + 0.5), math.floor(self.y + (self.h - ah) / 2 + 0.5), 0, scale, scale)
		width = self.w - margin - aw
	end
	love.graphics.setColor(root.theme:getColor("text"))
	Widgets.drawText(root, text, self.x, self.y, width, self.h, "left")
end


---Creates a table.
---@param layout GuiLayout? Where it is placed.
---@param columns GuiTableColumn[] The columns.
---@param onSelect fun(item: GuiListItem?)? Called when a row is selected by the user.
---@param onActivate fun(item: GuiListItem)? Called when a row is activated: by a double click or Enter.
function Table:new(layout, columns, onSelect, onActivate)
	Element.new(self, layout)
	self.transparent = true
	-- The titles above the rows, touching them.
	self.childMargin = 0
	---The column the rows are sorted by, if any, and whether the other way.
	---@type integer?
	self.sortColumn = nil
	self.sortDescending = false
	---The items as given, before sorting.
	---@type GuiListItem[]
	self.givenItems = {}
	---The spans of the columns, in pixels from the left of a row, found by the layout.
	---@type {x: number, w: number}[]
	self.spans = {}
	-- The titles each draw their own part of the header.
	self.header = self:add(Element({left = 0, top = 0, right = 0, height = 1}), "header")
	self.list = self:add(List({left = 0, top = 1, right = 0, bottom = 0}, onSelect, onActivate), "list")
	self.list.spansFunction = function() return self.spans end
	self:setColumns(columns)
end

---Sets the columns. The rows are removed, as their cells are the ones of the columns before, and are not sorted any more.
---@param columns GuiTableColumn[] The columns.
function Table:setColumns(columns)
	self.columns = columns
	self.sortColumn, self.sortDescending = nil, false
	self.header:clear()
	---The titles of the columns.
	---@type GuiTableTitle[]
	self.titles = {}
	for i = 1, #columns do
		self.titles[i] = self.header:add(Title(self, i), "title" .. i)
	end
	self:setItems({})
end

---Returns the spans of the given columns in a row of the given width, in pixels: the fixed ones of their widths, and the ones without a width
---sharing the rest equally.
---@param columns GuiTableColumn[] The columns.
---@param width number The width of a row, in pixels.
---@param unit number The size of a unit, in pixels.
---@return {x: number, w: number}[]
function Table.getSpans(columns, width, unit)
	local rest, sharing = width, 0
	for i, column in ipairs(columns) do
		if column.width then
			rest = rest - math.floor(column.width * unit + 0.5)
		else
			sharing = sharing + 1
		end
	end
	local spans, x = {}, 0
	for i, column in ipairs(columns) do
		local w
		if column.width then
			w = math.floor(column.width * unit + 0.5)
		else
			-- Rounded one after another, so that the last one ends where the rest does.
			w = math.floor(rest / sharing + 0.5)
			rest, sharing = rest - w, sharing - 1
			w = math.max(w, unit)
		end
		spans[i] = {x = x, w = w}
		x = x + w
	end
	return spans
end

---@param unit number
function Table:layoutChildren(unit)
	-- The width of the rows: the scroll bar is always left out, so that the titles stay above their columns whether it is shown or not.
	self.spans = Table.getSpans(self.columns, self.w - math.floor(ScrollBox.BAR_WIDTH * unit + 0.5), unit)
	for i, title in ipairs(self.titles) do
		title.layout = {left = self.spans[i].x / unit, width = self.spans[i].w / unit, top = 0, bottom = 0}
	end
	-- The title of the last column reaches the right end of the table, over the scroll bar too.
	local last = self.titles[#self.titles]
	if last then
		last.layout = {left = self.spans[#self.spans].x / unit, right = 0, top = 0, bottom = 0}
	end
	Element.layoutChildren(self, unit)
end

---Sets the rows, sorted as the table is sorted.
---@param items GuiListItem[] The rows.
function Table:setItems(items)
	self.givenItems = items
	self.list:setItems(Table.sortItems(items, self.sortColumn, self.sortDescending))
end

---Returns whether the two given rows are shown the same, and select the same.
---@param a GuiListItem
---@param b GuiListItem
---@return boolean
local function isSameItem(a, b)
	local function join(values)
		return values and table.concat(values, "\t") or nil
	end
	if a.cells then
		for i = 1, #a.cells do
			if join(a.cellColors and a.cellColors[i]) ~= join(b.cellColors and b.cellColors[i]) then
				return false
			end
		end
	end
	return a.id == b.id and a.text == b.text and a.tip == b.tip and a.header == b.header and a.value == b.value
		and join(a.cells) == join(b.cells) and join(a.color) == join(b.color)
end

---Sets the rows as `:setItems()`, only if any of them differs from the ones set before, e.g. in its color.
---@param items GuiListItem[] The rows.
function Table:updateItems(items)
	local same = #items == #self.givenItems
	for i, item in ipairs(items) do
		same = same and isSameItem(item, self.givenItems[i])
	end
	if not same then
		self:setItems(items)
	end
end

---Sorts the rows by the given column, or the other way if they are already sorted by it.
---@param index integer The column.
function Table:sortBy(index)
	if self.columns[index].sortable == false then
		return
	end
	if self.sortColumn == index then
		self.sortDescending = not self.sortDescending
	else
		self.sortColumn, self.sortDescending = index, false
	end
	self:setItems(self.givenItems)
end

---Returns whether the first cell comes before the second one, or `nil` if they are equal: piece by piece, the numbers in the texts as numbers,
---before the other pieces, which are compared without the case. So `R9` comes before `R10`, and `9:59` before `10:05`.
---@param a string
---@param b string
---@return boolean?
function Table.compareCells(a, b)
	local function pieces(text)
		local list = {}
		for digits, other in text:lower():gmatch("(%d*)(%D*)") do
			if digits ~= "" then
				table.insert(list, tonumber(digits))
			end
			if other ~= "" then
				table.insert(list, other)
			end
		end
		return list
	end
	local pa, pb = pieces(a), pieces(b)
	for i = 1, math.max(#pa, #pb) do
		local x, y = pa[i], pb[i]
		if x == nil or y == nil then
			return x == nil
		elseif type(x) ~= type(y) then
			return type(x) == "number"
		elseif x ~= y then
			return x < y
		end
	end
	return nil
end

---Returns the given rows sorted by the given column: the rows of each group among themselves, the headers staying where they are.
---Equal rows keep their order.
---@param items GuiListItem[] The rows.
---@param column integer? The column, or `nil` for the order given.
---@param descending boolean Whether the other way.
---@return GuiListItem[]
function Table.sortItems(items, column, descending)
	if not column then
		return items
	end
	local result, group = {}, {}
	local function flush()
		local indexed = {}
		for i, item in ipairs(group) do
			indexed[i] = {item = item, index = i}
		end
		table.sort(indexed, function(a, b)
			local before = Table.compareCells(tostring(a.item.cells and a.item.cells[column] or ""), tostring(b.item.cells and b.item.cells[column] or ""))
			if before == nil then
				return a.index < b.index
			end
			if descending then
				return not before
			end
			return before
		end)
		for i, entry in ipairs(indexed) do
			table.insert(result, entry.item)
		end
		group = {}
	end
	for i, item in ipairs(items) do
		if item.header then
			flush()
			table.insert(result, item)
		else
			table.insert(group, item)
		end
	end
	flush()
	return result
end

return Table
