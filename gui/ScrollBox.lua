local Element = require("gui.Element")
local Layout = require("gui.Layout")

---A container scrolling its children up and down: they are placed by their layouts in its content, as high as their lowest bottom
---(see `:getContentHeight()`), and cut to the container. A scroll bar on the right, shown only when the content does not fit, is drawn
---with the slices `scrollbar_track`, `scrollbar_thumb`, `scrollbar_thumb_hover` and `scrollbar_thumb_pressed` (while it is dragged). The wheel anywhere over the container scrolls it,
---the thumb can be dragged, and a click on the track scrolls by a page. An element of it getting the focus is scrolled into view.
---@class GuiScrollBox : GuiElement
---@overload fun(layout: GuiLayout?): GuiScrollBox
local ScrollBox = Element:derive("GuiScrollBox")

---How far the wheel scrolls at a time, in units.
ScrollBox.WHEEL_STEP = 3
---The width of the scroll bar, in units.
ScrollBox.BAR_WIDTH = 0.75

---Creates a container.
---@param layout GuiLayout? Where it is placed.
function ScrollBox:new(layout)
	Element.new(self, layout)
	self.clip = true
	---How far the content has been scrolled down, in pixels.
	self.scroll = 0
	---The height of the content, in pixels, found by the layout.
	self.contentHeight = 0
	---The width of the scroll bar, in pixels, or 0 when it is not shown, found by the layout.
	self.barWidth = 0
	---Where the thumb has been taken when it is being dragged, from its top, in pixels.
	---@type number?
	self.dragOffset = nil
	self.hovered = false
	---The slice of the background, if any, e.g. `"panel"`.
	---@type string?
	self.style = nil
	---The space between the edges and the content and the scroll bar, in pixels of the images, e.g. for the frame of the background:
	---at the scale of the images on the screen (see `GuiTheme.getPixelScale()`).
	self.paddingPixels = 0
	---That space in pixels on the screen, found by the layout. The children are cut to the container without it.
	self.clipInset = 0
end

---Returns the rectangle of the container without its padding, in pixels: where the content and the scroll bar are.
---@return number, number, number, number
function ScrollBox:getInner()
	local p = self.clipInset
	return self.x + p, self.y + p, math.max(self.w - p * 2, 0), math.max(self.h - p * 2, 0)
end

---Returns the height of the content, in pixels: the lowest bottom of the children, each of its own height, or of the height of the content
---of a child which has one (e.g. `GuiStack`), at least the height of the container.
---@param unit number The size of a unit, in pixels.
---@return number
function ScrollBox:getContentHeight(unit)
	local bottom = 0
	for i, child in ipairs(self.children) do
		if child.visible then
			local layout = child.layout
			local height = child.getContentHeight and child:getContentHeight(unit) or (layout.height or 1) * unit
			bottom = math.max(bottom, (layout.top or 0) * unit + height)
		end
	end
	return bottom
end

---Returns the farthest it can be scrolled, in pixels.
---@return number
function ScrollBox:getMaxScroll()
	local _, _, _, h = self:getInner()
	return math.max(self.contentHeight - h, 0)
end

---Scrolls to the given position, kept within the content.
---@param scroll number The position, in pixels from the top.
function ScrollBox:setScroll(scroll)
	local clamped = math.floor(math.max(0, math.min(scroll, self:getMaxScroll())) + 0.5)
	if clamped ~= self.scroll then
		self.scroll = clamped
		self:invalidate()
	end
end

---@param unit number
function ScrollBox:layoutChildren(unit)
	local root = self:getRoot()
	self.clipInset = self.paddingPixels * (root and root:getPixelScale() or 1)
	local x, y, w, h = self:getInner()
	self.contentHeight = self:getContentHeight(unit)
	self.barWidth = self.contentHeight > h and math.floor(ScrollBox.BAR_WIDTH * unit + 0.5) or 0
	self.scroll = math.max(0, math.min(self.scroll, self:getMaxScroll()))
	local width = w - self.barWidth
	local height = math.max(self.contentHeight, h)
	local margin = self:getChildMargin()
	for i, child in ipairs(self.children) do
		child.x, child.y, child.w, child.h = Layout.place(child.layout, x, y - self.scroll, width, height, unit)
		if child.getContentHeight and not child.layout.height then
			child.h = child:getContentHeight(unit)
		end
		Element.applyChildMargin(child, margin)
	end
