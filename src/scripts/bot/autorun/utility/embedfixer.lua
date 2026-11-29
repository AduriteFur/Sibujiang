local Event = {
    Name = "embedfixup",
    Desc = "fixes up embeds",
    --eventType = "dbg",
    Enabled = true,
}

local tam = _G.tam
local client = tam.client

-- table for link fixers
local fixers = {
    ["tiktok.com"] = "tnktok.com",
    ["reddit.com"] = "rxddit.com",
    ["://x.com"] = "://www.fixupx.com",
    ["twitter.com"] = "fxtwitter.com",
    ["instagram.com"] = "kkinstagram.com",
    ["bsky.app"] = "fxbsky.app",
    ["pixiv.net"] = "phixiv.net",
    ["tumblr.com"] = "tpmblr.com",
    ["twitch.tv"] = "fxtwitch.seria.moe",
    ["threads.net"] = "fixthreads.net",
    ["furaffinity.net"] = "xfuraffinity.net",
    ["deviantart.com"] = "fixdeviantart.com",
}

local function fixLinks(content)
    local changed = false

    for i, v in pairs(fixers) do
        local pattern = i:gsub("%.", "%%.")
        local fixed, count = content:gsub(pattern, v)

        if count > 0 then
            content = fixed
            changed = true
        end
    end

    return content, changed
end

local function handleReaction(msg, userId)
    if not msg then return end
    if msg.author.id ~= client.user.id then return end

    local reference = msg.referencedMessage
    if not reference then return end
    if userId ~= reference.author.id then return end

    msg:delete()
end

client:on("messageCreate", function(message)
    if message.author.bot then return end

    local content, changed = fixLinks(message.content)

    if changed then
        local sent = message.channel:send {
            content = content,
            reference = {
                message = message,
                mention = false,
            }
        }

        if sent then sent:addReaction("❌") end
    end
end)

client:on("reactionAdd", function(reaction, userId)
    if reaction.emojiName ~= "❌" then return end
    handleReaction(reaction.message, userId)
end)

client:on("reactionAddUncached", function(channel, messageId, hash, userId)
    if hash ~= "❌" then return end

    local msg = channel:getMessage(messageId)
    handleReaction(msg, userId)
end)

return Event
