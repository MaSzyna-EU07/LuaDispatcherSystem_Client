local Class = require("lua.core.class")

---Where a schematic is on the screen and how much it is zoomed: moved with the mouse, zoomed around a point and fitted into the window.
---It knows only the size of what it shows, so it does not depend on the schematic itself.
---@class SchematicView : Class
---@overload fun(): SchematicView
local SchematicView = Class:derive("SchematicView")

---The smallest and the largest scale, and the step the scale is changed by.
SchematicView.MIN_SCALE, SchematicView.MAX_SCALE, SchematicView.SCALE_STEP = 0.5, 4, 0.25
---The distance from the left edge of the area at which what is shown is put at first, in pixels.
SchematicView.MARGIN = 5
---How much of what is shown always stays in the area, in pixels, so that it cannot be lost.
SchematicView.MIN_VISIBLE = 60
---How far the mouse has to be moved with the button held for it to be a drag and not a click, in pixels.
SchematicView.DRAG_DISTANCE = 4

---The area of the window the views are shown in, in pixels, the same for all of them, see `SchematicView.setArea()`.
---`cornerW` and `cornerH` are the size of its bottom right corner covered by a pane.
---@alias SchematicViewArea {x: number, y: number, w: number, h: number, cornerW: number, cornerH: number}
---@type SchematicViewArea
SchematicView.area = {x = 0, y = 0, w = 1600, h = 900, cornerW = 0, cornerH = 0}

---Sets the area of the window the views are shown in, e.g. when the window has been resized.
---@param x number
---@param y number
---@param w number
---@param h number
---@param cornerW number? The width of its bottom right corner covered by a pane.
---@param cornerH number? The height of that corner.
function SchematicView.setArea(x, y, w, h, cornerW, cornerH)
	SchematicView.area = {x = x, y = y, w = math.max(w, 1), h = math.max(h, 1), cornerW = cornerW or 0, cornerH = cornerH or 0}
end

---Returns whether the given point of the window is in the area.
---@param x number
---@param y number
---@return boolean
function SchematicView.isInArea(x, y)
	local area = SchematicView.area
	return x >= area.x and y >= area.y and x < area.x + area.w and y < area.y + area.h
end

function SchematicView:new()
	---The position of the top left corner of what is shown, from the one of the area, in pixels.
	self.x, self.y = SchematicView.MARGIN, 0
	self.scale = 1
	---The size of what is shown at the scale 1, in pixels.
	self.w, self.h = 0, 0
	---Whether it has been shown already, see `:open()`.
	self.opened = false
	---The mouse button held to move the view: where the mouse and the view were then, and whether it has been moved far enough for a drag.
	---@type {mouseX: number, mouseY: number, x: number, y: number, moved: boolean}?
	self.drag = nil
end

---Sets the size of what is shown at the scale 1.
---@param w number The width, in pixels.
---@param h number The height, in pixels.
function SchematicView:setSize(w, h)
	self.w, self.h = w, h
end

---Places what is shown when it is shown for the first time: in the top left corner, at the given scale or at a smaller one if it would not fit.
---@param scale number The scale.
function SchematicView:open(scale)
	if self.opened then
		return
	end
	self.opened = true
	self.scale = math.min(scale, (self:getFit()))
	self.x, self.y = SchematicView.MARGIN, 0
end

---Returns the position of the top left corner of what is shown within the window, in whole pixels, so that it stays sharp.
---@return integer, integer
function SchematicView:getPos()
	return math.floor(SchematicView.area.x + self.x + 0.5), math.floor(SchematicView.area.y + self.y + 0.5)
end

---Returns the position within the window of the given point of what is shown.
---@param x number The position at the scale 1, in pixels.
---@param y number
---@return number, number
function SchematicView:toWindow(x, y)
	local viewX, viewY = self:getPos()
	return viewX + x * self.scale, viewY + y * self.scale
end

---Returns the position within what is shown, at the scale 1, of the given point of the window.
---@param x number The position within the window, in pixels.
---@param y number
---@return number, number
function SchematicView:fromWindow(x, y)
	local viewX, viewY = self:getPos()
	return (x - viewX) / self.scale, (y - viewY) / self.scale
end

---Moves the view with the mouse if its button is held (see `:startDrag()`), and keeps a part of what is shown in the area,
---also when the window or what is shown gets smaller.
---@param mouseX number
---@param mouseY number
function SchematicView:update(mouseX, mouseY)
	local drag = self.drag
	if drag then
		local dx, dy = mouseX - drag.mouseX, mouseY - drag.mouseY
		drag.moved = drag.moved or math.max(math.abs(dx), math.abs(dy)) >= SchematicView.DRAG_DISTANCE
		if drag.moved then
			self.x, self.y = drag.x + dx, drag.y + dy
		end
	end
	self:keepVisible()
