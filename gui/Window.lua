local Element = require("gui.Element")
local Widgets = require("gui.Widgets")

---A window: its background (the slice `window`), its title bar (`window_title`) with its title and a close button (the icon `close`),
---and its content below the bar, where its elements are added (`content`). It is moved by dragging its title bar, within its parent,
---and comes on top of the other windows when pressed. Tab moves the focus only between its elements. It is centered until moved.
---Its background reaches `BACKGROUND_MARGIN` beyond it on each side, so that its elements do not touch its frame.
---@class GuiWindow : GuiElement
---@overload fun(title: string?, width: number, height: number): GuiWindow
local Window = Element:derive("GuiWindow")

---How far the background of a window reaches beyond it on each side, in pixels of its images: at the scale of the images on the screen
---(see `GuiTheme.getPixelScale()`).
Window.BACKGROUND_MARGIN = 2
---The space between the neighboring elements of the content of a window, in pixels of the images: each one is moved in by half of it.
Window.ELEMENT_SPACING = 2

---The title bar of a window, which moves it when dragged.
---@class GuiWindowTitle : GuiElement
---@overload fun(window: GuiWindow): GuiWindowTitle
local TitleBar = Element:derive("GuiWindowTitle")

---Creates the title bar.
---@param window GuiWindow The window.
function TitleBar:new(window)
	Element.new(self, {left = 0, top = 0, right = 0, height = 1})
	self.window = window
end

function TitleBar:onMousePressed()
	return true
end

---@param x number
---@param y number
---@param dx number
---@param dy number
function TitleBar:onDrag(x, y, dx, dy)
	self.window:moveBy(dx, dy)
	return true
end

---@param root GuiRoot
function TitleBar:draw(root)
	root.theme:drawSlice({"window_title"}, self.x, self.y, self.w, self.h, root:getPixelScale())
	love.graphics.setColor(root.theme:getColor("text"))
	-- Not under the close button.
	Widgets.drawText(root, self.window.title, self.x, self.y, self.w - self.h, self.h, "left")
end

---Creates a window, centered.
---@param title string? The title.
---@param width number The width, in units.
---@param height number The height, with its title bar, in units.
function Window:new(title, width, height)
	Element.new(self, {width = width, height = height, center = true})
	self.title = title or ""
	self.raiseOnPress = true
	self.focusScope = true
	self.titleBar = self:add(TitleBar(self), "title")
	local close = Widgets.Button({right = 0, top = 0, width = 1, height = 1}, "", function() self:close() end, "close")
	close.fallbackText = "X"
	self.closeButton = self:add(close, "close")
	---The content of the window, below its title bar, where its elements are added.
	self.content = self:add(Element({left = 0, top = 1, right = 0, bottom = 0}), "content")
	self.content.transparent = true
	-- The title bar touches the edges of the window, and the elements of the content stand apart.
	self.childMargin = 0
	self.content.childMargin = Window.ELEMENT_SPACING / 2
	---Called when the window is closed by its close button, after it has been hidden.
	---@type fun()?
	self.closeAction = nil
	---How far the background reaches beyond the window on each side, in pixels on the screen, found by the layout.
	self.outset = Window.BACKGROUND_MARGIN
end

---@param unit number
function Window:layoutChildren(unit)
	local root = self:getRoot()
	self.outset = Window.BACKGROUND_MARGIN * (root and root:getPixelScale() or 1)
	Element.layoutChildren(self, unit)
end

---Returns whether the given point is within the window or its background around it.
---@param x number
---@param y number
---@return boolean
function Window:contains(x, y)
	local o = self.outset
	return x >= self.x - o and x < self.x + self.w + o and y >= self.y - o and y < self.y + self.h + o
end

---Sets the size of the window, in units, keeping it centered if it has not been moved.
---@param width number
---@param height number
function Window:setSize(width, height)
	local layout = self.layout
	self:setLayout({left = layout.left, top = layout.top, center = layout.center, width = width, height = height})
end

---Moves the window by the given distance, in pixels, within its parent. A window moved is not centered any more.
---@param dx number
---@param dy number
function Window:moveBy(dx, dy)
	local root = self:getRoot()
	local parent = self.parent
	if not root or not parent then
		return
	end
	local o = self.outset
	local x = math.max(parent.x + o, math.min(self.x + dx, parent.x + parent.w - self.w - o))
	local y = math.max(parent.y + o, math.min(self.y + dy, parent.y + parent.h - self.h - o))
	local unit = root.unit
	self:setLayout({left = (x - parent.x) / unit, top = (y - parent.y) / unit, width = self.layout.width, height = self.layout.height})
end

---Hides the window, as its close button does, and calls `closeAction`.
function Window:close()
	self:hide()
	if self.closeAction then
		self.closeAction()
	end
end

---Shows the window on top of the other ones.
function Window:show()
	Element.show(self)
	local parent = self.parent
	if parent and parent.children[#parent.children] ~= self then
		for i, child in ipairs(parent.children) do
			if child == self then
				table.remove(parent.children, i)
				break
			end
		end
		table.insert(parent.children, self)
	end
	self:invalidate()
end

function Window:onMousePressed()
	return true
end

---@param root GuiRoot
function Window:draw(root)
	local o = self.outset
	root.theme:drawSlice({"window"}, self.x - o, self.y - o, self.w + o * 2, self.h + o * 2, root:getPixelScale())
end

return Window
