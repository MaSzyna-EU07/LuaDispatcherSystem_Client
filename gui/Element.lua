local Class = require("lua.core.class")
local Layout = require("gui.Layout")

---An element of the interface: a node of the tree whose root is `GuiRoot`, placed in its parent by its layout (see `GuiLayout`).
---It draws itself and then its children, cut to its rectangle if it clips them, and takes the events of the mouse and the keyboard
---(the `on...` functions): an event not handled by an element, i.e. its function not returning `true`, goes on to its parent.
---@class GuiElement : Class
---@overload fun(layout: GuiLayout?): GuiElement
---@field scrollIntoView (fun(self: GuiElement, element: GuiElement))? Scrolls the given descendant into view, for a container which scrolls.
---@field getContentHeight (fun(self: GuiElement, unit: number): number)? The height of the content, for an element whose height follows from it.
local Element = Class:derive("GuiElement")

---Creates an element.
---@param layout GuiLayout? Where it is placed in its parent.
function Element:new(layout)
	---Where this element is placed in its parent.
	---@type GuiLayout
	self.layout = layout or {}
	---The parent, or `nil` if this element is not in a tree.
	---@type GuiElement?
	self.parent = nil
	---The children, in the order they are drawn: the last one on top.
	---@type GuiElement[]
	self.children = {}
	---The ID of this element among the children of its parent, if any, see `:find()`.
	---@type string?
	self.id = nil
	---The rectangle of this element on the screen, in pixels, found by the layout of the tree, see `GuiRoot:updateLayout()`.
	self.x, self.y, self.w, self.h = 0, 0, 0, 0
	---Whether this element and its children are shown.
	self.visible = true
	---Whether this element takes events. A disabled element is drawn as one, and its events go on to its parent.
	self.enabled = true
	---Whether this element takes the focus when clicked, and by Tab, see `GuiRoot:moveFocus()`.
	self.focusable = false
	---Whether Tab moves the focus only between the elements of this one, e.g. of a window.
	self.focusScope = false
	---Whether the children are drawn and clicked only within the rectangle of this element.
	self.clip = false
	---Whether the mouse goes through this element to the ones below it, e.g. for a container which only places its children.
	self.transparent = false
	---The text shown when the mouse stays over this element, see `GuiRoot`.
	---@type string?
	self.tip = nil
	---Whether this element is the root of its tree, see `GuiRoot`.
	self.isRoot = false
	---Whether this element comes on top of the other children of its parent when pressed, e.g. a window.
	self.raiseOnPress = false
	---How far this element is drawn beyond its rectangle on each side, in pixels, e.g. the background of a window.
	self.outset = 0
	---Whether pressing this element leaves the focus where it is, e.g. the list of the suggestions of a field.
	self.keepsFocus = false
	---How far within its rectangle its children are cut, on each side, in pixels, if it clips them, e.g. within the frame of a list.
	self.clipInset = 0
	---How far each child is moved in from where its layout places it, on each side, in pixels of the images (see `GuiTheme.getPixelScale()`),
	---so that neighboring children stand apart: e.g. 1 in the content of a window for 2 pixels between them. `nil` takes the one of the parent.
	---@type number?
	self.childMargin = nil
end

---Returns how far the children of this element are moved in on each side, in pixels on the screen, see `childMargin`.
---@return number
function Element:getChildMargin()
	local element = self
	while element do
		if element.childMargin ~= nil then
			local root = self:getRoot()
			return element.childMargin * (root and root:getPixelScale() or 1)
		end
		element = element.parent
	end
	return 0
end

---Moves the given child in by the margin of the children of this element, see `childMargin`, unless it is too small for it.
---@param child GuiElement The child, placed.
---@param margin number The margin, in pixels.
function Element.applyChildMargin(child, margin)
	if margin > 0 and child.w > margin * 2 and child.h > margin * 2 then
		child.x, child.y, child.w, child.h = child.x + margin, child.y + margin, child.w - margin * 2, child.h - margin * 2
	end
end

---Adds the given element as the last child of this one.
---@generic T : GuiElement
---@param child T The element.
---@param id string? Its ID among the children of this element, see `:find()`.
---@return T
function Element:add(child, id)
	local element = child --[[@as GuiElement]]
	if element.parent then
		element:remove()
	end
	element.parent = self
	element.id = id
	table.insert(self.children, element)
	self:invalidate()
	return child
end

---Removes this element with its children from its parent. Nothing happens if it is in no tree, so it can be removed again safely.
function Element:remove()
	local parent = self.parent
	if not parent then
		return
	end
	local root = self:getRoot()
	for i, child in ipairs(parent.children) do
		if child == self then
			table.remove(parent.children, i)
			break
		end
	end
	self.parent = nil
	if root and root.forget then
		root:forget(self)
	end
	parent:invalidate()
