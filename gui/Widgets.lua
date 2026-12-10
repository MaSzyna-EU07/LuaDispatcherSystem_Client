local Element = require("gui.Element")
local Root = require("gui.Root")

---The first controls of the interface, drawn with the flat colors of `GuiRoot.COLORS` until the theme draws them:
---a pane, a label, a button and a stack placing its children one after another.
local Widgets = {}

---A pane: a rectangle of a color, which takes the mouse, so that the schematic below does not.
---@class GuiPanel : GuiElement
---@overload fun(layout: GuiLayout?, color: number[]?): GuiPanel
local Panel = Element:derive("GuiPanel")
Widgets.Panel = Panel

---Creates a pane.
---@param layout GuiLayout? Where it is placed.
---@param color number[]? Its color, the one of a pane by default.
function Panel:new(layout, color)
	Element.new(self, layout)
	self.color = color or Root.COLORS.pane
end

---@param root GuiRoot
function Panel:draw(root)
	love.graphics.setColor(self.color)
	love.graphics.rectangle("fill", self.x, self.y, self.w, self.h)
end

---Returns the given text cut so that it fits in the given width in the given font, with `…` at its end if it has been cut,
---and whether it has been cut.
---@param text string The text.
---@param font love.Font The font.
---@param width number The width, in pixels.
---@return string, boolean
function Widgets.fitText(text, font, width)
	if font:getWidth(text) <= width then
		return text, false
	end
	while #text > 0 and font:getWidth(text .. "…") > width do
		-- The last character, with the continuation bytes of UTF-8 (`10xxxxxx`) before it.
		local i = #text
		while i > 1 and text:byte(i) >= 0x80 and text:byte(i) < 0xC0 do
			i = i - 1
		end
		text = text:sub(1, i - 1)
	end
	return text .. "…", true
end

---Draws the given text in the given rectangle in the font of the root: centered vertically, from the left with a margin or centered,
---cut with `…` if it does not fit. Returns whether it has been cut.
---@param root GuiRoot The root.
---@param text string The text.
---@param x number The rectangle.
---@param y number
---@param w number
---@param h number
---@param align "left"|"center" How the text is placed.
---@return boolean
function Widgets.drawText(root, text, x, y, w, h, align)
	local font = root:getFont()
	local margin = math.floor(root.unit / 4)
	local fitted, cut = Widgets.fitText(text, font, w - margin * 2)
	local tx = align == "center" and x + (w - font:getWidth(fitted)) / 2 or x + margin
	local ty = y + (h - font:getHeight()) / 2
	love.graphics.setFont(font)
	love.graphics.print(fitted, math.floor(tx + 0.5), math.floor(ty + 0.5))
	return cut
end

---A text. The mouse goes through it, to the element below. A text which does not fit is cut with `…`, and shown whole as the tip.
---@class GuiLabel : GuiElement
---@overload fun(layout: GuiLayout?, text: string?, align: ("left"|"center")?): GuiLabel
local Label = Element:derive("GuiLabel")
Widgets.Label = Label

---Creates a text.
---@param layout GuiLayout? Where it is placed.
---@param text string? The text.
---@param align ("left"|"center")? How it is placed, from the left by default.
function Label:new(layout, text, align)
	Element.new(self, layout)
	self.text = text or ""
	self.align = align or "left"
	self.color = nil
	-- The mouse goes through a text, unless it is cut, see `:draw()`.
	self.transparent = true
	---The tip given for this text, besides the whole text when it is cut.
	---@type string?
	self.ownTip = nil
end

---Sets the text.
---@param text string
function Label:setText(text)
	self.text = text
end

---@param root GuiRoot
function Label:draw(root)
	love.graphics.setColor(self.color or Root.COLORS.text)
	local cut = Widgets.drawText(root, self.text, self.x, self.y, self.w, self.h, self.align)
	self.tip = cut and self.text or self.ownTip
	-- Over a cut text the mouse stops, so that its tip can be shown.
	self.transparent = not self.tip
end

---A button with a text, which calls its action when clicked.
---@class GuiButton : GuiElement
---@overload fun(layout: GuiLayout?, text: string?, action: fun()?): GuiButton
local Button = Element:derive("GuiButton")
Widgets.Button = Button

---Creates a button.
---@param layout GuiLayout? Where it is placed.
---@param text string? The text.
---@param action fun()? What it does when clicked.
function Button:new(layout, text, action)
	Element.new(self, layout)
	self.text = text or ""
	self.action = action
	self.hovered = false
	self.held = false
end

function Button:onMouseEnter()
	self.hovered = true
end

function Button:onMouseLeave()
	self.hovered = false
end

function Button:onMousePressed(x, y, button)
	self.held = button == 1
	return true
end

function Button:onMouseReleased(x, y, button)
	self.held = false
	return true
end

function Button:onClick()
	if self.action then
		self.action()
	end
	return true
end

---@param root GuiRoot
function Button:draw(root)
	local enabled = self:isEnabled()
	local color = Root.COLORS.default
	if enabled and self.held and self.hovered then
		color = Root.COLORS.pressed
	elseif enabled and self.hovered then
		color = Root.COLORS.hover
	end
	-- A margin of a pixel, so that neighboring buttons stay apart.
	love.graphics.setColor(color)
	love.graphics.rectangle("fill", self.x + 1, self.y + 1, self.w - 2, self.h - 2)
	love.graphics.setColor(enabled and Root.COLORS.text or Root.COLORS.textDisabled)
	Widgets.drawText(root, self.text, self.x, self.y, self.w, self.h, "center")
end

---A container placing its children one after another, from the top or from the left, with a space between them: each child with its own
---`height` (`width`) and stretched across, unless it has its `width` (`height`). The mouse goes through it, to the elements below.
---@class GuiStack : GuiElement
---@overload fun(layout: GuiLayout?, direction: ("vertical"|"horizontal")?, spacing: number?): GuiStack
local Stack = Element:derive("GuiStack")
Widgets.Stack = Stack

---Creates a stack.
---@param layout GuiLayout? Where it is placed.
---@param direction ("vertical"|"horizontal")? How the children follow, from the top by default.
---@param spacing number? The space between them, in units.
function Stack:new(layout, direction, spacing)
	Element.new(self, layout)
	self.direction = direction or "vertical"
	self.spacing = spacing or 0
	self.transparent = true
end

---@param unit number
function Stack:layoutChildren(unit)
	local vertical = self.direction == "vertical"
	local position = vertical and self.y or self.x
	for i, child in ipairs(self.children) do
		if child.visible then
			local layout = child.layout
			local alongSize, acrossSize = layout.width, layout.height
			if vertical then
				alongSize, acrossSize = layout.height, layout.width
			end
			local along = math.floor((alongSize or 1) * unit + 0.5)
			local across = acrossSize and math.floor(acrossSize * unit + 0.5) or (vertical and self.w or self.h)
			if vertical then
				child.x, child.y, child.w, child.h = self.x, position, across, along
			else
				child.x, child.y, child.w, child.h = position, self.y, along, across
			end
			position = position + along + math.floor(self.spacing * unit + 0.5)
		end
	end
end

return Widgets
