local http = require("coro-http")
local json = require("json")

local command = {
    Name = "quote",
    Display = "fun_quote",
    Desc = "random quote from an api",
    Permission = 0,
    Enabled = true,
    CommSide = "slash",
    args = {}
}

local userCooldowns = {}
local apicdset = 0
local cachedQuote = nil

local usercd = 10
local apicd = 3

function command.init(interaction)
    local userId = interaction.user.id
    local now = os.time()

    if userCooldowns[userId] and now - userCooldowns[userId] < usercd then
        return interaction:reply({
            content = "yo FUCKING WAIT DIPSHIT.",
            ephemeral = true
        })
    end

    local data = cachedQuote

    if not data or now - apicdset >= apicd then
        if now - apicdset < apicd then
            data = cachedQuote
        else
            apicdset = now

            local success, response, body = pcall(
                http.request,
                "GET",
                "https://dummyjson.com/quotes/random"
            )

            if success and response and response.code == 200 then
                local decoded, result = pcall(json.decode, body)

                if decoded and result and result.quote and result.author then
                    cachedQuote = result
                    data = result
                end
            end
        end
    end

    if not data then
        return interaction:reply({
            content = "cant fetch a quote sorry bradar.",
            ephemeral = true
        })
    end

    userCooldowns[userId] = now

    return interaction:reply(
        "\"" .. data.quote .. "\"\n-" .. data.author
    )
end

return command
