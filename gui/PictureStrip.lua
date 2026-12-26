local Element = require("gui.Element")
local Widgets = require("gui.Widgets")

---A picture of an item of a list: the ID of the item, its image, its width in pixels of the images, whether it is mirrored, the text shown when
---there is no image, its tip, and whether it stands apart from the next one.
---@alias GuiPictureItem {id: string, image: love.Image?, width: number, mirrored: boolean, text: string, tip: string?, apart: boolean}

---The pictures of the items of a list in a row, e.g. of the vehicles of a train, selected together with its rows: a click on a picture does what
---one on the row does, also with Ctrl and Shift. The pictures are drawn at a whole scale, on a common ground. When they do not fit, they are scrolled
---by the wheel, and by the scroll bar under them, whose thumb can be dragged, and a click beside it scrolls by a page.
---@class GuiPictureStrip : GuiElement
---@overload fun(layout: GuiLayout?, list: GuiList): GuiPictureStrip
local PictureStrip = Element:derive("GuiPictureStrip")

---The height of the pictures, in pixels of the images.
PictureStrip.PICTURE_HEIGHT = 30
---The space under the pictures, for the marks of the ones selected and the scroll bar, and the height of the bar, in pixels of the images.
PictureStrip.GROUND, PictureStrip.BAR_HEIGHT = 11, 7
---The space between the pictures which stand apart, in pixels of the images.
PictureStrip.GAP = 8
---How far the wheel scrolls at a time, in pixels of the images.
PictureStrip.WHEEL_STEP = 80

---A picture of a strip, see `GuiPictureStrip`.
---@class GuiPicture : GuiElement
---@overload fun(strip: GuiPictureStrip, item: GuiPictureItem): GuiPicture
local Picture = Element:derive("GuiPicture")

---Creates a picture.
---@param strip GuiPictureStrip The strip.
---@param item GuiPictureItem The item.
function Picture:new(strip, item)
	Element.new(self)
	self.strip = strip
	self.item = item
	self.tip = item.tip
	self.hovered = false
end

function Picture:onMouseEnter()
	self.hovered = true
end

function Picture:onMouseLeave()
	self.hovered = false
end

function Picture:onMousePressed()
	return true
end

function Picture:onClick()
	-- Exactly `true`, as any other value does not tell that a key is pressed.
	self.strip.list:pick(self.item.id, _Utils.isCtrlPressed() == true, _Utils.isShiftPressed() == true)
	return true
end

function Picture:onDoubleClick()
	self.strip.list:select(self.item.id)
	self.strip.list:activate()
	return true
end

---@param root GuiRoot
function Picture:draw(root)
	local scale = self.strip.pictureScale
	local ground = self.y + self.h - (PictureStrip.GROUND - PictureStrip.BAR_HEIGHT) * scale
	local height = PictureStrip.PICTURE_HEIGHT * scale
	local image = self.item.image
	if image then
		love.graphics.setColor(1, 1, 1)
		love.graphics.draw(image, self.item.mirrored and self.x + self.w or self.x, ground - image:getHeight() * scale, 0, self.item.mirrored and -scale or scale, scale)
	else
		love.graphics.setColor(root.theme:getColor("scrollbar_track"))
		love.graphics.rectangle("fill", self.x + scale, ground - height, self.w - scale * 2, height)
		love.graphics.setColor(root.theme:getColor("text"))
		Widgets.drawText(root, self.item.text, self.x, ground - height, self.w, height, "center")
	end
	if self.hovered then
		love.graphics.setColor(1, 1, 1, 0.2)
		love.graphics.rectangle("fill", self.x, ground - height, self.w, height)
	end
	if self.strip.list:isSelected(self.item.id) then
		love.graphics.setColor(root.theme:getColor("focus"))
		love.graphics.rectangle("fill", self.x + scale, ground + scale, self.w - scale * 2, scale * 2)
	end
end

---Creates a strip.
---@param layout GuiLayout? Where it is placed.
---@param list GuiList The list whose items it shows.
function PictureStrip:new(layout, list)
	Element.new(self, layout)
	self.clip = true
	self.list = list
	---How far the pictures have been scrolled to the left, in pixels.
	self.scroll = 0
	---The width of all the pictures, in pixels, and the scale they are drawn at, found by the layout.
	self.contentWidth, self.pictureScale = 0, 1
	---Where the thumb of the scroll bar has been taken when it is being dragged, from its left, in pixels.
	---@type number?
	self.dragOffset = nil
	---The ID of the item scrolled into view last, and its place.
	---@type string?, integer?
	self.shownID, self.shownIndex = nil, nil
end

---Sets the items. The picture of an item which has been there before stays, as the row of a list does, see `GuiList:setItems()`.
---@param items GuiPictureItem[] The items.
function PictureStrip:setItems(items)
	local old = {}
	for i, picture in ipairs(self.children) do
		old[picture.id] = picture
	end
	local pictures = {}
	for i, item in ipairs(items) do
		local picture = old[item.id] --[[@as GuiPicture?]]
		if picture then
			old[item.id] = nil
			picture.item, picture.tip = item, item.tip
		else
			picture = Picture(self, item)
			picture.parent, picture.id = self, item.id
		end
		pictures[i] = picture
	end
	for id, picture in pairs(old) do
		picture:remove()
	end
	self.children = pictures
	self:invalidate()
