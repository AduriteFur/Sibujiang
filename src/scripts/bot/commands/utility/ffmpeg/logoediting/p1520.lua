local command = {
    Name = "p1520",
    Display = "ffmpeg_preview1520_v7",
    Desc = "adds the P1520 V7 effect to a piece of media",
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
        },
        {
            Name = "s",
            Display = "Start Offset",
            Desc = "starting offset in seconds (default: 0)",
            Type = _G.tam.Enums.ArgumentType.NUMBER,
            Required = false
        },
        {
            Name = "e",
            Display = "Segment Duration",
            Desc = "base segment duration in seconds (default: 1.2)",
            Type = _G.tam.Enums.ArgumentType.NUMBER,
            Required = false
        }
    }
}

local multipitchURL = "https://file.garden/aTXso15ukD3mnuPI/multipitch"
local displacementMapURL = "https://file.garden/aTXso15ukD3mnuPI/tv_sim_displacement_map.mov"

local function Quote(str)
    return "'" .. tostring(str):gsub("'", "'\\''") .. "'"
end

local function ReadFile(path)
    local file = io.open(path, "rb")
    if not file then
        return nil
    end

    local content = file:read("*a")
    file:close()
    return content
end

local function WriteFile(path, content)
    local file, err = io.open(path, "wb")
    if not file then
        return false, err
    end

    local ok, writeError = file:write(content)
    file:close()

    if not ok then
        return false, writeError
    end

    return true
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