end

---Moves the view so that a part of what is shown is in the area, if there is none, see `MIN_VISIBLE`.
---@private
function SchematicView:keepVisible()
	local area = SchematicView.area
	local w, h = self.w * self.scale, self.h * self.scale
	local visibleW, visibleH = math.min(SchematicView.MIN_VISIBLE, w, area.w), math.min(SchematicView.MIN_VISIBLE, h, area.h)
	self.x = _Utils.clamp(self.x, visibleW - w, area.w - visibleW)
	self.y = _Utils.clamp(self.y, visibleH - h, area.h - visibleH)
end

---Starts moving the view with the mouse, whose button has just been pressed at the given point.
---@param mouseX number
---@param mouseY number
function SchematicView:startDrag(mouseX, mouseY)
	self.drag = {mouseX = mouseX, mouseY = mouseY, x = self.x, y = self.y, moved = false}
end

---Ends moving the view with the mouse. Returns whether it was a click: the button was pressed over this view and the mouse has not been moved.
---@return boolean
function SchematicView:endDrag()
	local clicked = self.drag ~= nil and not self.drag.moved
	self.drag = nil
	return clicked
end

---Zooms in or out so that the given point of the window still shows the same place.
---@param steps number By how many steps of the scale: positive values zoom in, negative ones zoom out.
---@param x number? The position of the point within the window, the center of the area by default.
---@param y number?
function SchematicView:zoom(steps, x, y)
	local area = SchematicView.area
	local pointX, pointY = x and x - area.x or area.w / 2, y and y - area.y or area.h / 2
	local scale = _Utils.clamp(self.scale + steps * SchematicView.SCALE_STEP, SchematicView.MIN_SCALE, SchematicView.MAX_SCALE)
	local ratio = scale / self.scale
	local previousX, previousY = self.x, self.y
	self.x, self.y = pointX - (pointX - self.x) * ratio, pointY - (pointY - self.y) * ratio
	self.scale = scale
	self:keepVisible()
	if self.drag then
		-- The view goes on being moved from where it is now.
		self.drag.x, self.drag.y = self.drag.x + self.x - previousX, self.drag.y + self.y - previousY
	end
end

---Returns the largest scale at which the whole of what is shown fits into the area without going under the pane in its corner, and the size
---of the part of the area it fits into, from its top left corner: the one above the pane or the one on the left of it.
---If it does not fit at the smallest scale, that one is returned.
---@return number scale
---@return number width
---@return number height
function SchematicView:getFit()
	local area = SchematicView.area
	local scaleAbove = self:getFitScale(area.w, area.h - area.cornerH)
	local scaleLeft = self:getFitScale(area.w - area.cornerW, area.h)
	if scaleLeft > scaleAbove then
		return scaleLeft, area.w - area.cornerW, area.h
	end
	return scaleAbove, area.w, area.h - area.cornerH
end

---Returns the largest scale, in whole steps, at which the whole of what is shown fits into the given size, or the smallest one if none does.
---@private
---@param w number The width, in pixels.
---@param h number The height, in pixels.
---@return number
function SchematicView:getFitScale(w, h)
	local scale = math.min(w / math.max(self.w, 1), h / math.max(self.h, 1))
	scale = math.floor(scale / SchematicView.SCALE_STEP) * SchematicView.SCALE_STEP
	return _Utils.clamp(scale, SchematicView.MIN_SCALE, SchematicView.MAX_SCALE)
end

---Shows the whole of what is shown, as large as it fits, in the center of the free part of the area, see `:getFit()`.
function SchematicView:fit()
	local scale, w, h = self:getFit()
	self.scale = scale
	self.x, self.y = (w - self.w * scale) / 2, (h - self.h * scale) / 2
	self.drag = nil
	self:keepVisible()
end

---Moves the view so that the given rectangle of what is shown is in the center of the area, unless it can be seen already.
---@param x number The position of the rectangle at the scale 1, in pixels.
---@param y number
---@param w number
---@param h number
function SchematicView:show(x, y, w, h)
	local area = SchematicView.area
	local x1, y1 = self.x + x * self.scale, self.y + y * self.scale
	local x2, y2 = x1 + w * self.scale, y1 + h * self.scale
	local inside = x1 >= 0 and y1 >= 0 and x2 <= area.w and y2 <= area.h
	local covered = x2 > area.w - area.cornerW and y2 > area.h - area.cornerH
	if inside and not covered then
		return
	end
	self.x, self.y = area.w / 2 - (x + w / 2) * self.scale, area.h / 2 - (y + h / 2) * self.scale
	self:keepVisible()
end

return SchematicView
