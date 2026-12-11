local Element = require("gui.Element")
local Theme = require("gui.Theme")

---The root of a tree of elements of the interface, covering the window: it finds where the elements are (see `GuiLayout`) at the scale
---of the interface, draws them, gives them the events of the mouse and the keyboard (an event goes from the element under the mouse,
---or the one with the focus, up to its ancestors until one handles it), moves the focus with Tab, and shows the tip of the element under
---the mouse. The mouse goes through the root itself, e.g. to the schematic.
---
---The root has two layers: `panes`, e.g. the top pane, drawn below the interface of Gspot, and `windows`, drawn above it, see `UI:draw()`.
---@class GuiRoot : GuiElement
---@overload fun(width: number?, height: number?): GuiRoot
local Root = Element:derive("GuiRoot")

---The keys held with a key pressed.
---@alias GuiModifiers {shift: boolean?, ctrl: boolean?}

---A layer of the root, or another element covering its parent, which lets the mouse through, and keeps its children within itself,
---e.g. the windows when the window of the program becomes smaller, if it clamps them.
---@class GuiLayer : GuiElement
---@overload fun(clamp: boolean?): GuiLayer
local Layer = Element:derive("GuiLayer")
Root.Layer = Layer

---Creates a layer.
---@param clamp boolean? Whether its children are kept within it.
function Layer:new(clamp)
	Element.new(self, {left = 0, top = 0, right = 0, bottom = 0})
	self.transparent = true
	self.clamp = clamp or false
end

---@param unit number
function Layer:layoutChildren(unit)
	Element.layoutChildren(self, unit)
	if not self.clamp then
		return
	end
	for i, child in ipairs(self.children) do
		-- With what is drawn beyond the child, e.g. the background of a window.
		local o = child.outset
		local x = math.max(self.x + o, math.min(child.x, self.x + self.w - child.w - o))
		local y = math.max(self.y + o, math.min(child.y, self.y + self.h - child.h - o))
		if x ~= child.x or y ~= child.y then
			-- Moved back within the layer: the children of the child move with it.
			child.x, child.y = x, y
		end
	end
end

---The size of a unit of the grid at the scale 1, in pixels.
Root.BASE_UNIT = 20
---The size of the font at the scale 1.
Root.BASE_FONT_SIZE = 12
---The file of the font.
Root.FONT_FILE = "data/dejavusans.ttf"
---The size of the window at the scale 1, in pixels: the scale grows with the window, see `Root.getAutoScale()`.
Root.BASE_WIDTH, Root.BASE_HEIGHT = 1600, 900
---The scales are multiples of this.
Root.SCALE_STEP = 0.25
---The smallest scale.
Root.MIN_SCALE = 0.75
---The longest time between two clicks of a double click, in seconds.
Root.DOUBLE_CLICK_TIME = 0.3
---How long the mouse stays over an element before its tip is shown, in seconds.
Root.TIP_DELAY = 0.5

---Creates the root, of the given size of the window.
---@param width number? The width of the window, in pixels.
---@param height number? The height of the window, in pixels.
function Root:new(width, height)
	Element.new(self)
	self.isRoot = true
	self.transparent = true
	---The scale wanted: `"auto"` for the one of the size of the window (see `Root.getAutoScale()`), or a number.
	---@type "auto"|number
	self.scaleSetting = "auto"
	---The current scale of the interface.
	self.scale = 1
	---The size of a unit of the grid, in pixels, at the current scale.
	self.unit = Root.BASE_UNIT
	---The look of the interface: without a file until one is set, see `:setTheme()`.
	---@type GuiTheme
	self.theme = Theme.empty()
	---The fonts made so far, by their sizes, see `:getFont()`.
	---@type table<integer, love.Font>
	self.fonts = {}
	---Whether the layout of the tree has to be found again, see `:updateLayout()`.
	self.layoutDirty = true
	---The element with the focus, which takes the keys, if any.
	---@type GuiElement?
	self.focus = nil
	---The element under the mouse, if any.
	---@type GuiElement?
	self.hovered = nil
	---The element the left button has been pressed over, while it is held.
	---@type GuiElement?
	self.pressed = nil
	---The element clicked last, and when, to tell a double click.
	---@type {element: GuiElement, time: number}?
	self.lastClick = nil
	---The time since the start, in seconds.
	self.time = 0
	---The position of the mouse, as last given to `:update()`.
	self.mouseX, self.mouseY = 0, 0
	---Since when the mouse has been over the element under it, for its tip.
	self.hoverTime = 0
	self:setSize(width or Root.BASE_WIDTH, height or Root.BASE_HEIGHT)
	---The layer of the panes, drawn below the interface of Gspot.
	self.panes = self:add(Layer(), "panes")
	---The layer of the windows, drawn above the interface of Gspot, which keeps them within the window of the program.
	self.windows = self:add(Layer(true), "windows")
