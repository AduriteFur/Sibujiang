local command = {
    Name = "rbxpull",
    Display = "rbx_pull",
    Desc = "[LOG INTO ROBLOX!!] exports Roblox clothing as an image",
    Permission = 49152,
    Enabled = false,
    CommSide = "slash",

    args = {
        {
            Name = "url",
            Display = "asset",
            Desc = "the primary url / id to export",
            Type = _G.tam.Enums.ArgumentType.STRING,
            Required = true
        },
        {
            Name = "verbose",
            Display = "Verbose",
            Desc = "if the thing should be posted publicly",
            Type = _G.tam.Enums.ArgumentType.BOOLEAN,
            Required = true,
        }
    }
}

local rbxutil = require("src.scripts.api.rbx")
local http = require("coro-http")

local cooldowns = {}
local cooldown = 5

-- if you selfhost ur own roblox exporter remove this
-- csdev's endpoint doesnt really like other people using it so it returns denied!
local endpoint = "https://thecsdev.com/tool/roblox-tools/api-s/rcd-image/?asset_id=%s"

function command.init(interaction, l, args)
    local userId = interaction.user.id
    local currentTime = os.time()

    local lastUsed = cooldowns[userId] or 0
    local remaining = cooldown - (currentTime - lastUsed)

    if remaining > 0 then
        return interaction:reply(
            "woah jackass slow down there pal! wait  " .. remaining .. " seconds.",
            true
        )
    end

    local id, err = rbxutil.resolve(args.url)

    if not id then
        return interaction:reply(
            "invaild asset URL or ID: " .. tostring(err),
            true
        )
    end

    local url = string.format(endpoint, id)

    local res, body = http.request("GET", url)

    if not res then
        return interaction:reply("Failed to contact the clothing exporter.", true)
    end

    if res.code ~= 200 then
        local errors = {
            [403] = "roblox denied access to the asset or the endpoint didnt like it!",
            [404] = "asset could not be found",
            [429] = "rate limited!",
            [502] = "servers returned an unexpected response"
        }

        return interaction:reply(
            errors[res.code] or ("exporter returned HTTP " .. tostring(res.code)),
            true
        )
    end

    cooldowns[userId] = currentTime

    interaction:reply(
        "exported asset:\n" .. url,
        not args.verbose
    )
end

return command
