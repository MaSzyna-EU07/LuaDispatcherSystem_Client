local Class = require("lua.core.class")

---The pictures of the vehicles seen from their sides, which the starter of the simulator shows, read from the folder of the simulator
---(see `VehicleCatalog`) when they are first needed.
---@class VehiclePictures : Class
---@overload fun(): VehiclePictures
local VehiclePictures = Class:derive("VehiclePictures")

---Creates the pictures, none of them read yet.
function VehiclePictures:new()
	---The pictures read, by their paths, `false` for the ones which are not there.
	---@type table<string, love.Image|false>
	self.images = {}
end

---Returns the picture of the given path, or `nil` if it is not there or cannot be read.
---@param path string The path in the folder of the simulator.
---@return love.Image?
function VehiclePictures:getImage(path)
	if self.images[path] == nil then
		self.images[path] = false
		local contents = _VehicleCatalog:readFile(path, true)
		if contents then
			local success, image = pcall(love.graphics.newImage, love.filesystem.newFileData(contents, path))
			if success then
				image:setFilter("nearest", "nearest")
				self.images[path] = image
			end
		end
	end
	return self.images[path] or nil
end

---Returns the picture of the given vehicle, or the one of its kind or of an unknown vehicle if it has none of its own, or `nil` if none of these
---is there. The front of the vehicle is on the left.
---@param vehicle TrainsetVehicle The vehicle.
---@return love.Image?
function VehiclePictures:get(vehicle)
	for i, path in ipairs(_VehicleCatalog:getPicturePaths(vehicle)) do
		local image = self:getImage(path)
		if image then
			return image
		end
	end
	return nil
end

return VehiclePictures