-- P1520 V7 render pipeline. All intermediate files live in the isolated
-- workspace; the only external executable is the downloaded multipitch tool.
local PIPELINE = [==[
set -Eeuo pipefail

INPUT="$1"
MAP="$2"
MULTIPITCH="$3"
OUTPUT="$4"
S="$5"
E="$6"
OUT_W="$7"
OUT_H="$8"
HAS_AUDIO="$9"

BASE_W=640
BASE_H=360
T="$E"
T2="$(awk -v e="$E" 'BEGIN { printf "%.4f", e / 2 }')"
T3="$(awk -v e="$E" 'BEGIN { printf "%.4f", e / 4 }')"
T4="$(awk -v e="$E" 'BEGIN { printf "%.4f", e / 8 }')"
T5="$(awk -v e="$E" 'BEGIN { printf "%.4f", e / 16 }')"

ff() {
    command ffmpeg -hide_banner -loglevel error -nostdin -y "$@"
}

for binary in ffmpeg magick awk; do
    if ! command -v "$binary" >/dev/null 2>&1; then
        echo "Required program is missing: ${binary}" >&2
        exit 20
    fi
done

if [[ ! -x "$MULTIPITCH" ]]; then
    echo "The downloaded multipitch executable is missing or not executable." >&2
    exit 21
fi

if [[ ! -s "$MAP" ]]; then
    echo "The TV displacement map is missing or empty." >&2
    exit 22
fi

# Normalize source dimensions, frame rate, and audio format so every AVI
# remains compatible with the later concat-demuxer stages.
if [[ "$HAS_AUDIO" == "1" ]]; then
    ff -stream_loop -1 -i "$INPUT" \
        -ss "$S" -t "$T" \
        -map 0:v:0 -map 0:a:0 \
        -vf "fps=30,scale=${BASE_W}:${BASE_H},setsar=1,format=yuv420p" \
        -af "aresample=44100,aformat=sample_fmts=s16:channel_layouts=stereo" \
        -r 30 -c:v utvideo -pix_fmt yuv420p \
        -c:a pcm_s16le -ar 44100 -ac 2 0.avi
else
    ff -stream_loop -1 -i "$INPUT" \
        -f lavfi -i "anullsrc=channel_layout=stereo:sample_rate=44100" \
        -ss "$S" -t "$T" \
        -map 0:v:0 -map 1:a:0 \
        -vf "fps=30,scale=${BASE_W}:${BASE_H},setsar=1,format=yuv420p" \
        -r 30 -c:v utvideo -pix_fmt yuv420p \
        -c:a pcm_s16le -ar 44100 -ac 2 0.avi
fi

# Generate each HSL Hald CLUT once. The percentages match the V7 expressions.
make_lut() {
    local name="$1"
    local modulation="$2"
    magick hald:4 -define modulate:colorspace=hsl \
        -modulate "$modulation" "$name"
}

make_lut lut_hue125.ppm '100,100,125'
make_lut lut_hue200.ppm '100,100,200'
make_lut lut_neutral.ppm '0,0,100'
make_lut lut_hue170.ppm '100,100,170'
make_lut lut_hue204.ppm '100,100,204'
make_lut lut_hue112_5.ppm '100,100,112.5'
make_lut lut_hue220.ppm '100,100,220'
make_lut lut_hue166_6.ppm '100,130,166.6'

# Common encode settings for every intermediate AVI.
encode_args=(-r 30 -c:v utvideo -pix_fmt yuv420p \
    -c:a pcm_s16le -ar 44100 -ac 2)

render_video() {
    local input="$1"
    local output="$2"
    local duration="$3"
    local filter="$4"
    local args=(-i "$input" -map 0:v:0 -map 0:a:0)

    if [[ -n "$filter" ]]; then
        args+=(-vf "$filter")
    fi
    if [[ -n "$duration" ]]; then
        args+=(-t "$duration")
    fi

    ff "${args[@]}" "${encode_args[@]}" "$output"
}

extract_audio() {
    local input="$1"
    local output="$2"
    ff -i "$input" -map 0:a:0 -vn -c:a pcm_s16le -ar 44100 -ac 2 "$output"
}

run_multipitch() {
    local input="$1"
    local output="$2"
    local pitch="$3"
    local bungee_args="${4:-chunk=32000 flush=1000}"

    "$MULTIPITCH" "$input" "$output" "$pitch" \
        --bungee-args "$bungee_args" --no-normalize

    if [[ ! -s "$output" ]]; then
        echo "multipitch did not create ${output}." >&2
        exit 23
    fi
}

mux_pitched() {
    local video="$1"
    local audio="$2"
    local output="$3"

    ff -i "$video" -i "$audio" \
        -map 0:v:0 -map 1:a:0 \
        -c:v copy -c:a pcm_s16le -ar 44100 -ac 2 \
        -shortest "$output"
}

make_effect() {
    local input="$1"
    local stem="$2"
    local duration="$3"
    local video_filter="$4"
    local pitch="$5"
    local bungee_args="${6:-chunk=32000 flush=1000}"

    render_video "$input" "${stem}v.avi" "$duration" "$video_filter"
    extract_audio "${stem}v.avi" "${stem}h.wav"
    run_multipitch "${stem}h.wav" "${stem}a.wav" "$pitch" "$bungee_args"
    mux_pitched "${stem}v.avi" "${stem}a.wav" "${stem}.avi"
}

make_displaced_video() {
    local input="$1"
    local output="$2"
    local duration="$3"
    local lut="$4"
    local graph

    graph="[0:v]scale=854:854,format=bgr32,crop=iw/2:ih:iw/2:0,split[right][tmp];[tmp]hflip[left];[left][right]hstack,format=bgr32[00];[1:v]scale=854:854,eq=contrast=0.591666:eval=frame,format=bgr32,hue=b=-0.033[x];color=c=0x808080:s=854x854,format=bgr32[y];[00][x][y]displace=edge=wrap,scale=${BASE_W}:${BASE_H},setsar=1[v];movie=${lut}[h];[v][h]haldclut,format=yuv420p[vout]"

    ff -i "$input" -stream_loop -1 -i "$MAP" \
        -filter_complex "$graph" \
        -map '[vout]' -map 0:a:0 -t "$duration" \
        "${encode_args[@]}" "$output"
}

write_concat_list() {
    local list="$1"
    shift
    : > "$list"
    local item
    for item in "$@"; do
        printf "file '%s'\n" "$item" >> "$list"
    done
}

concat_avi() {
    local list="$1"
    local output="$2"
    shift 2

    write_concat_list "$list" "$@"
    ff -f concat -safe 0 -i "$list" \
        -map 0:v:0 -map 0:a:0 \
        "${encode_args[@]}" "$output"
}

# 1: untouched source segment.
render_video 0.avi 1.avi "$T" ""

# 2: HSL Hald CLUT, then +1 semitone.
make_effect 0.avi 2 "$T" \
    "movie=lut_hue125.ppm,[in]haldclut,format=yuv420p" \
    1

# 3a: mirrored TV-displacement composite, Hald grade, then -2 semitones.
make_displaced_video 0.avi 3av.avi "$T4" lut_hue200.ppm
extract_audio 3av.avi 3ah.wav
run_multipitch 3ah.wav 3aa.wav -2
mux_pitched 3av.avi 3aa.wav 3a.avi

# 3b: grayscale channel curves, then +5 semitones.
FILTER_3B="format=gray,curves=r='0/1 0.5/1 1/0':g='0/0.3607843137254902 0.5/1 1/0.047058823529411764':b='0/0 0.5/1 1/0.8235294117647058',format=yuv420p"
make_effect 0.avi 3b "$T4" "$FILTER_3B" 5

# 3c: neutral/monochrome Hald pass. V7 generates the pitch file but then
# deliberately maps silence into the finished 3c segment; that behavior stays.
make_effect 0.avi 3c "$T4" \
    "movie=lut_neutral.ppm,[in]haldclut,format=yuv420p" \
    0 'chunk=32768 flush=1000 instrumentation=1'
ff -i 3cv.avi -f lavfi -i "anullsrc=r=44100:cl=stereo" \
    -map 0:v:0 -map 1:a:0 -c:v copy -c:a pcm_s16le \
    -ar 44100 -ac 2 -shortest 3c-silent.avi
mv 3c-silent.avi 3c.avi

# 4a-4c: graded, inverted, and flipped quarter-duration effects.
make_effect 0.avi 4a "$T4" \
    "movie=lut_hue125.ppm,[in]haldclut,format=yuv420p" 1
make_effect 0.avi 4b "$T4" \
    "movie=lut_hue125.ppm,[in]haldclut,negate,format=yuv420p,hflip" 8
make_effect 0.avi 4c "$T4" \
    "movie=lut_hue170.ppm,[in]haldclut,format=yuv420p,hflip,vflip" 3

concat_avi list_3.txt 3.avi \
    3a.avi 3b.avi 3c.avi 3a.avi 3b.avi 3c.avi 3a.avi 3b.avi

# 4d-4h: inverted/flipped variants at quarter and sixteenth durations.
make_effect 0.avi 4d "$T4" \
    "movie=lut_hue170.ppm,[in]haldclut,negate,format=yuv420p,vflip" 10
make_effect 0.avi 4e "$T5" \
    "movie=lut_hue170.ppm,[in]haldclut,format=yuv420p" 3
make_effect 0.avi 4f "$T5" \
    "movie=lut_hue170.ppm,[in]haldclut,negate,format=yuv420p,hflip" 10
make_effect 0.avi 4g "$T5" \
    "movie=lut_hue170.ppm,[in]haldclut,format=yuv420p,hflip,vflip" 3
make_effect 0.avi 4h "$T5" \
    "movie=lut_hue170.ppm,[in]haldclut,negate,format=yuv420p,vflip" 10

concat_avi list_4.txt 4.avi \
    4a.avi 4b.avi 4a.avi 4b.avi \
    4e.avi 4f.avi 4g.avi 4h.avi \
    4e.avi 4f.avi 4g.avi 4h.avi

# 5a/5b: multi-pitch clusters over inverted and normal hue-204 material.
make_effect 0.avi 5a "$T2" \
    "movie=lut_hue204.ppm,[in]haldclut,negate,format=yuv420p" \
    '-13.480,-6.480,0.520,7.520,14.520'
make_effect 0.avi 5b "$T2" \
    "movie=lut_hue204.ppm,[in]haldclut,format=yuv420p" \
    '0.520,7.520,14.520,21.520,28.520'
concat_avi list_5.txt 5.avi 5a.avi 5b.avi

# 6: hue-112.5 grade and horizontal flip, +2 semitones.
make_effect 5.avi 6 "$T" \
    "movie=lut_hue112_5.ppm,[in]haldclut,format=yuv420p,hflip" 2

# 7: three-way Hald split, channel-curve alpha mask, and +1 semitone.
FILTER_7="movie=lut_hue220.ppm,[in]haldclut,split=3[a][b][t];[a]format=gray,curves=r='0.25/0 0.4/0.592156862745098 0.45/0.9019607843137255 0.5/0 0.55/1 0.65/0':g='0.25/0 0.4/0.23137254901960785 0.45/0.9254901960784314 0.5/0 0.55/1 0.65/0':b='0.25/0 0.4/0 0.45/0.9254901960784314 0.5/0 0.55/1 0.65/0'[aa];[b]format=gray,curves=all='0.25/0 0.4/1 0.45/1 0.5/0 0.55/1 0.65/0'[bb];[aa][bb]alphamerge[c];[t][c]overlay,format=yuv420p[v]"
render_video 5.avi 7v.avi "$T" "$FILTER_7"
extract_audio 7v.avi 7h.wav
run_multipitch 7h.wav 7a.wav 1
mux_pitched 7v.avi 7a.wav 7.avi

# 8: HSL grade, animated geometric distortion, horizontal flip, +3 semitones.
FILTER_8="movie=lut_hue166_6.ppm,[in]haldclut,format=yuv444p16le,scale=640:640,geq='p(X-((sin((T*5*0+(0))+(Y/H)*(PI*0)))*(-600*0)),Y-((sin((T*5*0+(2.692))+(X/W)*(PI*6.09)))*(-600*0.018)))',scale=${BASE_W}:${BASE_H},setsar=1,format=yuv420p,hflip"
make_effect 5.avi 8 "$T" "$FILTER_8" 3

# 9: second TV-displacement composite, hue-200 Hald grade, -2 semitones.
make_displaced_video 5.avi 9v.avi "$T" lut_hue200.ppm
extract_audio 9v.avi 9h.wav
run_multipitch 9h.wav 9a.wav -2
mux_pitched 9v.avi 9a.wav 9.avi

# Final 12-part order from P1520 V7. The repeated 5/7/8 segments are intentional.
write_concat_list list_final.txt \
    1.avi 2.avi 3.avi 4.avi 5.avi 6.avi \
    7.avi 8.avi 9.avi 5.avi 7.avi 8.avi

ff -f concat -safe 0 -i list_final.txt \
    -map 0:v:0 -map 0:a:0 \
    -vf "fps=30,scale=${OUT_W}:${OUT_H}:flags=lanczos,setsar=1,format=yuv420p" \
    -c:v libx264 -preset medium -crf 18 \
    -c:a aac -b:a 192k -ar 44100 -ac 2 \
    -movflags +faststart "$OUTPUT"

if [[ ! -s "$OUTPUT" ]]; then
    echo "The final P1520 output file was not created." >&2
    exit 24
fi
]==]