end

---Scrolls to the given position, kept within the pictures.
---@param scroll number The position, in pixels from the left.
function PictureStrip:setScroll(scroll)
	local clamped = math.floor(math.max(0, math.min(scroll, self.contentWidth - self.w)))
	if clamped ~= self.scroll then
		self.scroll = clamped
		self:invalidate()
	end
end

---Scrolls the picture of the item selected last in the list into view, if it is another one than the last time, or in another place.
function PictureStrip:showSelected()
	local root = self:getRoot()
	local _, index = self.list:getItem(self.list.selected)
	local changed = self.list.selected ~= self.shownID or index ~= self.shownIndex
	self.shownID, self.shownIndex = self.list.selected, index
	local picture = index and self.children[index]
	if root and picture and changed then
		root:updateLayout()
		if picture.x < self.x then
			self:setScroll(self.scroll - (self.x - picture.x))
		elseif picture.x + picture.w > self.x + self.w then
			self:setScroll(self.scroll + (picture.x + picture.w - self.x - self.w))
		end
	end
end

---@param unit number
function PictureStrip:layoutChildren(unit)
	local root = self:getRoot()
	local fitting = math.floor(self.h / (PictureStrip.PICTURE_HEIGHT + PictureStrip.GROUND))
	self.pictureScale = math.max(1, math.min(root and root:getPixelScale() or 1, fitting))
	self.contentWidth = 0
	for i, child in ipairs(self.children) do
		local item = (child --[[@as GuiPicture]]).item
		child.x, child.y, child.w, child.h = self.contentWidth, self.y, math.floor(item.width * self.pictureScale + 0.5), self.h - PictureStrip.BAR_HEIGHT * self.pictureScale
		self.contentWidth = self.contentWidth + child.w + (item.apart and i < #self.children and PictureStrip.GAP * self.pictureScale or 0)
	end
	self.scroll = math.max(0, math.min(self.scroll, self.contentWidth - self.w))
	for i, child in ipairs(self.children) do
		child.x = self.x + child.x - self.scroll
	end
end

---@param dx number
---@param dy number
function PictureStrip:onWheel(dx, dy)
	if self.contentWidth <= self.w then
		return nil
	end
	self:setScroll(self.scroll + (dx - dy) * PictureStrip.WHEEL_STEP * self.pictureScale)
	return true
end

---Returns the rectangle of the thumb of the scroll bar, in pixels, or `nil` if all the pictures fit.
---@return {x: number, y: number, w: number, h: number}?
function PictureStrip:getThumb()
	if self.contentWidth <= self.w then
		return nil
	end
	local h = PictureStrip.BAR_HEIGHT * self.pictureScale
	local w = math.max(math.floor(self.w * self.w / self.contentWidth), h)
	return {x = self.x + math.floor((self.w - w) * self.scroll / (self.contentWidth - self.w) + 0.5), y = self.y + self.h - h, w = w, h = h}
end

---@param x number
---@param y number
---@param button integer
function PictureStrip:onMousePressed(x, y, button)
	local thumb = self:getThumb()
	if button ~= 1 or not thumb or y < thumb.y then
		return true
	end
	if x >= thumb.x and x < thumb.x + thumb.w then
		self.dragOffset = x - thumb.x
	else
		self:setScroll(self.scroll + (x < thumb.x and -self.w or self.w))
	end
	return true
end

---@param x number
---@param y number
function PictureStrip:onDrag(x, y)
	local thumb = self:getThumb()
	if not self.dragOffset or not thumb then
		return nil
	end
	if thumb.w < self.w then
		self:setScroll((x - self.dragOffset - self.x) / (self.w - thumb.w) * (self.contentWidth - self.w))
	end
	return true
end

function PictureStrip:onPressEnd()
	self.dragOffset = nil
end

---@param root GuiRoot
function PictureStrip:draw(root)
	local thumb = self:getThumb()
	if not thumb then
		return
	end
	local names = {"scrollbar_thumb"}
	if self.dragOffset then
		names = {"scrollbar_thumb_pressed", "scrollbar_thumb_hover", "scrollbar_thumb"}
	elseif root.mouseX >= thumb.x and root.mouseX < thumb.x + thumb.w and root.mouseY >= thumb.y and root.mouseY < thumb.y + thumb.h then
		names = {"scrollbar_thumb_hover", "scrollbar_thumb"}
	end
	root.theme:drawSlice({"scrollbar_track"}, self.x, thumb.y, self.w, thumb.h, self.pictureScale)
	root.theme:drawSlice(names, thumb.x, thumb.y, thumb.w, thumb.h, self.pictureScale)
end

return PictureStrip
