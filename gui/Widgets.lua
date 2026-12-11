local Element = require("gui.Element")

---The first controls of the interface, drawn with the theme (see `GuiTheme`): a pane, a label, a button and a stack placing its children
---one after another.
local Widgets = {}

---The space between neighboring elements of a pane or of a window, in pixels of the images: each one is moved in by half of it
---(see `GuiElement.childMargin`).
Widgets.ELEMENT_SPACING = 2

---A pane: the slice of its style drawn over it, e.g. `"panel"` or `"header"`, which takes the mouse, so that the schematic below does not.
---Its elements stand `ELEMENT_SPACING` apart.
---@class GuiPanel : GuiElement
---@overload fun(layout: GuiLayout?, style: string?): GuiPanel
local Panel = Element:derive("GuiPanel")
Widgets.Panel = Panel

---Creates a pane.
---@param layout GuiLayout? Where it is placed.
---@param style string? The slice of the theme it is drawn with, `"panel"` by default.
function Panel:new(layout, style)
	Element.new(self, layout)
	self.style = style or "panel"
	self.childMargin = Widgets.ELEMENT_SPACING / 2
end

---@param root GuiRoot
function Panel:draw(root)
	root.theme:drawSlice({self.style}, self.x, self.y, self.w, self.h, root:getPixelScale())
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
---@param margin number? The margin of the text at its sides, in pixels: a quarter of a unit by default.
---@return boolean
function Widgets.drawText(root, text, x, y, w, h, align, margin)
	local font = root:getFont()
	margin = margin or math.floor(root.unit / 4)
	local fitted, cut = Widgets.fitText(text, font, w - margin * 2)
	local tx = align == "center" and x + (w - font:getWidth(fitted)) / 2 or x + margin
	local ty = y + (h - font:getHeight()) / 2
	love.graphics.setFont(font)
	love.graphics.print(fitted, math.floor(tx + 0.5), math.floor(ty + 0.5))
	return cut
end

---A text, or several lines of it, each in a row of a unit from the top. The mouse goes through it, to the element below. A text which does not fit
---is cut with `…`, and shown whole as the tip.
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
	love.graphics.setColor(self.color or root.theme:getColor("text"))
	local cut = false
	if self.text:find("\n") then
		-- Several lines, from the top, each in a row of a unit, as many as fit.
		local row = 0
		for line in (self.text .. "\n"):gmatch("([^\n]*)\n") do
			if (row + 1) * root.unit > self.h then
				cut = true
				break
			end
			cut = Widgets.drawText(root, line, self.x, self.y + row * root.unit, self.w, root.unit, self.align) or cut
			row = row + 1
		end
	else
		cut = Widgets.drawText(root, self.text, self.x, self.y, self.w, self.h, self.align)
	end
	self.tip = cut and self.text or self.ownTip
	-- Over a cut text the mouse stops, so that its tip can be shown.
	self.transparent = not self.tip
end

---Returns where the icon and the text of a button are drawn in its rectangle: the icon, of the given size, on the left of the text, both centered
---together, with the margin of the text between them; the icon alone, or the text alone, centered. The icon is made smaller only if it does not
---fit in the rectangle without the given inset. Returns the position and the size of the icon, if any, and the left edge and the width
---of the place of the text.
---@param x number The rectangle.
---@param y number
---@param w number
---@param h number
---@param iconW number? The size of the icon, if any.
---@param iconH number?
---@param textW number The width of the text, 0 for none.
---@param margin number The margin of the text within the rectangle, and the space between the icon and the text.
---@param inset number The space kept around the icon within the rectangle.
---@return {x: number, y: number, w: number, h: number}?, number, number
function Widgets.placeIconAndText(x, y, w, h, iconW, iconH, textW, margin, inset)
	if not iconW or not iconH then
		return nil, x, w
	end
	-- Smaller only if it does not fit within the small inset of the icon, not within the margins of the text.
	local fit = math.min(1, (h - inset * 2) / iconH)
	if textW == 0 then
		fit = math.min(fit, (w - inset * 2) / iconW)
	end
	local iw, ih = math.floor(iconW * fit + 0.5), math.floor(iconH * fit + 0.5)
	local total = textW > 0 and iw + margin + textW or iw
	local left = math.floor(x + (w - total) / 2 + 0.5)
	if textW > 0 then
		left = math.max(x + margin, left)
	end
	local icon = {x = left, y = math.floor(y + (h - ih) / 2 + 0.5), w = iw, h = ih}
	local textX = left + iw + margin
	return icon, textX, math.max(x + w - margin - textX, 0)
end