end

---Removes all children of this element.
function Element:clear()
	for i = #self.children, 1, -1 do
		self.children[i]:remove()
	end
end

---Returns the root of the tree of this element, or `nil` if it is in none.
---@return GuiRoot?
function Element:getRoot()
	local element = self
	local parent = element.parent
	while parent do
		element = parent
		parent = element.parent
	end
	if element.isRoot then
		return element --[[@as GuiRoot]]
	end
	return nil
end

---Tells the root that the layout of the tree has to be found again, e.g. after an element has been added or its layout changed.
function Element:invalidate()
	local root = self:getRoot()
	if root then
		root.layoutDirty = true
	end
end

---Returns the descendant of this element at the given path of IDs, e.g. `"form/start"`, or `nil` if there is none.
---@param path string The path.
---@return GuiElement?
function Element:find(path)
	local element = self
	for id in path:gmatch("[^/]+") do
		local found = nil
		for i, child in ipairs(element.children) do
			if child.id == id then
				found = child
				break
			end
		end
		if not found then
			return nil
		end
		element = found
	end
	return element
end

---Returns whether this element is shown: it and all its ancestors are visible.
---@return boolean
function Element:isShown()
	local element = self
	while element do
		if not element.visible then
			return false
		end
		element = element.parent
	end
	return true
end

---Returns whether this element takes events: it and all its ancestors are enabled.
---@return boolean
function Element:isEnabled()
	local element = self
	while element do
		if not element.enabled then
			return false
		end
		element = element.parent
	end
	return true
end

---Shows this element.
function Element:show()
	self.visible = true
end

---Hides this element. The root forgets it if the focus or the mouse is on it, see `GuiRoot:forget()`.
function Element:hide()
	self.visible = false
	local root = self:getRoot()
	if root then
		root:forget(self)
	end
end

---Sets where this element is placed in its parent.
---@param layout GuiLayout The layout.
function Element:setLayout(layout)
	self.layout = layout
	self:invalidate()
end

---Returns whether the given point, in pixels, is within this element.
---@param x number
---@param y number
---@return boolean
function Element:contains(x, y)
	return x >= self.x and x < self.x + self.w and y >= self.y and y < self.y + self.h
end

---Places the children of this element in its rectangle, by their layouts. Containers which place their children otherwise override it.
---@param unit number The size of a unit of the grid, in pixels.
function Element:layoutChildren(unit)
	local margin = self:getChildMargin()
	for i, child in ipairs(self.children) do
		child.x, child.y, child.w, child.h = Layout.place(child.layout, self.x, self.y, self.w, self.h, unit)
		Element.applyChildMargin(child, margin)
	end
end

---Draws this element itself, without its children. Nothing by default.
---@param root GuiRoot The root, with the scale, the font and the colors.
function Element:draw(root)
end

---Draws over the children of this element, after them, e.g. the frame of the focus of a list. Nothing by default.
---@param root GuiRoot The root.
function Element:drawOver(root)
end

-- The events. Each returns `true` if it has been handled, and otherwise it goes on to the parent. Nothing is handled by default.

---@param x number
---@param y number
---@param button integer
---@return boolean?
function Element:onMousePressed(x, y, button) end
---@param x number
---@param y number
---@param button integer
---@return boolean?
function Element:onMouseReleased(x, y, button) end
---A press and a release of the left button over the same element.
---@param x number
---@param y number
---@return boolean?
function Element:onClick(x, y) end
---The second click over the same element in a short time, see `GuiRoot.DOUBLE_CLICK_TIME`. If it is not handled, it is a click.
---@param x number
---@param y number
---@return boolean?
function Element:onDoubleClick(x, y) end
---@param dx number
---@param dy number Positive when the wheel is moved up.
---@return boolean?
function Element:onWheel(dx, dy) end
---The mouse moved with the left button held, after it has been pressed over this element.
---@param x number
---@param y number
---@param dx number
---@param dy number
---@return boolean?
function Element:onDrag(x, y, dx, dy) end
---@param key string
---@param modifiers GuiModifiers The keys held with it.
---@return boolean?
function Element:onKeyPressed(key, modifiers) end
---@param text string
---@return boolean?
function Element:onTextInput(text) end
---Enter pressed while this element has the focus.
---@return boolean?
function Element:onSubmit() end
---The left button, pressed over this element, has been released, wherever the mouse is, or this element has been hidden or removed
---while it was held (not going on to the parent), e.g. to draw a button as not pressed any more.
function Element:onPressEnd() end
---The mouse has come over this element (not going on to the parent).
function Element:onMouseEnter() end
---The mouse has left this element (not going on to the parent).
function Element:onMouseLeave() end
---This element has got the focus.
function Element:onFocus() end
---This element has lost the focus.
function Element:onBlur() end

return Element