end

---Returns whether the given element is in the layer of the windows, so that it takes the mouse before Gspot.
---@param element GuiElement? The element.
---@return boolean
function Root:isInWindows(element)
	while element do
		if element == self.windows then
			return true
		end
		element = element.parent
	end
	return false
end

---Returns the scale of the interface for the given size of the window: the window as many times larger than `BASE_WIDTH`×`BASE_HEIGHT`
---as fits, rounded to `SCALE_STEP`, and not smaller than `MIN_SCALE`.
---@param width number The width of the window.
---@param height number The height of the window.
---@return number
function Root.getAutoScale(width, height)
	local fit = math.min(width / Root.BASE_WIDTH, height / Root.BASE_HEIGHT)
	local scale = math.floor(fit / Root.SCALE_STEP + 0.5) * Root.SCALE_STEP
	return math.max(scale, Root.MIN_SCALE)
end

---Sets the size of the window, and the scale which follows from it.
---@param width number The width, in pixels.
---@param height number The height, in pixels.
function Root:setSize(width, height)
	self.x, self.y, self.w, self.h = 0, 0, width, height
	self:updateScale()
end

---Sets the scale wanted, see `scaleSetting`.
---@param setting "auto"|number|string? The scale, or `"auto"`; anything else is taken as `"auto"`.
function Root:setScaleSetting(setting)
	self.scaleSetting = tonumber(setting) or "auto"
	self:updateScale()
end

---Sets the look of the interface.
---@param theme GuiTheme The theme.
function Root:setTheme(theme)
	self.theme = theme
end

---Returns the whole scale the images of the theme are drawn at, see `GuiTheme.getPixelScale()`.
---@return integer
function Root:getPixelScale()
	return Theme.getPixelScale(self.scale)
end

---Finds the scale again, from the setting and the size of the window, and the layout if it has changed.
function Root:updateScale()
	local setting = self.scaleSetting
	local scale = type(setting) == "number" and math.max(setting, Root.MIN_SCALE) or Root.getAutoScale(self.w, self.h)
	self.scale = scale
	self.unit = Root.BASE_UNIT * scale
	self.layoutDirty = true
end

---Returns the font of the given size at the scale 1, at the current scale, made once.
---@param size number? The size at the scale 1, `BASE_FONT_SIZE` by default.
---@return love.Font
function Root:getFont(size)
	local pixels = math.max(math.floor((size or Root.BASE_FONT_SIZE) * self.scale + 0.5), 1)
	if not self.fonts[pixels] then
		self.fonts[pixels] = love.graphics.newFont(Root.FONT_FILE, pixels)
	end
	return self.fonts[pixels]
end

---Finds where each element of the tree is, if it has to be found again.
function Root:updateLayout()
	if not self.layoutDirty then
		return
	end
	self.layoutDirty = false
	local function place(element)
		element:layoutChildren(self.unit)
		for i, child in ipairs(element.children) do
			place(child)
		end
	end
	place(self)
end

