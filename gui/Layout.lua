---Where an element is placed in its parent, see `GuiLayout`.
local Layout = {}

---Where an element is placed in its parent, in units of the grid of the interface (see `GuiRoot.unit`):
---- `left`, `top`, `right`, `bottom`: the distance from that edge of the parent,
---- `width`, `height`: the size of the element.
---
---On each axis: an element with both edges given is stretched between them; with one edge, it has its size from that edge; with neither,
---it is centered if `center` is set, and otherwise starts at the left (top) edge. Without its size, it takes the whole width (height)
---of the parent. Each value may be fractional, e.g. to match a size in pixels at the current scale.
---@alias GuiLayout {left: number?, top: number?, right: number?, bottom: number?, width: number?, height: number?, center: boolean?}

---Returns the start and the size of an element on one axis, in pixels.
---@param start number? The distance from the start edge, in units.
---@param finish number? The distance from the end edge, in units.
---@param size number? The size, in units.
---@param center boolean? Whether the element is centered when no edge is given.
---@param parentStart number The start of the parent, in pixels.
---@param parentSize number The size of the parent, in pixels.
---@param unit number The size of a unit, in pixels.
---@return number, number
function Layout.placeAxis(start, finish, size, center, parentStart, parentSize, unit)
	local position, length
	if start and finish then
		position = parentStart + start * unit
		length = parentSize - (start + finish) * unit
	elseif start then
		length = size and size * unit or parentSize - start * unit
		position = parentStart + start * unit
	elseif finish then
		length = size and size * unit or parentSize - finish * unit
		position = parentStart + parentSize - finish * unit - length
	else
		length = size and size * unit or parentSize
		position = center and parentStart + (parentSize - length) / 2 or parentStart
	end
	-- Whole pixels, so that the edges stay sharp; the end is rounded, not the size, so that neighbors meet.
	local first = math.floor(position + 0.5)
	local last = math.floor(position + math.max(length, 0) + 0.5)
	return first, last - first
end

---Returns the rectangle of an element placed in the given rectangle of its parent, in pixels: x, y, width and height.
---@param layout GuiLayout Where the element is placed.
---@param px number The left edge of the parent.
---@param py number The top edge of the parent.
---@param pw number The width of the parent.
---@param ph number The height of the parent.
---@param unit number The size of a unit, in pixels.
---@return number, number, number, number
function Layout.place(layout, px, py, pw, ph, unit)
	local x, w = Layout.placeAxis(layout.left, layout.right, layout.width, layout.center, px, pw, unit)
	local y, h = Layout.placeAxis(layout.top, layout.bottom, layout.height, layout.center, py, ph, unit)
	return x, y, w, h
end

return Layout