function command.init(interaction, l, args)
    args = args or {}

    local attachment = args.attachment
    local ephemeral = args.verbose ~= true

    local startOffset = tonumber(args.s) or 0
    local segmentDuration = tonumber(args.e) or 1.2

    if startOffset ~= startOffset or segmentDuration ~= segmentDuration
        or startOffset == math.huge or segmentDuration == math.huge
        or startOffset == -math.huge or segmentDuration == -math.huge
        or startOffset < 0 or segmentDuration <= 0 then
        return interaction:reply(
            "Start offset must be non-negative and duration must be positive.",
            ephemeral
        )
    end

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
        print("[P1520] Failed to defer interaction: " .. tostring(deferError))
        return
    end

    local temp = os.tmpname()
    os.remove(temp)

    local workDir = temp .. "_p1520"
    local inputDir = workDir .. "/input"
    local inputPath = workDir .. "/input.media"
    local outputPath = workDir .. "/preview1520.mp4"
    local mapPath = workDir .. "/tvsim.mov"
    local multipitchPath = inputDir .. "/multipitch"
    local pipelinePath = workDir .. "/pipeline.sh"

    local dimensionsFile = workDir .. "/dimensions.txt"
    local audioFile = workDir .. "/audio.txt"
    local curlLog = workDir .. "/curl.log"
    local probeLog = workDir .. "/probe.log"
    local pipelineLog = workDir .. "/pipeline.log"

    local function Fail(message)
        Cleanup(workDir)

        local ok, err = pcall(function()
            interaction:reply(message, ephemeral)
        end)

        if not ok then
            print("[P1520] Failed to send error response: " .. tostring(err))
        end
    end

    local madeDir, mkdirError = RunCommand(
        "mkdir -p -- " .. Quote(workDir) .. " " .. Quote(inputDir)
    )

    if not madeDir then
        return Fail("Could not create the temporary workspace.\n```"
            .. tostring(mkdirError) .. "```")
    end

    local function Download(url, path, label)
        local downloadCommand = table.concat({
            "curl -fL --retry 3",
            "--connect-timeout 15",
            "--max-time 180",
            "--silent --show-error",
            "-o", Quote(path),
            "--", Quote(url),
            "2>", Quote(curlLog)
        }, " ")

        local downloaded, downloadError = RunCommand(downloadCommand)

        if not downloaded or not FileExists(path) then
            return false,
                "Could not download " .. label .. ".\n```"
                .. Tail(ReadFile(curlLog) or downloadError, 1600)
                .. "```"
        end

        return true
    end

    local mapDownloaded, mapError = Download(
        displacementMapURL,
        mapPath,
        "the TV displacement map"
    )

    if not mapDownloaded then
        return Fail(mapError)
    end

    local multipitchDownloaded, multipitchError = Download(
        multipitchURL,
        multipitchPath,
        "the P1520 multipitch executable"
    )

    if not multipitchDownloaded then
        return Fail(multipitchError)
    end

    local chmodOK, chmodError = RunCommand(
        "chmod 700 -- " .. Quote(multipitchPath)
    )

    if not chmodOK then
        return Fail("Could not prepare the multipitch executable.\n```"
            .. tostring(chmodError) .. "```")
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
            .. Tail(ReadFile(curlLog) or downloadError, 1600)
            .. "```"
        )
    end

    local probeDimensions = table.concat({
        "ffprobe -v error",
        "-select_streams v:0",
        "-show_entries stream=width,height",
        "-of default=noprint_wrappers=1",
        Quote(inputPath),
        ">", Quote(dimensionsFile),
        "2>", Quote(probeLog)
    }, " ")

    local probed, probeError = RunCommand(probeDimensions)

    if not probed then
        return Fail(
            "FFprobe couldn't read the uploaded video.\n```"
            .. Tail(ReadFile(probeLog) or probeError, 1600)
            .. "```"
        )
    end

    local dimensions = ReadFile(dimensionsFile) or ""
    local sourceWidth = tonumber(dimensions:match("width=(%d+)"))
    local sourceHeight = tonumber(dimensions:match("height=(%d+)"))

    if not sourceWidth or not sourceHeight then
        return Fail("The uploaded file doesn't contain a readable video stream.")
    end

    local function Even(value)
        return math.max(2, math.floor(value / 2 + 0.5) * 2)
    end

    local outputWidth = Even(sourceWidth)
    local outputHeight = Even(sourceHeight)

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
            .. Tail(ReadFile(probeLog) or audioError, 1600)
            .. "```"
        )
    end

    local hasAudio = (ReadFile(audioFile) or ""):match("%S") ~= nil

    local wrotePipeline, pipelineWriteError = WriteFile(pipelinePath, PIPELINE)

    if not wrotePipeline then
        return Fail("Could not write the P1520 pipeline.\n```"
            .. tostring(pipelineWriteError) .. "```")
    end

    local pipelineCommand = table.concat({
        "cd", Quote(workDir), "&&",
        "bash", Quote(pipelinePath),
        Quote(inputPath),
        Quote(mapPath),
        Quote(multipitchPath),
        Quote(outputPath),
        Quote(string.format("%.6f", startOffset)),
        Quote(string.format("%.6f", segmentDuration)),
        Quote(tostring(outputWidth)),
        Quote(tostring(outputHeight)),
        Quote(hasAudio and "1" or "0"),
        "> /dev/null 2>", Quote(pipelineLog)
    }, " ")

    local rendered, renderError = RunCommand(pipelineCommand)

    if not rendered or not FileExists(outputPath) then
        return Fail(
            "P1520 V7 rendering failed.\n```"
            .. Tail(ReadFile(pipelineLog) or renderError, 3000)
            .. "```"
        )
    end

    local replyOK, replyError = pcall(function()
        interaction:reply({
            content = "P1520 V7 complete.",
            file = outputPath
        }, ephemeral)
    end)

    if not replyOK then
        print("[P1520] Upload failed: " .. tostring(replyError))
    end

    Cleanup(workDir)
end

return command
