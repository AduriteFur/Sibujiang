local command = {
    Name = "compress",
    Display = "ffmpeg_compress",
    Desc = "compresses media to a target filesize using FFmpeg",
    Permission = 32768,
    Enabled = true,
    CommSide = "slash",

    args = {
        {
            Name = "attachment",
            Display = "attachment",
            Desc = "the video to compress",
            Type = _G.tam.Enums.ArgumentType.ATTACHMENT,
            Required = true
        },
        {
            Name = "filesize",
            Display = "filesize",
            Desc = "the target filesize (e.g. 8MB)",
            Type = _G.tam.Enums.ArgumentType.STRING,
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

local tam = _G.tam

local function quote(str)
    return "'" .. tostring(str):gsub("'", "'\\''") .. "'"
end

local function filesizeToBytes(size)
    local amount, unit = tostring(size):match("^%s*(%d+%.?%d*)%s*([%a]*)%s*$")

    if not amount then
        return nil
    end

    amount = tonumber(amount)
    unit = unit:upper()

    local multipliers = {
        B = 1,
        KB = 1000,
        MB = 1000000,
        GB = 1000000000,

        KIB = 1024,
        MIB = 1048576,
        GIB = 1073741824
    }

    local multiplier = multipliers[unit]

    if not multiplier then
        return nil
    end

    return math.floor(amount * multiplier)
end

local function execute(cmd)
    local result = os.execute(cmd)

    return result == true or result == 0
end

local function cleanup(files)
    for _, path in ipairs(files) do
        os.remove(path)
    end
end

function command.init(interaction, l, args)
    local ephemeral = not args.verbose

    local attachment = args.attachment
    local url = attachment and (attachment.url or attachment.proxy_url)

    if not url then
        return interaction:reply("Invalid attachment.", true)
    end

    local targetSize = filesizeToBytes(args.filesize)

    if not targetSize or targetSize <= 0 then
        return interaction:reply(
            "Invalid filesize. Examples: `8MB`, `500KB`, `12MiB`.",
            true
        )
    end

    local ffmpeg = tam.config.ffmpeg or "/src/bin/ffmpeg"

    local input = os.tmpname() .. ".mp4"
    local output = os.tmpname() .. ".mp4"
    local passlog = os.tmpname()

    local temporaryFiles = {
        input,
        output,
        passlog,
        passlog .. "-0.log",
        passlog .. "-0.log.mbtree"
    }

    interaction:replyDeferred(ephemeral)

    local downloaded = execute(
        "curl -fLsS --retry 3 " ..
        quote(url) ..
        " -o " .. quote(input)
    )

    if not downloaded then
        cleanup(temporaryFiles)
        return interaction:reply("Failed to download the attachment.", ephemeral)
    end

    local pipe = io.popen(
        quote(ffmpeg) ..
        " -hide_banner -i " .. quote(input) ..
        " 2>&1"
    )

    if not pipe then return end

    local metadata = pipe:read("*a")
    pipe:close()

    local hours, minutes, seconds = metadata:match(
        "Duration:%s*(%d+):(%d+):(%d+%.?%d*)"
    )

    if not hours then
        cleanup(temporaryFiles)
        return interaction:reply("Could not determine video duration.", ephemeral)
    end

    local duration =
        tonumber(hours) * 3600 +
        tonumber(minutes) * 60 +
        tonumber(seconds)

    if duration <= 0 then
        cleanup(temporaryFiles)
        return interaction:reply("Invalid video duration.", ephemeral)
    end

    local totalBitrate = (targetSize * 8 / duration) * 0.94
    local audioBitrate = 96000
    local videoBitrate = math.floor(totalBitrate - audioBitrate)

    if videoBitrate < 80000 then
        cleanup(temporaryFiles)
        return interaction:reply(
            "Target filesize is too small for this video's duration.",
            ephemeral
        )
    end

    local firstPass = execute(
        quote(ffmpeg) ..
        " -y -i " .. quote(input) ..
        " -c:v libx264" ..
        " -b:v " .. videoBitrate ..
        " -pass 1" ..
        " -passlogfile " .. quote(passlog) ..
        " -an -f null /dev/null"
    )

    if not firstPass then
        cleanup(temporaryFiles)
        return interaction:reply("FFmpeg's first pass failed.", ephemeral)
    end

    local secondPass = execute(
        quote(ffmpeg) ..
        " -y -i " .. quote(input) ..
        " -c:v libx264" ..
        " -b:v " .. videoBitrate ..
        " -pass 2" ..
        " -passlogfile " .. quote(passlog) ..
        " -c:a aac -b:a " .. audioBitrate ..
        " -movflags +faststart " ..
        quote(output)
    )

    if not secondPass then
        cleanup(temporaryFiles)
        return interaction:reply("FFmpeg's second pass failed.", ephemeral)
    end

    local file = io.open(output, "rb")

    if not file then
        cleanup(temporaryFiles)
        return interaction:reply("Could not access the compressed video.", ephemeral)
    end

    local actualSize = file:seek("end")
    file:close()

    local response = interaction:reply({
        content = string.format(
            "Compression complete!\nTarget: `%.2f MB`\nActual: `%.2f MB`\nVideo bitrate: `%d kbps`",
            targetSize / 1000000,
            actualSize / 1000000,
            videoBitrate / 1000
        ),
        file = output
    }, ephemeral)

    cleanup(temporaryFiles)

    return response
end

return command