end

---Returns the rectangle of the thumb of the scroll bar, in pixels, or `nil` if it is not shown.
---@return {x: number, y: number, w: number, h: number}?
function ScrollBox:getThumb()
	if self.barWidth == 0 then
		return nil
	end
	local ix, iy, iw, ih = self:getInner()
	local h = math.max(math.floor(ih * ih / self.contentHeight), self.barWidth)
	local max = self:getMaxScroll()
	local y = iy + (max > 0 and math.floor((ih - h) * self.scroll / max + 0.5) or 0)
	return {x = ix + iw - self.barWidth, y = y, w = self.barWidth, h = h}
end

---Scrolls so that the given descendant is within the container.
---@param element GuiElement The element.
function ScrollBox:scrollIntoView(element)
	local _, y, _, h = self:getInner()
	if element.y < y then
		self:setScroll(self.scroll - (y - element.y))
	elseif element.y + element.h > y + h then
		self:setScroll(self.scroll + (element.y + element.h - y - h))
	end
end

---@param dx number
---@param dy number
function ScrollBox:onWheel(dx, dy)
	if self:getMaxScroll() == 0 then
		-- Nothing to scroll: an outer container may scroll.
		return nil
	end
	local root = self:getRoot()
	local unit = root and root.unit or 20
	self:setScroll(self.scroll - dy * ScrollBox.WHEEL_STEP * unit)
	return true
end

---@param x number
---@param y number
---@param button integer
function ScrollBox:onMousePressed(x, y, button)
	local thumb = self:getThumb()
	if button ~= 1 or not thumb or x < thumb.x then
		return true
	end
	if y >= thumb.y and y < thumb.y + thumb.h then
		self.dragOffset = y - thumb.y
	elseif y < thumb.y then
		self:setScroll(self.scroll - select(4, self:getInner()))
	else
		self:setScroll(self.scroll + select(4, self:getInner()))
	end
	return true
end

---@param x number
---@param y number
function ScrollBox:onDrag(x, y)
	local thumb = self:getThumb()
	if not self.dragOffset or not thumb then
		return nil
	end
	local _, iy, _, ih = self:getInner()
	local track = ih - thumb.h
	if track > 0 then
		self:setScroll((y - self.dragOffset - iy) / track * self:getMaxScroll())
	end
	return true
end

---Returns the names of the slices of the background, the one wanted first, or `nil` for none: the one of its style.
---@param root GuiRoot
---@return string[]?
function ScrollBox:getSliceNames(root)
	return self.style and {self.style} or nil
end

function ScrollBox:onPressEnd()
	self.dragOffset = nil
end

function ScrollBox:onMouseEnter()
	self.hovered = true
end

function ScrollBox:onMouseLeave()
	self.hovered = false
end

---@param root GuiRoot
function ScrollBox:draw(root)
	local names = self:getSliceNames(root)
	if names then
		root.theme:drawSlice(names, self.x, self.y, self.w, self.h, root:getPixelScale())
	end
	local thumb = self:getThumb()
	if not thumb then
		return
	end
	local pixelScale = root:getPixelScale()
	local _, iy, _, ih = self:getInner()
	root.theme:drawSlice({"scrollbar_track"}, thumb.x, iy, thumb.w, ih, pixelScale)
	root.theme:drawSlice(self:getThumbSliceNames(root.mouseX, root.mouseY), thumb.x, thumb.y, thumb.w, thumb.h, pixelScale)
end

---Returns the names of the slices of the thumb, the one wanted first: pressed while it is dragged, or under the mouse at the given point.
---@param mx number The position of the mouse.
---@param my number
---@return string[]
function ScrollBox:getThumbSliceNames(mx, my)
	local thumb = self:getThumb()
	if self.dragOffset then
		return {"scrollbar_thumb_pressed", "scrollbar_thumb_hover", "scrollbar_thumb"}
	elseif thumb and mx >= thumb.x and mx < thumb.x + thumb.w and my >= thumb.y and my < thumb.y + thumb.h then
		return {"scrollbar_thumb_hover", "scrollbar_thumb"}
	end
	return {"scrollbar_thumb"}
end

return ScrollBox
