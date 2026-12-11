local Element = require("gui.Element")
local Widgets = require("gui.Widgets")

---A checkbox with a text on its right: checked, not checked, or `"mixed"` when it stands for several objects whose values differ,
---e.g. of the tiles selected. A click or Space checks a mixed one, and otherwise switches it. It is drawn with the slice `checkbox`
---(`checkbox_hover`, `checkbox_disabled`), and the icon `check_mark` or `mixed_mark` over it.
---@class GuiCheckbox : GuiElement
---@overload fun(layout: GuiLayout?, text: string?, value: (boolean|"mixed")?, onChange: fun(value: boolean)?): GuiCheckbox
local Checkbox = Element:derive("GuiCheckbox")

---Creates a checkbox.
---@param layout GuiLayout? Where it is placed.
---@param text string? The text on its right.
---@param value (boolean|"mixed")? Its value, not checked by default.
---@param onChange fun(value: boolean)? Called when the user changes it, with the new value.
function Checkbox:new(layout, text, value, onChange)
	Element.new(self, layout)
	self.text = text or ""
	---@type boolean|"mixed"
	self.value = value or false
	---Called when the user changes the value.
	---@type fun(value: boolean)?
	self.changeAction = onChange
	self.focusable = true
	self.hovered = false
end

---Returns the space between the box and the text, in pixels: an eighth of a unit, at least 2.
---@param root GuiRoot
---@return integer
function Checkbox.getTextGap(root)
	return math.max(2, math.floor(root.unit / 8))
end

---Sets the value, without calling `changeAction`.
---@param value boolean|"mixed"
function Checkbox:setValue(value)
	self.value = value
end

---Changes the value as the user does: a mixed one becomes checked, and otherwise it is switched. Calls `changeAction`.
function Checkbox:toggle()
	if self.value == "mixed" then
		self.value = true
	else
		self.value = not self.value
	end
	if self.changeAction then
		self.changeAction(self.value == true)
	end
end

function Checkbox:onClick()
	self:toggle()
	return true
end

---@param key string
function Checkbox:onKeyPressed(key)
	if key == "space" then
		self:toggle()
		return true
	end
end

function Checkbox:onMousePressed()
	return true
end

function Checkbox:onMouseEnter()
	self.hovered = true
end

function Checkbox:onMouseLeave()
	self.hovered = false
end

---@param root GuiRoot
function Checkbox:draw(root)
	local enabled = self:isEnabled()
	local size = math.min(self.h, root.unit)
	local boxX, boxY = self.x, self.y + math.floor((self.h - size) / 2)
	local names = not enabled and {"checkbox_disabled", "checkbox"} or (self.hovered and {"checkbox_hover", "checkbox"} or {"checkbox"})
	-- Without its slice, the box is drawn as a field, a little smaller, so that it stands apart.
	local margin = root.theme:getSlice(names) and 0 or math.floor(size / 8)
	if not root.theme:getSlice(names) then
		names = {"checkbox", "input"}
	end
	root.theme:drawSlice(names, boxX + margin, boxY + margin, size - margin * 2, size - margin * 2, root:getPixelScale())
	local markName = self.value == "mixed" and "mixed_mark" or (self.value and "check_mark" or nil)
	if markName then
		local image = root.theme:getIcon(markName)
		love.graphics.setColor(1, 1, 1, enabled and 1 or 0.4)
		if image then
			local scale = math.min(root:getPixelScale(), (size - 2) / image:getWidth())
			love.graphics.draw(image, boxX + (size - image:getWidth() * scale) / 2, boxY + (size - image:getHeight() * scale) / 2, 0, scale, scale)
		else
			-- Without the icon: a square, smaller for a mixed one.
			local inset = math.floor(size / (self.value == "mixed" and 3 or 4))
			love.graphics.setColor(root.theme:getColor(enabled and "text" or "textDisabled"))
			love.graphics.rectangle("fill", boxX + inset, boxY + inset + (self.value == "mixed" and math.floor(size / 8) or 0), size - inset * 2,
				self.value == "mixed" and math.max(size - inset * 2 - math.floor(size / 4), 1) or size - inset * 2)
		end
	end
	if self.text ~= "" then
		-- Close to the box, and without a margin on the right, so that a short text fits in a narrow checkbox, e.g. of 3 units.
		local gap = Checkbox.getTextGap(root)
		love.graphics.setColor(root.theme:getColor(enabled and "text" or "textDisabled"))
		Widgets.drawText(root, self.text, self.x + size + gap, self.y, self.w - size - gap, self.h, "left", 0)
	end
	if root.focus == self then
		love.graphics.setColor(root.theme:getColor("focus"))
		love.graphics.rectangle("line", boxX + 0.5, boxY + 0.5, size - 1, size - 1)
	end
end

return Checkbox
