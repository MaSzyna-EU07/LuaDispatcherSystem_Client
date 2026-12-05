local Class = require("lua.core.class")

---@class TileList : Class
---@overload fun(): TileList
local TileList = Class:derive("TileList")

---Creates a new Tile List.
function TileList:new()
	---@type Tile[]
	self.items = {}
end

---Returns the `n`-th item, if it exists.
---@param n integer The item index.
---@return Tile?
function TileList:get(n)
	return self.items[n]
end

---Returns the items contained in this list.
---@return Tile[]
function TileList:getItems()
	return self.items
end

---Adds an item to the list.
---@param item Tile The item to be added to this list.
---@param n integer? Optional, if provided, the added tile will be `n`-th on the list.
function TileList:insert(item, n)
	table.insert(self.items, n or #self.items + 1, item)
end

---Adds an item to the list, but only if it isn't inside yet. Returns whether it has been added.
---@param item Tile The item to be added to this list.
---@param n integer? Optional, if provided, the added tile will be `n`-th on the list.
---@return boolean
function TileList:insertOnce(item, n)
	if _Utils.isValueInTable(self.items, item) then
		return false
	end
	table.insert(self.items, n or #self.items + 1, item)
	return true
end

---Removes an item from the list and returns it.
---@param n integer? The item to be removed from the list. If not specified, the last item will be removed.
---@return Tile?
function TileList:remove(n)
	return table.remove(self.items, n)
end

---Removes the first occurrence of the specified item from the list and returns it.
---@param item Tile The item to be removed.
---@return Tile?
function TileList:removeFirst(item)
	return _Utils.iTableRemoveFirstValue(self.items, item)
end

---Empties the entire list.
function TileList:empty()
	_Utils.emptyTable(self.items)
end

---Returns whether this list is empty.
---@return boolean
function TileList:isEmpty()
	return #self.items == 0
end

---Returns the amount of items in the list.
---@return integer
function TileList:size()
	return #self.items
end

---Returns whether this list contains the specified item.
---@param item Tile The item to be found.
---@return boolean
function TileList:contains(item)
	return _Utils.isValueInTable(self.items, item)
end

---Executes a function for each item in the list.
---@param f fun(item: Tile) The function to be executed.
function TileList:forEachItem(f)
	for i, item in ipairs(self.items) do
		f(item)
	end
end

---Returns a copy of this list.
---@return TileList
function TileList:copy()
	local newList = TileList()
	newList.items = _Utils.copyTable(self.items)
	return newList
end

---Sorts the items in this list using a comparison function.
---@param f fun(a: Tile, b: Tile): boolean The comparison function.
function TileList:sort(f)
	table.sort(self.items, f)
end



-- Tile-specific functions (everything above is designed to be abstracted out)

---Returns `true` if this list has at least one tile for which the given function returns `true`.
---@param predicate fun(tile: Tile): boolean The function.
---@return boolean
function TileList:hasTileWhere(predicate)
	for i, tile in ipairs(self.items) do
		if predicate(tile) then
			return true
		end
	end
	return false
end

---Returns `true` if this list has at least one track tile.
---@return boolean
function TileList:hasTrackTile()
	return self:hasTileWhere(function(tile) return tile:isTrack() end)
end

---Returns `true` if this list has at least one switch tile.
---@return boolean
function TileList:hasSwitchTile()
	return self:hasTileWhere(function(tile) return tile:isSwitch() end)
end

---Returns `true` if this list has at least one semaphore tile.
---@return boolean
function TileList:hasSemaphoreTile()
	return self:hasTileWhere(function(tile) return tile:isSemaphore() end)
end

---Returns `true` if this list has at least one exit point tile.
---@return boolean
function TileList:hasExitPointTile()
	return self:hasTileWhere(function(tile) return tile:isExitPoint() end)
end

---Returns `true` if this list has at least one blockade generator tile.
---@return boolean
function TileList:hasBlockadeGeneratorTile()
	return self:hasTileWhere(function(tile) return tile:isBlockadeGenerator() end)
end

return TileList