local command = {
    Name = "download",
    Display = "utility_download",
    Desc = "downloads media from a URL",
    Permission = 32768, -- for members
    Enabled = true,
    --CommType = "dbg",
    CommSide = "slash",

    args = {
        {
            Name = "url",
            Display = "url",
            Desc = "the URL of the media that you wanna download",
            Type = _G.tam.Enums.ArgumentType.STRING,
            Required = true
        },
        {
            Name = "verbose",
            Display = "Verbose",
            Desc = "if the media wants to be sent publicly or not",
            Type = _G.tam.Enums.ArgumentType.BOOLEAN,
            Required = true
        }
    }
}

local rootUtils = require("src.scripts.utils.rootUtils")
local ytdlp = rootUtils.resolvePath(tam.config.CONF.paths.Apps.ytdlp)

local linkOverrides = {
    ["v16m-default.tiktokcdn-us.com"] = {
        "www.tiktok.com",
        "www.tnktok.com"
    }
}

local function ApplyLinkOverride(url)
    local host = url:match("^https?://([^/%?#]+)")
    if not host then
        return url
    end

    host = host:lower()

    local overrides = linkOverrides[host]
    if not overrides then
        return url
    end

    return overrides[1]
end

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

function command.init(interaction, l, args)
    local url = args.url
    local ephemeral = not args.verbose

    if type(url) ~= "string"
        or not url:match("^https?://") then
        return interaction:reply("Invalid URL. Only HTTP and HTTPS URLs are supported.", true)
    end

    if not ytdlp then
        return interaction:reply("yt-dlp executable path is not configured.", true)
    end

    interaction:replyDeferred(ephemeral)
    url = ApplyLinkOverride(url)

    local temp = os.tmpname()
    os.remove(temp)

    local output = temp .. ".%(ext)s"
    local stdout = temp .. ".out"
    local stderr = temp .. ".err"

    local cmd = table.concat({
        Quote(ytdlp),
        "--no-playlist",
        "--no-progress",
        "--no-warnings",
        "--max-filesize", "35M",
        "--print", "after_move:filepath",
        "-o", Quote(output),
        Quote(url),
        ">", Quote(stdout),
        "2>", Quote(stderr)
    }, " ")

    local success, reason, code = os.execute(cmd)

    local filepath = ReadFile(stdout)
    local err = ReadFile(stderr)

    filepath = filepath and filepath:match("^%s*(.-)%s*$")

    if not success or (type(code) == "number" and code ~= 0)
        or not filepath or filepath == "" then
        os.remove(stdout)
        os.remove(stderr)

        return interaction:reply(
            "Download failed.\n```" ..
            tostring(err or reason or "Unknown error"):sub(1, 1500) ..
            "```",
            ephemeral
        )
    end

    local file = io.open(filepath, "rb")

    if not file then
        os.remove(stdout)
        os.remove(stderr)

        return interaction:reply("Downloaded file could not be opened.", ephemeral)
    end

    file:close()

    local ok, result = pcall(function()
        return interaction:reply({
            content = "Download complete.",
            file = filepath
        }, ephemeral)
    end)

    os.remove(filepath)
    os.remove(stdout)
    os.remove(stderr)

    if not ok then
        print("[DOWNLOAD] Upload failed: " .. tostring(result))
    end
end

return command
