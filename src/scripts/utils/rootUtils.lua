--// NAME: rootUtils.lua
--// DESC: a module that has helpful tools for project root related stuff
--// AUTHOR: AduriteFur

local rootUtils = {}

function rootUtils.getRoot()
    local pipe = io.popen("realpath .")
    if pipe == nil then
        return
    end

    local root = pipe:read("*l")
    pipe:close()
    return root
end

function rootUtils.resolvePath(path)
    local root = rootUtils.getRoot()
    return root .. "/" .. path:gsub("^/+", "")
end

return rootUtils