---Returns the element under the given point which takes the mouse: the topmost shown one, not cut off by an ancestor which clips its children,
---and not transparent; or `nil` if there is none, e.g. over the schematic.
---@param x number
---@param y number
---@return GuiElement?
function Root:getElementAt(x, y)
	self:updateLayout()
	local function find(element)
		for i = #element.children, 1, -1 do
			local child = element.children[i]
			if child.visible then
				local inside = child:contains(x, y)
				-- A child outside of an element which clips it cannot be clicked, nor its children.
				if inside or not child.clip then
					local found = find(child)
					if found then
						return found
					end
				end
				if inside and not child.transparent then
					return child
				end
			end
		end
		return nil
	end
	return find(self)
end

---Returns whether the mouse at the given point is over the interface of this tree, so that the schematic does not take it.
---@param x number
---@param y number
---@return boolean
function Root:isMouseIn(x, y)
	return self:getElementAt(x, y) ~= nil
end

---Calls the given function of the given element, and of its ancestors one after another until one returns `true`. The disabled ones are skipped.
---Returns the element which has handled it, or `nil`.
---@param element GuiElement? The element.
---@param name string The name of the function, e.g. `"onClick"`.
---@return GuiElement?
function Root:bubble(element, name, ...)
	while element and element ~= self do
		if element:isEnabled() and element[name](element, ...) then
			return element
		end
		element = element.parent
	end
	return nil
end

---Forgets the given element and its children wherever the root keeps them: the focus, the element under the mouse and the one pressed,
---e.g. when it is removed or hidden.
---@param element GuiElement The element.
function Root:forget(element)
	local function within(other)
		while other do
			if other == element then
				return true
			end
			other = other.parent
		end
		return false
	end
	if within(self.focus) then
		self:setFocus(nil)
	end
	local hovered = self.hovered
	if hovered and within(hovered) then
		-- It is told that the mouse has left it, e.g. so that a button of a dialog shown again is not drawn as under the mouse.
		self.hovered = nil
		hovered:onMouseLeave()
	end
	local pressed = self.pressed
	if pressed and within(pressed) then
		self.pressed = nil
		pressed:onPressEnd()
	end
	if self.lastClick and within(self.lastClick.element) then
		self.lastClick = nil
	end
end

---Gives the focus to the given element, or takes it away for `nil`. The containers which scroll their children scroll the element into view.
---@param element GuiElement? The element.
function Root:setFocus(element)
	if element == self.focus then
		return
	end
	local previous = self.focus
	self.focus = element
	if previous then
		previous:onBlur()
	end
	if element then
		element:onFocus()
		self:updateLayout()
		local ancestor = element.parent
		while ancestor do
			if ancestor.scrollIntoView then
				ancestor:scrollIntoView(element)
			end
			ancestor = ancestor.parent
		end
	end
end

---Returns the elements which can take the focus by Tab within the scope of the given element, in the order of the tree: the elements
---of its nearest ancestor which is a scope (see `GuiElement.focusScope`), or of the whole tree.
---@param element GuiElement? The element.
---@return GuiElement[]
function Root:getFocusOrder(element)
	local scope = element
	while scope and scope ~= self and not scope.focusScope do
		scope = scope.parent
	end
	scope = scope or self
	local order = {}
	local function collect(e)
		for i, child in ipairs(e.children) do
			if child.visible and child.enabled then
				if child.focusable then
					table.insert(order, child)
				end
				collect(child)
			end
		end
	end
	collect(scope)
	return order
end

---Moves the focus to the next element which can take it (see `:getFocusOrder()`), or the previous one, going around.
---@param backward boolean? Whether to move to the previous one.
function Root:moveFocus(backward)
	local order = self:getFocusOrder(self.focus)
	if #order == 0 then
		return
	end
	local index = 0
	for i, element in ipairs(order) do
		if element == self.focus then
			index = i
		end
	end
	if index == 0 then
		index = backward and 1 or 0
	end
	local next = (index - 1 + (backward and -1 or 1)) % #order + 1
	self:setFocus(order[next])
