local rbx_api = {}

local tinytoml = require("tinytoml")

local rbxtoken = tinytoml.parse("src/config/tokens.toml").bot.API.rbx

rbx_api.urls = {
    main = "roblox.com",
    delivery = "https://assetdelivery.%s/v1/asset/%s",
    catalog = "https://catalog.%s/v1/bundles/%s/details"
}

function rbx_api.resolve(input)
    input = tostring(input or "")

    local id = input:match("[?&]id=(%d+)")
        or input:match("^id://(%d+)$")
        or input:match("^asset://(%d+)$")
        or input:match("^rbxassetid://(%d+)$")
        or input:match("/catalog/(%d+)")
        or input:match("/library/(%d+)")
        or input:match("/store/asset/(%d+)")

    if id then
        return id, "asset"
    end

    local bundle_id = input:match("/bundles/(%d+)")

    if bundle_id then
        return bundle_id, "bundle"
    end

    if input:match("^%d+$") then
        return input, "asset"
    end

    return nil, "malformed or unknown id / url"
end

function rbx_api.returnDelivery(input)
    local id, assetType = rbx_api.resolve(input)

    if not id then
        return nil, assetType
    end

    if assetType ~= "asset" then
        return nil, "unsupported asset type"
    end

    return string.format(
        "https://assetdelivery.roblox.com/v1/asset/?id=%s",
        id
    )
end

return rbx_api
