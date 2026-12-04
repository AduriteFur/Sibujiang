local command = {
    Name = "p1280",
    Display = "ffmpeg_preview1280",
    Desc = "compresses the shit out of a piece of media",
    Permission = 32768,
    Enabled = true,
    CommSide = "slash",

    args = {
        {
            Name = "attachment",
            Display = "attachment",
            Desc = "the video to funk",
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

local MAP_URL = "https://file.garden/aTXso15ukD3mnuPI/tv_sim_displacement_map.mov"
local MAP_PATH = "./displacemaps/tvsimulator.mov"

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

local function FileSize(path)
    local file = io.open(path, "rb")
    if not file then
        return nil
    end

    local size = file:seek("end")
    file:close()

    return size
end

local function FileExists(path)
    local size = FileSize(path)
    return size ~= nil and size > 0
end

local function RunCommand(cmd)
    local called, success, reason, code = pcall(os.execute, cmd)

    if not called then
        return false, tostring(success)
    end

    if success == true or success == 0 then
        return true
    end

    return false, tostring(reason or success)
        .. " (exit code: " .. tostring(code or "?") .. ")"
end

local function Tail(str, limit)
    if not str then
        return "No error output available."
    end

    if #str > limit then
        return str:sub(-limit)
    end

    return str
end

local function IsDiscordAttachmentURL(url)
    if type(url) ~= "string" then
        return false
    end

    local validHost =
        url:match("^https://cdn%.discordapp%.com/")
        or url:match("^https://media%.discordapp%.net/")

    local validPath =
        url:match("/attachments/")
        or url:match("/ephemeral%-attachments/")

    return validHost ~= nil and validPath ~= nil
end

local function IsSupportedVideo(attachment)
    local filename = tostring(attachment.filename or "")
    local contentType = tostring(attachment.content_type or "")

    local extension = filename:match("%.([%w]+)$")
    extension = extension and extension:lower()

    local extensions = {
        mp4 = true,
        mov = true,
        qt = true,
        webm = true,
        m4v = true,
        mkv = true,
        avi = true,
        mpg = true,
        mpeg = true,
        wmv = true,
        mxf = true
    }

    return extensions[extension] == true
        or contentType:match("^video/") ~= nil
end

local function Cleanup(path)
    if path then
        os.execute("rm -rf -- " .. Quote(path))
    end
end

local filterComplexbak = [[
[0:v]scale=@WIDTH@:@HEIGHT@:flags=lanczos,setsar=1,split=12[vin0][vin1][vin2][vin3][vin4][vin5][vin6][vin7][vin8][vin9][vin10][vin11];
[@AUDIO@]asplit=12[ain0][ain1][ain2][ain3][ain4][ain5][ain6][ain7][ain8][ain9][ain10][ain11];

[vin0]trim=start=0:duration=1,setpts=PTS-STARTPTS,setsar=1[v0];
[ain0]atrim=start=0:duration=1,asetpts=PTS-STARTPTS,aresample=48000[a0];

[vin1]trim=start=0:duration=1,setpts=PTS-STARTPTS,hue=h=21.6,eq=brightness=0.15:saturation=1.3,setsar=1[v1];
[ain1]atrim=start=0:duration=1,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*1.059463,aresample=48000,atempo=0.943874[a1];

[vin2]trim=start=0:duration=1,setpts=PTS-STARTPTS,hue=h=180,eq=brightness=0.22:gamma=1.30:saturation=1.25,crop=iw/2:ih:iw/2:0,split=2[m2a][m2b];
[m2a]hflip[m2flip];
[m2flip][m2b]hstack=inputs=2,setsar=1,format=bgr32[v2base];

[1:v]fps=30,setpts=PTS-STARTPTS,scale=@WIDTH@:@HEIGHT@:flags=bilinear,eq=contrast=0.4,hue=b=-0.033,format=bgr32[dispX];
nullsrc=size=@WIDTH@x@HEIGHT@:rate=30,format=rgb24,geq=r=128:g=128:b=128,format=bgr32[dispY];

[v2base][dispX][dispY]displace=edge=wrap,format=yuv420p[v2wave];

nullsrc=size=@HALFWIDTH@x@HALFHEIGHT@:rate=30,trim=duration=1,format=gray,geq=lum='if(gt(random(1),0.9997),255,0)',scale=@WIDTH@:@HEIGHT@:flags=neighbor,format=rgb24,colorkey=black:0.01:0.0,colorchannelmixer=aa=0.85[spec2];

[v2wave][spec2]overlay=shortest=1,setsar=1[v2];

[ain2]atrim=start=0:duration=1,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*0.890899,aresample=48000,atempo=1.122462[a2];

[vin3]trim=start=0:duration=1,setpts=PTS-STARTPTS,hue=h=21.6,eq=brightness=0.15:saturation=1.3,setsar=1[v3];
[ain3]atrim=start=0:duration=1,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*1.059463,aresample=48000,atempo=0.943874[a3];

[vin4]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,setsar=1[v4];
[ain4]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000[a4];

[vin5]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,hue=h=21.6,eq=brightness=0.15:saturation=1.3,hflip,setsar=1[v5];
[ain5]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*1.122462,aresample=48000,atempo=0.890899[a5];

[vin6]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,hue=h=70,eq=brightness=0.22:gamma=1.30:saturation=1.25,setsar=1[v6];
[ain6]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*1.059463,aresample=48000,atempo=0.943874[a6];

[vin7]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,hue=h=90,eq=brightness=0.22:gamma=1.25:saturation=1.35,hflip,setsar=1[v7];
[ain7]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*1.189207,aresample=48000,atempo=0.840896[a7];

[vin8]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,hue=h=180,eq=brightness=0.22:gamma=1.30:saturation=1.25,setsar=1[v8];
[ain8]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*0.890899,aresample=48000,atempo=1.122462[a8];

[vin9]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,hflip,setsar=1[v9];
[ain9]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000[a9];

[vin10]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,hue=h=54,eq=brightness=0.15:saturation=1.3,setsar=1[v10];
[ain10]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*1.059463,aresample=48000,atempo=0.943874[a10];

[vin11]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,hue=h=90,eq=brightness=0.22:gamma=1.25:saturation=1.35,hflip,setsar=1[v11];
[ain11]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*1.189207,aresample=48000,atempo=0.840896[a11];

[v0][a0][v1][a1][v2][a2][v3][a3][v4][a4][v5][a5][v6][a6][v7][a7][v8][a8][v9][a9][v10][a10][v11][a11]concat=n=12:v=1:a=1[vcat][acat];

[vcat]fps=30,format=yuv420p[vout];
[acat]anull[aout]
]]

local filterComplex = [[
[0:v]scale=@WIDTH@:@HEIGHT@:flags=lanczos,setsar=1,split=12[vin0][vin1][vin2][vin3][vin4][vin5][vin6][vin7][vin8][vin9][vin10][vin11];
[@AUDIO@]asplit=12[ain0][ain1][ain2][ain3][ain4][ain5][ain6][ain7][ain8][ain9][ain10][ain11];

[vin0]trim=start=0:duration=1,setpts=PTS-STARTPTS,setsar=1[v0];
[ain0]atrim=start=0:duration=1,asetpts=PTS-STARTPTS,aresample=48000[a0];

[vin1]trim=start=0:duration=1,setpts=PTS-STARTPTS,hue=h=21.6,eq=brightness=0.15:saturation=1.3,setsar=1[v1];
[ain1]atrim=start=0:duration=1,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*1.059463,aresample=48000,atempo=0.943874[a1];

[vin2]trim=start=0:duration=1,setpts=PTS-STARTPTS,hue=h=180,eq=brightness=0.22:gamma=1.30:saturation=1.25,crop=iw/2:ih:iw/2:0,split=2[m2a][m2b];
[m2a]hflip[m2flip];
[m2flip][m2b]hstack=inputs=2,setsar=1,format=bgr32[v2base];

[1:v]fps=30,setpts=PTS-STARTPTS,scale=@WIDTH@:@HEIGHT@:flags=bilinear,eq=contrast=0.4,hue=b=-0.033,format=bgr32[dispX];
nullsrc=size=@WIDTH@x@HEIGHT@:rate=30,format=rgb24,geq=r=128:g=128:b=128,format=bgr32[dispY];

[v2base]scale=@WIDTH@:@HEIGHT@:flags=bilinear,setsar=1,format=bgr32[v2fixed];
[dispX]scale=@WIDTH@:@HEIGHT@:flags=bilinear,setsar=1,format=bgr32[dispXfixed];
[dispY]scale=@WIDTH@:@HEIGHT@:flags=bilinear,setsar=1,format=bgr32[dispYfixed];

[v2fixed][dispXfixed][dispYfixed]displace=edge=wrap,format=yuv420p[v2wave];

nullsrc=size=@HALFWIDTH@x@HALFHEIGHT@:rate=30,trim=duration=1,format=gray,geq=lum='if(gt(random(1),0.9997),255,0)',scale=@WIDTH@:@HEIGHT@:flags=neighbor,format=rgb24,colorkey=black:0.01:0.0,colorchannelmixer=aa=0.85[spec2];

[v2wave][spec2]overlay=shortest=1,setsar=1[v2];

[ain2]atrim=start=0:duration=1,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*0.890899,aresample=48000,atempo=1.122462[a2];

[vin3]trim=start=0:duration=1,setpts=PTS-STARTPTS,hue=h=21.6,eq=brightness=0.15:saturation=1.3,setsar=1[v3];
[ain3]atrim=start=0:duration=1,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*1.059463,aresample=48000,atempo=0.943874[a3];

[vin4]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,setsar=1[v4];
[ain4]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000[a4];

[vin5]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,hue=h=21.6,eq=brightness=0.15:saturation=1.3,hflip,setsar=1[v5];
[ain5]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*1.122462,aresample=48000,atempo=0.890899[a5];

[vin6]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,hue=h=70,eq=brightness=0.22:gamma=1.30:saturation=1.25,setsar=1[v6];
[ain6]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*1.059463,aresample=48000,atempo=0.943874[a6];

[vin7]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,hue=h=90,eq=brightness=0.22:gamma=1.25:saturation=1.35,hflip,setsar=1[v7];
[ain7]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*1.189207,aresample=48000,atempo=0.840896[a7];

[vin8]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,hue=h=180,eq=brightness=0.22:gamma=1.30:saturation=1.25,setsar=1[v8];
[ain8]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*0.890899,aresample=48000,atempo=1.122462[a8];

[vin9]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,hflip,setsar=1[v9];
[ain9]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000[a9];

[vin10]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,hue=h=54,eq=brightness=0.15:saturation=1.3,setsar=1[v10];
[ain10]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*1.059463,aresample=48000,atempo=0.943874[a10];

[vin11]trim=start=0:duration=0.5,setpts=PTS-STARTPTS,hue=h=90,eq=brightness=0.22:gamma=1.25:saturation=1.35,hflip,setsar=1[v11];
[ain11]atrim=start=0:duration=0.5,asetpts=PTS-STARTPTS,aresample=48000,asetrate=48000*1.189207,aresample=48000,atempo=0.840896[a11];

[v0][a0][v1][a1][v2][a2][v3][a3][v4][a4][v5][a5][v6][a6][v7][a7][v8][a8][v9][a9][v10][a10][v11][a11]concat=n=12:v=1:a=1[vcat][acat];

[vcat]fps=30,format=yuv420p[vout];
[acat]anull[aout]
]]

function command.init(interaction, l, args)
    args = args or {}

    local attachment = args.attachment
    local ephemeral = args.verbose ~= true

    if type(attachment) ~= "table" then
        return interaction:reply("Please attach a video.", ephemeral)
    end

    local attachmentURL = attachment.url or attachment.proxy_url

    if not IsDiscordAttachmentURL(attachmentURL) then
        return interaction:reply("Invalid Discord attachment URL.", ephemeral)
    end

    if not IsSupportedVideo(attachment) then
        return interaction:reply(
            "Unsupported file. Please attach a video.",
            ephemeral
        )
    end

    local deferOK, deferError = pcall(
        interaction.replyDeferred,
        interaction,
        ephemeral
    )

    if not deferOK then
        print("[P1280] Failed to defer interaction: " .. tostring(deferError))
        return
    end

    local temp = os.tmpname()
    os.remove(temp)

    local workDir = temp .. "_p1280"

    local inputPath = workDir .. "/input.media"
    local outputPath = workDir .. "/preview_1280.mp4"

    local mapTemp = workDir .. "/tvsimulator.mov"

    local dimensionsFile = workDir .. "/dimensions.txt"
    local audioFile = workDir .. "/audio.txt"

    local curlLog = workDir .. "/curl.log"
    local probeLog = workDir .. "/probe.log"
    local ffmpegLog = workDir .. "/ffmpeg.log"

    local function Fail(message)
        Cleanup(workDir)

        local ok, err = pcall(function()
            interaction:reply(message, ephemeral)
        end)

        if not ok then
            print("[P1280] Failed to send error response: " .. tostring(err))
        end
    end

    local madeDir, mkdirError = RunCommand(
        "mkdir -p -- " .. Quote(workDir) .. " './displacemaps'"
    )

    if not madeDir then
        return Fail("Could not create the temporary workspace.\n```"
            .. tostring(mkdirError) .. "```")
    end

    if not FileExists(MAP_PATH) then
        local mapCommand = table.concat({
            "curl -fL --retry 3",
            "--connect-timeout 15",
            "--max-time 180",
            "--silent --show-error",
            "-o", Quote(mapTemp),
            "--", Quote(MAP_URL),
            "2>", Quote(curlLog)
        }, " ")

        local downloaded, downloadError = RunCommand(mapCommand)

        if not downloaded or not FileExists(mapTemp) then
            return Fail(
                "Could not download the TV displacement map.\n```"
                .. Tail(ReadFile(curlLog) or downloadError, 1200)
                .. "```"
            )
        end

        local moved, moveError = RunCommand(
            "mv -f -- " .. Quote(mapTemp) .. " " .. Quote(MAP_PATH)
        )

        if not moved then
            return Fail("Could not install the TV displacement map.\n```"
                .. tostring(moveError) .. "```")
        end
    end

    local downloadCommand = table.concat({
        "curl -fL --retry 3",
        "--connect-timeout 15",
        "--max-time 180",
        "--silent --show-error",
        "-o", Quote(inputPath),
        "--", Quote(attachmentURL),
        "2>", Quote(curlLog)
    }, " ")

    local downloaded, downloadError = RunCommand(downloadCommand)

    if not downloaded or not FileExists(inputPath) then
        return Fail(
            "Could not download the uploaded video.\n```"
            .. Tail(ReadFile(curlLog) or downloadError, 1200)
            .. "```"
        )
    end

    local probeDimensions = table.concat({
        "ffprobe -v error",
        "-select_streams v:0",
        "-show_entries stream=width,height,sample_aspect_ratio",
        "-of default=noprint_wrappers=1",
        Quote(inputPath),
        ">", Quote(dimensionsFile),
        "2>", Quote(probeLog)
    }, " ")

    local probed, probeError = RunCommand(probeDimensions)

    if not probed then
        return Fail(
            "FFprobe couldn't read the uploaded video.\n```"
            .. Tail(ReadFile(probeLog) or probeError, 1200)
            .. "```"
        )
    end

    local dimensions = ReadFile(dimensionsFile) or ""

    local sourceWidth = tonumber(dimensions:match("width=(%d+)"))
    local sourceHeight = tonumber(dimensions:match("height=(%d+)"))

    if not sourceWidth or not sourceHeight then
        return Fail("The uploaded file doesn't contain a readable video stream.")
    end

    local sarNum, sarDen = dimensions:match(
        "sample_aspect_ratio=(%d+):(%d+)"
    )

    sarNum = tonumber(sarNum) or 1
    sarDen = tonumber(sarDen) or 1

    if sarDen == 0 then
        sarNum, sarDen = 1, 1
    end

    local function Even(value)
        return math.max(2, math.floor(value / 2 + 0.5) * 2)
    end

    local width = Even(sourceWidth * sarNum / sarDen)
    local height = Even(sourceHeight)

    local probeAudio = table.concat({
        "ffprobe -v error",
        "-select_streams a:0",
        "-show_entries stream=index",
        "-of csv=p=0",
        Quote(inputPath),
        ">", Quote(audioFile),
        "2>", Quote(probeLog)
    }, " ")

    local audioProbed, audioError = RunCommand(probeAudio)

    if not audioProbed then
        return Fail(
            "Couldn't inspect the uploaded video's audio.\n```"
            .. Tail(ReadFile(probeLog) or audioError, 1200)
            .. "```"
        )
    end

    local hasAudio = (ReadFile(audioFile) or ""):match("%S") ~= nil

    local audioInput = hasAudio and "0:a" or "2:a"

    local graph = filterComplex
        :gsub("@WIDTH@", tostring(width))
        :gsub("@HEIGHT@", tostring(height))
        :gsub("@HALFWIDTH@", tostring(math.max(2, math.floor(width / 2))))
        :gsub("@HALFHEIGHT@", tostring(math.max(2, math.floor(height / 2))))
        :gsub("@AUDIO@", audioInput)

    local ffmpegInputs = table.concat({
        "-i", Quote(inputPath),
        "-stream_loop", "-1",
        "-i", Quote(MAP_PATH)
    }, " ")

    if not hasAudio then
        ffmpegInputs = ffmpegInputs
            .. " -f lavfi -i "
            .. Quote("anullsrc=channel_layout=stereo:sample_rate=48000")
    end

    local ffmpegCommand = table.concat({
        "ffmpeg -hide_banner -nostdin -y",
        ffmpegInputs,
        "-filter_complex", Quote(graph),
        "-map", Quote("[vout]"),
        "-map", Quote("[aout]"),
        "-c:v libx264",
        "-crf 18",
        "-preset medium",
        "-pix_fmt yuv420p",
        "-c:a aac",
        "-b:a 192k",
        "-movflags +faststart",
        Quote(outputPath),
        ">", "/dev/null",
        "2>", Quote(ffmpegLog)
    }, " ")

    local rendered, renderError = RunCommand(ffmpegCommand)

    if not rendered or not FileExists(outputPath) then
        return Fail(
            "Preview1280 rendering failed.\n```"
            .. Tail(ReadFile(ffmpegLog) or renderError, 1500)
            .. "```"
        )
    end

    local replyOK, replyError = pcall(function()
        interaction:reply({
            content = "Preview1280 complete.",
            file = outputPath
        }, ephemeral)
    end)

    if not replyOK then
        print("[P1280] Upload failed: " .. tostring(replyError))
    end

    Cleanup(workDir)
end

return command