---A button with a text, an icon or both, which calls its action when clicked. It is drawn with the slice of its state:
---`button_disabled`, `button_pressed`, `button_hover`, or `button`.
---@class GuiButton : GuiElement
---@overload fun(layout: GuiLayout?, text: string?, action: fun()?, icon: string?): GuiButton
local Button = Element:derive("GuiButton")
Widgets.Button = Button

---Creates a button.
---@param layout GuiLayout? Where it is placed.
---@param text string? The text.
---@param action fun()? What it does when clicked.
---@param icon string? The icon: the name of one of the theme, or the path of an image, see `GuiTheme:getIcon()`.
function Button:new(layout, text, action, icon)
	Element.new(self, layout)
	self.text = text or ""
	self.action = action
	self.icon = icon
	---The text shown when the icon is not in the theme, e.g. `"X"` for the close button of a window.
	---@type string?
	self.fallbackText = nil
	---Whether the button is drawn as pressed while it is not held, e.g. a tab shown, or the choice made of a few.
	self.selected = false
	self.hovered = false
	self.held = false
end

---A button with the focus, if it takes it, is clicked by Space and Enter.
---@param key string
function Button:onKeyPressed(key)
	if key == "space" or key == "return" or key == "kpenter" then
		self:onClick()
		return true
	end
end

---Returns the names of the slices of the current state of this button, the one wanted first.
---@return string[]
function Button:getSliceNames()
	if not self:isEnabled() then
		return {"button_disabled", "button"}
	elseif (self.held and self.hovered) or self.selected then
		return {"button_pressed", "button_hover", "button"}
	elseif self.hovered then
		return {"button_hover", "button"}
	end
	return {"button"}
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
	return true
end

---Released anywhere, also away from this button: not pressed any more.
function Button:onPressEnd()
	self.held = false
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
	local names = self:getSliceNames()
	if root.theme:getSlice(names) then
		root.theme:drawSlice(names, self.x, self.y, self.w, self.h, root:getPixelScale())
	else
		-- A margin of a pixel, so that neighboring buttons drawn with the flat colors stay apart.
		root.theme:drawSlice(names, self.x + 1, self.y + 1, self.w - 2, self.h - 2, root:getPixelScale())
	end
	local image = self.icon and root.theme:getIcon(self.icon)
	local text = self.text
	if self.icon and not image and self.fallbackText then
		text = self.fallbackText
	end
	local font = root:getFont()
	local margin = math.floor(root.unit / 4)
	local pixelScale = root:getPixelScale()
	local textW = text ~= "" and font:getWidth(text) or 0
	local iconW, iconH = nil, nil
	if image then
		iconW, iconH = image:getWidth() * pixelScale, image:getHeight() * pixelScale
	end
	local icon, textX, textWidth = Widgets.placeIconAndText(self.x, self.y, self.w, self.h, iconW, iconH, textW, margin, pixelScale)
	if image and icon then
		-- The icon of a disabled button is dimmed.
		love.graphics.setColor(1, 1, 1, enabled and 1 or 0.4)
		love.graphics.draw(image, icon.x, icon.y, 0, icon.w / image:getWidth(), icon.h / image:getHeight())
	end
	if text ~= "" then
		love.graphics.setColor(root.theme:getColor(enabled and "text" or "textDisabled"))
		if icon then
			Widgets.drawText(root, text, textX - margin, self.y, textWidth + margin * 2, self.h, "left")
		else
			Widgets.drawText(root, text, self.x, self.y, self.w, self.h, "center")
		end
	end
	if root.focus == self then
		love.graphics.setColor(root.theme:getColor("focus"))
		love.graphics.rectangle("line", self.x + 0.5, self.y + 0.5, self.w - 1, self.h - 1)
	end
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

---Returns the height of the children of a stack from the top, in pixels: they with the spaces between them; of the tallest one
---for a stack from the left.
---@param unit number The size of a unit, in pixels.
---@return number
function Stack:getContentHeight(unit)
	local total, tallest, count = 0, 0, 0
	for i, child in ipairs(self.children) do
		if child.visible then
			local height = math.floor((child.layout.height or 1) * unit + 0.5)
			total = total + height
			tallest = math.max(tallest, height)
			count = count + 1
		end
	end
	if self.direction ~= "vertical" then
		return tallest
	end
	return total + math.max(count - 1, 0) * math.floor(self.spacing * unit + 0.5)
end

---@param unit number
function Stack:layoutChildren(unit)
	local margin = self:getChildMargin()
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
			Element.applyChildMargin(child, margin)
			position = position + along + math.floor(self.spacing * unit + 0.5)
		end
	end
end

return Widgets
