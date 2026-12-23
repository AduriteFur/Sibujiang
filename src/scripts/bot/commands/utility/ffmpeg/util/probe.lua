local command = {
    Name = "ffprobe",
    Display = "ffmpeg_probe",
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
local ffprobe = rootUtils.resolvePath(tam.config.CONF.paths.Apps.ffprobe)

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

-- prolly the most easiest shit of my life
function command.init(interaction, l, args)
    local input, info = os.tmpname(), os.tmpname()
    Download(args.attachment.url, input)
    os.execute(Quote(ffprobe) .. " -v quiet -show_format -show_streams " .. Quote(input) .. " > " .. Quote(info))
    local metadata = ReadFile(info)
    interaction:reply("```json\n" .. (metadata or "probe failed"):sub(1, 1900) .. "\n```", not args.verbose)
    os.remove(input)
    os.remove(info)
end

return command
