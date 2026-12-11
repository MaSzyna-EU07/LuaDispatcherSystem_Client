local Class = require("lua.core.class")

---@class ProjectManager : Class
---@overload fun(): ProjectManager
local ProjectManager = Class:derive("ProjectManager")

function ProjectManager:new()
    
end

---The end of the name of the file of the timetables of a project, next to it (see `Project:getTimetablesPath()`): such a file is no project.
ProjectManager.TIMETABLES_SUFFIX = "_timetables"

---Returns the list of project names: the files of JSON in the directory of the projects, without the files of their timetables.
---@return string[]
function ProjectManager:getProjectList()
    local names = {}
    for i, file in ipairs(_Utils.getDirListing("projects", "file", ".json")) do
        local name = file:sub(1, file:len() - 5)
        if name:sub(-#ProjectManager.TIMETABLES_SUFFIX) ~= ProjectManager.TIMETABLES_SUFFIX then
            table.insert(names, name)
        end
    end
    return names
end

return ProjectManager