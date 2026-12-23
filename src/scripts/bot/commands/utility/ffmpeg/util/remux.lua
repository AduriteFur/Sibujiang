local command = {
    Name = "remux",
    Display = "ffmpeg_remux",
    Desc = "remuxes a video without re-encoding THIS IS SIMPLE REMUXING",
    Permission = 32768,
    Enabled = true,
    CommSide = "slash",

    args = {
        {
            Name = "attachment",
            Display = "attachment",
            Desc = "the video to remux",
            Type = _G.tam.Enums.ArgumentType.ATTACHMENT,
            Required = true
        },
        {
            Name = "verbose",
            Display = "Verbose",
            Desc = "whether the result should be sent publicly",
            Type = _G.tam.Enums.ArgumentType.BOOLEAN,
            Required = true
        }
    }
}

local rootUtils = require("src.scripts.utils.rootUtils")
local ffmpeg = rootUtils.resolvePath(tam.config.CONF.paths.Apps.ffmpeg)

local function Quote(str)
    return "'" .. tostring(str):gsub("'", "'\\''") .. "'"
end

local function ReadFile(path)
    local file = io.open(path, "r")
    if not file then
        return nil
    end

    local content = file:read("*a")
    file:close()

    return content
end

local function Download(url, path)
    local cmd = table.concat({
        "curl",
        "-fLsS",
        "--max-time", "120",
        "-o", Quote(path),
        Quote(url)
    }, " ")

    return os.execute(cmd)
end

function command.init(interaction, l, args)
    local attachment = args.attachment
    local ephemeral = not args.verbose

    if not ffmpeg then
        return interaction:reply("ffmpeg wasnt added into the config somehow please configure that", true)
    end

    if type(attachment) ~= "table"
        or type(attachment.url) ~= "string" then
        return interaction:reply("invaild attachment somehow", true)
    end

    interaction:replyDeferred(ephemeral)

    local temp = os.tmpname()
    os.remove(temp)

    local filename = attachment.filename or "video"
    local extension = filename:match("%.([^%.]+)$") or "mkv"

    local input = temp .. ".input"
    local output = temp .. "." .. extension
    local stderr = temp .. ".err"

    local success = Download(attachment.url, input)

    if not success then
        os.remove(input)
        return interaction:reply("failed to get attachment", ephemeral)
    end

    local cmd = table.concat({
        Quote(ffmpeg),
        "-y",
        "-i", Quote(input),
        "-map", "0",
        "-c", "copy",
        "-movflags", "+faststart",
        Quote(output),
        "2>", Quote(stderr)
    }, " ")

    local result, reason, code = os.execute(cmd)

    local err = ReadFile(stderr)

    if not result or (type(code) == "number" and code ~= 0) then
        os.remove(input)
        os.remove(output)
        os.remove(stderr)

        return interaction:reply(
            "Remux failed.\n```" ..
            tostring(err or reason or "unknown err"):sub(1, 1500) ..
            "```",
            ephemeral
        )
    end

    local file = io.open(output, "rb")

    if not file then
        os.remove(input)
        os.remove(output)
        os.remove(stderr)

        return interaction:reply("remux'd file couldnt be opened", ephemeral)
    end

    file:close()

    local ok, response = pcall(function()
        return interaction:reply({
            content = "remux complete",
            file = output
        }, ephemeral)
    end)

    os.remove(input)
    os.remove(output)
    os.remove(stderr)

    if not ok then
        print("remux'd upload failed: " .. tostring(response))
    end
end

return command