end

---Updates the element under the mouse, moves the element dragged, and counts the time for the tips and the double clicks.
---@param dt number The time since the last update, in seconds.
---@param mouseX number The position of the mouse.
---@param mouseY number
function Root:update(dt, mouseX, mouseY)
	self.time = self.time + dt
	self:updateLayout()
	local dx, dy = mouseX - self.mouseX, mouseY - self.mouseY
	self.mouseX, self.mouseY = mouseX, mouseY
	if self.pressed and (dx ~= 0 or dy ~= 0) then
		self:bubble(self.pressed, "onDrag", mouseX, mouseY, dx, dy)
	end
	local hovered = self:getElementAt(mouseX, mouseY)
	if hovered ~= self.hovered then
		if self.hovered then
			self.hovered:onMouseLeave()
		end
		self.hovered = hovered
		self.hoverTime = 0
		if hovered then
			hovered:onMouseEnter()
		end
	else
		self.hoverTime = self.hoverTime + dt
	end
end

---Takes a press of a button of the mouse. The element under it gets the focus if it takes it, and otherwise the focus is taken away.
---Returns whether the interface has taken it.
---@param x number
---@param y number
---@param button integer
---@return boolean
function Root:mousepressed(x, y, button)
	local element = self:getElementAt(x, y)
	-- A window pressed comes on top of the others.
	local raised = element
	while raised do
		local parent = raised.parent
		if raised.raiseOnPress and parent and parent.children[#parent.children] ~= raised then
			for i, child in ipairs(parent.children) do
				if child == raised then
					table.remove(parent.children, i)
					break
				end
			end
			table.insert(parent.children, raised)
		end
		raised = parent
	end
	if button == 1 then
		-- An element which keeps the focus where it is, e.g. the list of the suggestions of a field, does not take it.
		local keeps = element
		while keeps and not keeps.keepsFocus do
			keeps = keeps.parent
		end
		if not keeps then
			local focus = element
			while focus and not (focus.focusable and focus:isEnabled()) do
				focus = focus.parent
			end
			self:setFocus(focus)
		end
		self.pressed = element
	end
	if not element then
		return false
	end
	self:bubble(element, "onMousePressed", x, y, button)
	return true
end

---Takes a release of a button of the mouse: a click if the left one is released over the element it has been pressed over, and a double click
---for the second one in a short time. Returns whether the interface has taken it.
---@param x number
---@param y number
---@param button integer
---@return boolean
function Root:mousereleased(x, y, button)
	local element = self:getElementAt(x, y)
	local pressed = self.pressed
	if button == 1 then
		self.pressed = nil
		if pressed then
			pressed:onPressEnd()
		end
	end
	if element then
		self:bubble(element, "onMouseReleased", x, y, button)
	end
	if button == 1 and element and element == pressed then
		local last = self.lastClick
		if last and last.element == element and self.time - last.time <= Root.DOUBLE_CLICK_TIME then
			self.lastClick = nil
			if not self:bubble(element, "onDoubleClick", x, y) then
				self:bubble(element, "onClick", x, y)
			end
		else
			self.lastClick = {element = element, time = self.time}
			self:bubble(element, "onClick", x, y)
		end
	end
	return element ~= nil
end

---Takes a move of the wheel of the mouse at the given point, for the element under it. Returns whether the interface has taken it.
---@param x number The position of the mouse.
---@param y number
---@param dx number
---@param dy number
---@return boolean
function Root:wheelmoved(x, y, dx, dy)
	local element = self:getElementAt(x, y)
	if not element then
		return false
	end
	self:bubble(element, "onWheel", dx, dy)
	return true
end

---Takes a press of a key, for the element with the focus: Tab and Shift+Tab move the focus (unless the element takes them), Enter submits
---and Escape takes the focus away. Returns whether the interface has taken it: always while an element has the focus.
---@param key string
---@param modifiers GuiModifiers? The keys held with it.
---@return boolean
function Root:keypressed(key, modifiers)
	modifiers = modifiers or {}
	local focus = self.focus
	if not focus then
		return false
	end
	if self:bubble(focus, "onKeyPressed", key, modifiers) then
		return true
	end
	if key == "tab" then
		self:moveFocus(modifiers.shift)
	elseif key == "return" or key == "kpenter" then
		self:bubble(focus, "onSubmit")
	elseif key == "escape" then
		self:setFocus(nil)
	end
	return true
end

---Takes typed text, for the element with the focus. Returns whether the interface has taken it.
---@param text string
---@return boolean
function Root:textinput(text)
	if not self.focus then
		return false
	end
	self:bubble(self.focus, "onTextInput", text)
	return true
end

---Draws the tree, or only the given layer of it, each element cut to the rectangles of its ancestors which clip their children.
---The font of LÖVE is set back afterwards, as the rest of the program draws with the font it has set.
---@param layer GuiElement? The layer, e.g. `panes`; the whole tree by default.
function Root:draw(layer)
	self:updateLayout()
	local font = love.graphics.getFont()
	local function intersect(a, x, y, w, h)
		if not a then
			return {x, y, w, h}
		end
		local x1, y1 = math.max(a[1], x), math.max(a[2], y)
		local x2, y2 = math.min(a[1] + a[3], x + w), math.min(a[2] + a[4], y + h)
		return {x1, y1, math.max(x2 - x1, 0), math.max(y2 - y1, 0)}
	end
	local function drawElement(element, clip)
		if not element.visible then
			return
		end
		if clip then
			love.graphics.setScissor(clip[1], clip[2], clip[3], clip[4])
		else
			love.graphics.setScissor()
		end
		element:draw(self)
		local inset = element.clipInset or 0
		local childClip = element.clip and intersect(clip, element.x + inset, element.y + inset, element.w - inset * 2, element.h - inset * 2) or clip
		for i, child in ipairs(element.children) do
			drawElement(child, childClip)
		end
		if clip then
			love.graphics.setScissor(clip[1], clip[2], clip[3], clip[4])
		else
			love.graphics.setScissor()
		end
		element:drawOver(self)
	end
	for i, child in ipairs(self.children) do
		if not layer or child == layer then
			drawElement(child, nil)
		end
	end
	love.graphics.setScissor()
	love.graphics.setFont(font)
end

---Returns the tip to be shown now: the one of the element the mouse has stayed over for `TIP_DELAY`, or of its nearest ancestor with one.
---@return string?
function Root:getTip()
	if self.hoverTime < Root.TIP_DELAY or self.pressed then
		return nil
	end
	local element = self.hovered
	while element and element ~= self do
		if element.tip then
			return element.tip
		end
		element = element.parent
	end
	return nil
end

---Draws the tip of the element under the mouse, if it is to be shown (see `:getTip()`), at the mouse, within the window.
function Root:drawTip()
	local tip = self:getTip()
	if not tip then
		return
	end
	local previousFont = love.graphics.getFont()
	local font = self:getFont()
	local lines = {}
	for line in (tip .. "\n"):gmatch("([^\n]*)\n") do
		table.insert(lines, line)
	end
	local width = 0
	for i, line in ipairs(lines) do
		width = math.max(width, font:getWidth(line))
	end
	local margin = math.floor(self.unit / 4)
	local w, h = width + margin * 2, font:getHeight() * #lines + margin * 2
	local x = math.max(0, math.min(self.mouseX + self.unit, self.w - w))
	local y = math.max(0, math.min(self.mouseY + self.unit, self.h - h))
	love.graphics.setFont(font)
	self.theme:drawSlice({"tooltip"}, x, y, w, h, self:getPixelScale())
	love.graphics.setColor(self.theme:getColor("text"))
	for i, line in ipairs(lines) do
		love.graphics.print(line, x + margin, y + margin + (i - 1) * font:getHeight())
	end
	love.graphics.setFont(previousFont)
end

return Root
