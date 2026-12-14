local command = {
    Name = "p1280e",
    Display = "ffmpeg_preview1280_extended",
    Desc = "adds the p1280 effect to a piece of media (but with the extended version)",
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
            Desc = "starting offset in seconds (default: 1.85)",
            Type = _G.tam.Enums.ArgumentType.NUMBER,
            Required = false
        },
        {
            Name = "e",
            Display = "Segment Duration",
            Desc = "base segment duration in seconds (default: 0.85)",
            Type = _G.tam.Enums.ArgumentType.NUMBER,
            Required = false
        }
    }
}

local tv_sim_displacement_map = "https://file.garden/aTXso15ukD3mnuPI/tv_sim_displacement_map.mov"
local tv_sim_displacement_map_path = "./displacemaps/tvsimulator.mov"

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

-- This is deliberately a Bash script. Keeping the render graph here makes the
-- large FFmpeg pipeline much easier to audit than assembling dozens of shell
-- commands through Lua string concatenation.
local PIPELINE = [==[
set -Eeuo pipefail

INPUT="$1"
MAP="$2"
OUTPUT="$3"
S="$4"
E="$5"
OUT_W="$6"
OUT_H="$7"
HAS_AUDIO="$8"

BASE_W=640
BASE_H=360
T="$E"
T2="$(awk -v e="$E" 'BEGIN { printf "%.4f", e / 2 }')"
T3="$(awk -v s="$S" -v e="$E" 'BEGIN { printf "%.4f", s + e }')"
T4="$(awk -v e="$E" 'BEGIN { printf "%.4f", e / 4 }')"
T5="$(awk -v e="$E" 'BEGIN { printf "%.4f", e * 2 }')"

ff() {
    command ffmpeg -hide_banner -loglevel error -nostdin -y "$@"
}

require_filter() {
    local filter="$1"
    local filters
    filters="$(ffmpeg -hide_banner -filters 2>&1)"
    if ! grep -Eq "[[:space:]]${filter}[[:space:]]" <<< "$filters"; then
        echo "Required FFmpeg filter is unavailable: ${filter}" >&2
        exit 20
    fi
}

for binary in ffmpeg ffprobe magick awk grep; do
    if ! command -v "$binary" >/dev/null 2>&1; then
        echo "Required program is missing: ${binary}" >&2
        exit 21
    fi
done

require_filter rubberband
require_filter haldclut
require_filter displace

# A normalized, fixed-size source makes every intermediate AVI compatible
# with the later concat-demuxer stages. Silent uploads receive generated audio.
if [[ "$HAS_AUDIO" == "1" ]]; then
    ff -stream_loop -1 -i "$INPUT" \
        -ss "$S" -t "$T" \
        -map 0:v:0 -map 0:a:0 \
        -vf "fps=30,scale=${BASE_W}:${BASE_H},setsar=1" \
        -af "aresample=48000,aformat=sample_fmts=s16:channel_layouts=stereo" \
        -r 30 -pix_fmt yuv420p -c:v ffv1 -level 3 \
        -c:a pcm_s16le -ar 48000 -ac 2 0.avi
else
    ff -stream_loop -1 -i "$INPUT" \
        -f lavfi -i "anullsrc=channel_layout=stereo:sample_rate=48000" \
        -ss "$S" -t "$T" \
        -map 0:v:0 -map 1:a:0 \
        -vf "fps=30,scale=${BASE_W}:${BASE_H},setsar=1" \
        -r 30 -pix_fmt yuv420p -c:v ffv1 -level 3 \
        -c:a pcm_s16le -ar 48000 -ac 2 0.avi
fi

# ImageMagick Hald CLUTs from the original pipeline.
magick hald:4 -modulate '100,100,130' hslhue_54.ppm
magick hald:4 -modulate '100,100,200' hslhue_180.ppm
magick hald:4 -modulate '100,100,112' hslhue_21_6.ppm
magick hald:4 -modulate '100,130,160' hslhue_108_30.ppm

# Rubber Band pitch multipliers corresponding to the original 12-tone formulas.
RB_UP1='rubberband=pitch=1.05946309436:window=short:transients=mixed:detector=soft:channels=together:pitchq=consistency'
RB_DOWN2='rubberband=pitch=0.89089871814:window=short:transients=mixed:detector=soft:channels=together:pitchq=consistency'
RB_UP2='rubberband=pitch=1.12246204831:window=short:transients=smooth:detector=soft:channels=together:pitchq=consistency'
RB_UP3='rubberband=pitch=1.18920711500:window=short:transients=mixed:detector=soft:channels=together:pitchq=consistency'
RB_UP7='rubberband=pitch=1.49830707688:window=short:transients=mixed:detector=soft:channels=together:pitchq=consistency'

# All intermediate outputs carry the same video/audio formats and timing base.
encode() {
    local input="$1"
    local output="$2"
    local duration="$3"
    local video_filter="$4"
    local audio_filter="$5"
    local args=(-i "$input" -map 0:v:0 -map 0:a:0)

    if [[ -n "$video_filter" ]]; then
        args+=(-vf "$video_filter")
    fi
    if [[ -n "$audio_filter" ]]; then
        args+=(-af "$audio_filter")
    fi
    if [[ -n "$duration" ]]; then
        args+=(-t "$duration")
    fi

    args+=(-r 30 -pix_fmt yuv420p -c:v ffv1 -level 3
        -c:a pcm_s16le -ar 48000 -ac 2 "$output")
    ff "${args[@]}"
}

encode_clut() {
    local input="$1"
    local lut="$2"
    local output="$3"
    local duration="$4"
    local audio_filter="$5"
    local extra_video="$6"
    local graph

    graph="movie=${lut},format=rgb24[clut];[0:v]format=rgb24[base];[base][clut]haldclut${extra_video},format=yuv420p[v]"

    local args=(-i "$input" -filter_complex "$graph"
        -map '[v]' -map 0:a:0)
    if [[ -n "$audio_filter" ]]; then
        args+=(-af "$audio_filter")
    fi
    if [[ -n "$duration" ]]; then
        args+=(-t "$duration")
    fi
    args+=(-r 30 -pix_fmt yuv420p -c:v ffv1 -level 3
        -c:a pcm_s16le -ar 48000 -ac 2 "$output")
    ff "${args[@]}"
}

encode_displace() {
    local output="$1"
    local duration="$2"
    local lut="$3"
    local audio_filter="$4"
    local mirror="$5"
    local graph
    local mirrorFilter=""
    if [[ -n "$mirror" ]]; then
        mirrorFilter=",$mirror"
    fi

    graph="movie=${lut},format=rgb24[clut];[0:v]format=rgb24[base];[base][clut]haldclut${mirrorFilter},crop=iw/2:ih:0:0,split[left][tmp];[tmp]hflip[right];[left][right]hstack,format=yuv420p,format=bgr32[00];[1:v]crop=iw:ih:0:0,scale=${BASE_W}:${BASE_H},eq=contrast=0.375,format=bgr32,hue=b=-0.033[x];nullsrc=size=1x1,geq=r=128:g=128:b=128,scale=${BASE_W}:${BASE_H},format=bgr32[y];[00][x][y]displace=edge=wrap,format=yuv420p[v]"

    ff -i 0.avi -stream_loop -1 -i "$MAP" \
        -filter_complex "$graph" \
        -map '[v]' -map 0:a:0 -af "$audio_filter" -t "$duration" \
        -r 30 -pix_fmt yuv420p -c:v ffv1 -level 3 \
        -c:a pcm_s16le -ar 48000 -ac 2 "$output"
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

concat_encode() {
    local list_name="$1"
    local output="$2"
    local video_filter="$3"
    local audio_filter="$4"
    shift 4

    write_concat_list "$list_name" "$@"

    local args=(-f concat -safe 0 -i "$list_name"
        -map 0:v:0 -map 0:a:0)
    if [[ -n "$video_filter" ]]; then
        args+=(-vf "$video_filter")
    fi
    if [[ -n "$audio_filter" ]]; then
        args+=(-af "$audio_filter")
    fi
    args+=(-r 30 -pix_fmt yuv420p -c:v ffv1 -level 3
        -c:a pcm_s16le -ar 48000 -ac 2 "$output")
    ff "${args[@]}"
}

# Main 1-12 effect set.
encode 0.avi 1.avi "$T" "" ""
encode_clut 0.avi hslhue_54.ppm 2.avi "$T" "$RB_UP1" ",format=yuv420p"
encode_displace 3.avi "$T" hslhue_180.ppm "$RB_DOWN2" hflip
encode_clut 0.avi hslhue_54.ppm 4.avi "$T" "$RB_UP1" ",format=yuv420p"
encode 0.avi 5.avi "$T2" "" ""
encode_clut 0.avi hslhue_21_6.ppm 6.avi "$T2" "$RB_UP2" ",hflip"
encode_clut 0.avi hslhue_54.ppm 7.avi "$T2" "$RB_UP1" ",format=yuv420p"
encode_clut 0.avi hslhue_108_30.ppm 8.avi "$T2" "$RB_UP3" ",hflip"
encode_clut 0.avi hslhue_180.ppm 9.avi "$T2" "$RB_DOWN2" ",format=yuv420p"
encode 0.avi 10.avi "$T2" "hflip" ""
encode_clut 0.avi hslhue_54.ppm 11.avi "$T2" "$RB_UP1" ",format=yuv420p"
encode_clut 0.avi hslhue_108_30.ppm 12.avi "$T2" "$RB_UP3" ",hflip"

# Short inverted/mirrored sequence and its layered pitch variants.
encode 0.avi 13.avi "$T4" "" ""
encode 0.avi 14.avi "$T4" "negate,hflip" "$RB_UP7"
encode 0.avi 15.avi "$T4" "" ""
encode 0.avi 16.avi "$T4" "negate,hflip" "$RB_UP7"
concat_encode list_132.txt 132.avi "scale=${OUT_W}:${OUT_H},setsar=1" "" \
    13.avi 14.avi 15.avi 16.avi
encode 132.avi 1322.avi "" "" ""
encode 132.avi 1323.avi "" "vflip" "$RB_UP1"
encode 132.avi 1324.avi "" "" "$RB_DOWN2"
encode 132.avi 1325.avi "" "vflip" "$RB_UP1"
concat_encode list_133.txt 133.avi "scale=${OUT_W}:${OUT_H},setsar=1" "" \
    1322.avi 1323.avi 1324.avi 1325.avi
encode 133.avi 1333.avi "" "" ""

# Alternate 1-4 set, combined and inverted.
encode 0.avi 1v2.avi "$T" "" ""
encode_clut 0.avi hslhue_54.ppm 2v2.avi "$T" "$RB_UP1" ",format=yuv420p"
encode_displace 3v2.avi "$T" hslhue_180.ppm "$RB_DOWN2" hflip
encode_clut 0.avi hslhue_54.ppm 4v2.avi "$T" "$RB_UP1" ",format=yuv420p"
concat_encode list_144.txt 144.avi "scale=${OUT_W}:${OUT_H},setsar=1,negate" "$RB_UP7" \
    1v2.avi 2v2.avi 3v2.avi 4v2.avi

# Eight-part mirrored/pitch sequence.
encode 0.avi 52.avi "$T2" "" ""
encode_clut 0.avi hslhue_21_6.ppm 62.avi "$T2" "$RB_UP2" ",hflip"
encode_clut 0.avi hslhue_54.ppm 72.avi "$T2" "$RB_UP1" ",format=yuv420p"
encode_clut 0.avi hslhue_108_30.ppm 82.avi "$T2" "$RB_UP3" ",hflip"
encode_displace 92.avi "$T2" hslhue_180.ppm "$RB_DOWN2" hflip
encode 0.avi 102.avi "$T2" "hflip" ""
encode_clut 0.avi hslhue_54.ppm 112.avi "$T2" "$RB_UP1" ",format=yuv420p"
encode_clut 0.avi hslhue_108_30.ppm 122.avi "$T2" "$RB_UP3" ",hflip"

# 155 is a half-frame mirrored composition with a parallel pitch-shifted mix.
CROP_W=$((OUT_W < 320 ? OUT_W : 320))
CROP_H=$((OUT_H < 360 ? OUT_H : 360))
CROP_W=$((CROP_W / 2 * 2))
CROP_H=$((CROP_H / 2 * 2))
if (( CROP_W < 2 || CROP_H < 2 )); then
    echo "Input dimensions are too small for the 155 composition." >&2
    exit 22
fi

write_concat_list list_155_source.txt \
    52.avi 62.avi 72.avi 82.avi 92.avi 102.avi 112.avi 122.avi

GRAPH_155="[0:v]scale=${OUT_W}:${OUT_H},setsar=1,crop=${CROP_W}:${CROP_H}:0:0[n1];[0:v]scale=${OUT_W}:${OUT_H},setsar=1,hflip,crop=${CROP_W}:${CROP_H}:0:0,negate,hflip[n2];[n1][n2]hstack,format=yuv420p[v];[0:a:0]asplit=2[a][b];[b]${RB_UP7}[bb];[a][bb]amix=inputs=2:normalize=0[aout]"
ff -f concat -safe 0 -i list_155_source.txt \
    -filter_complex "$GRAPH_155" -map '[v]' -map '[aout]' \
    -r 30 -pix_fmt yuv420p -c:v ffv1 -level 3 \
    -c:a pcm_s16le -ar 48000 -ac 2 155.avi
encode 155.avi 154.avi "" "" ""

# Additional displacement composition used by the rotated/faded branches.
encode_displace 4l.avi "$T" hslhue_180.ppm "$RB_DOWN2" ""

# abc: full/rotated/faded versions of the first four effect groups.
encode 0.avi 1a.avi "$T" "" ""
encode 0.avi 1b.avi "$T2" "rotate=0.3490658503988659,format=yuv420p" ""
encode 0.avi 1c.avi "$T2" "hflip,rotate=0.3490658503988659,format=yuv420p,fade=t=out:d=0.4" "afade=t=out:d=0.4"
encode 2.avi 2a.avi "$T" "" ""
encode 2.avi 2b.avi "$T2" "rotate=0.3490658503988659,format=yuv420p" ""
encode 2.avi 2c.avi "$T2" "hflip,rotate=0.3490658503988659,format=yuv420p,fade=t=out:d=0.4" "afade=t=out:d=0.4"
encode 3.avi 3a.avi "$T" "" ""
encode 3.avi 3b.avi "$T2" "rotate=0.3490658503988659,format=yuv420p" ""
encode 4l.avi 3c.avi "$T2" "hflip,rotate=0.3490658503988659,format=yuv420p,fade=t=out:d=0.4" "afade=t=out:d=0.4"
encode 4.avi 4a.avi "$T" "" ""
encode 4.avi 4b.avi "$T2" "rotate=0.3490658503988659,format=yuv420p" ""
encode 4.avi 4c.avi "$T2" "hflip,rotate=0.3490658503988659,format=yuv420p,fade=t=out:d=0.4" "afade=t=out:d=0.4"
concat_encode list_abc.txt abc.avi "scale=${OUT_W}:${OUT_H},setsar=1" "" \
    1a.avi 1b.avi 1c.avi 2a.avi 2b.avi 2c.avi \
    3a.avi 3b.avi 3c.avi 4a.avi 4b.avi 4c.avi

# abcd: rotated/faded set from the remaining effect variants.
encode 0.avi 5b.avi "$T2" "rotate=0.3490658503988659,format=yuv420p" ""
encode 0.avi 5c.avi "$T2" "hflip,rotate=0.3490658503988659,format=yuv420p,fade=t=out:d=0.4" "afade=t=out:d=0.4"
encode 6.avi 6b.avi "$T2" "rotate=0.3490658503988659,format=yuv420p" ""
encode 6.avi 6c.avi "$T2" "hflip,rotate=0.3490658503988659,format=yuv420p,fade=t=out:d=0.4" "afade=t=out:d=0.4"
encode 7.avi 7b.avi "$T2" "rotate=0.3490658503988659,format=yuv420p" ""
encode 7.avi 7c.avi "$T2" "hflip,rotate=0.3490658503988659,format=yuv420p,fade=t=out:d=0.4" "afade=t=out:d=0.4"
encode 8.avi 8b.avi "$T2" "rotate=0.3490658503988659,format=yuv420p" ""
encode 8.avi 8c.avi "$T2" "hflip,rotate=0.3490658503988659,format=yuv420p,fade=t=out:d=0.4" "afade=t=out:d=0.4"
encode 3.avi 9b.avi "$T2" "rotate=0.3490658503988659,format=yuv420p" ""
encode 4l.avi 9c.avi "$T2" "hflip,rotate=0.3490658503988659,format=yuv420p,fade=t=out:d=0.4" "afade=t=out:d=0.4"
encode 10.avi 10b.avi "$T2" "rotate=0.3490658503988659,format=yuv420p" ""
encode 10.avi 10c.avi "$T2" "hflip,rotate=0.3490658503988659,format=yuv420p,fade=t=out:d=0.4" "afade=t=out:d=0.4"
encode 11.avi 11b.avi "$T2" "rotate=0.3490658503988659,format=yuv420p" ""
encode 11.avi 11c.avi "$T2" "hflip,rotate=0.3490658503988659,format=yuv420p,fade=t=out:d=0.4" "afade=t=out:d=0.4"
encode 12.avi 12b.avi "$T2" "rotate=0.3490658503988659,format=yuv420p" ""
encode 12.avi 12c.avi "$T2" "hflip,rotate=0.3490658503988659,format=yuv420p,fade=t=out:d=0.4" "afade=t=out:d=0.4"
concat_encode list_abcd.txt abcd.avi "scale=${OUT_W}:${OUT_H},setsar=1" "" \
    5b.avi 5c.avi 6b.avi 6c.avi 7b.avi 7c.avi 8b.avi 8c.avi \
    9b.avi 9c.avi 10b.avi 10c.avi 11b.avi 11c.avi 12b.avi 12c.avi

# Normalize the remaining 640x360 segments before the final concat. The
# original pipeline concatenated different frame sizes; that is not safe with
# the concat demuxer, so these are equivalent scaled copies.
for index in {1..12}; do
    encode "${index}.avi" "${index}f.avi" "" "scale=${OUT_W}:${OUT_H},setsar=1" ""
done
encode 155.avi 155f.avi "" "scale=${OUT_W}:${OUT_H},setsar=1" ""
encode 154.avi 154f.avi "" "scale=${OUT_W}:${OUT_H},setsar=1" ""

write_concat_list list_final.txt \
    1f.avi 2f.avi 3f.avi 4f.avi 5f.avi 6f.avi \
    7f.avi 8f.avi 9f.avi 10f.avi 11f.avi 12f.avi \
    133.avi 1333.avi 144.avi 155f.avi 154f.avi abc.avi abcd.avi

ff -f concat -safe 0 -i list_final.txt \
    -map 0:v:0 -map 0:a:0 \
    -vf "fps=30,scale=${OUT_W}:${OUT_H},setsar=1,format=yuv420p" \
    -c:v libx264 -preset medium -crf 18 \
    -c:a aac -b:a 192k -ar 48000 -ac 2 \
    -movflags +faststart "$OUTPUT"

if [[ ! -s "$OUTPUT" ]]; then
    echo "The final output file was not created." >&2
    exit 23
fi
]==]

function command.init(interaction, l, args)
    args = args or {}

    local attachment = args.attachment
    local ephemeral = args.verbose ~= true

    local startOffset = tonumber(args.s) or 1.85
    local segmentDuration = tonumber(args.e) or 0.85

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
        print("[P1280] Failed to defer interaction: " .. tostring(deferError))
        return
    end

    local temp = os.tmpname()
    os.remove(temp)

    local workDir = temp .. "_p1280"
    local inputPath = workDir .. "/input.media"
    local outputPath = workDir .. "/preview_1280.mp4"
    local mapTemp = workDir .. "/tvsimulator.download"
    local mapCopy = workDir .. "/tvsimulator.mov"
    local pipelinePath = workDir .. "/pipeline.sh"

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

    if not FileExists(tv_sim_displacement_map_path) then
        local mapCommand = table.concat({
            "curl -fL --retry 3",
            "--connect-timeout 15",
            "--max-time 180",
            "--silent --show-error",
            "-o", Quote(mapTemp),
            "--", Quote(tv_sim_displacement_map),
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
            "mv -f -- " .. Quote(mapTemp) .. " " .. Quote(tv_sim_displacement_map_path)
        )

        if not moved then
            return Fail("Could not install the TV displacement map.\n```"
                .. tostring(moveError) .. "```")
        end
    end

    local copiedMap, copyMapError = RunCommand(
        "cp -- " .. Quote(tv_sim_displacement_map_path) .. " " .. Quote(mapCopy)
    )

    if not copiedMap or not FileExists(mapCopy) then
        return Fail("Could not prepare the TV displacement map.\n```"
            .. tostring(copyMapError or "Map copy was empty.") .. "```")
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
            .. Tail(ReadFile(probeLog) or audioError, 1200)
            .. "```"
        )
    end

    local hasAudio = (ReadFile(audioFile) or ""):match("%S") ~= nil

    local wrotePipeline, pipelineWriteError = WriteFile(pipelinePath, PIPELINE)

    if not wrotePipeline then
        return Fail("Could not write the FFmpeg pipeline.\n```"
            .. tostring(pipelineWriteError) .. "```")
    end

    local chmodOK, chmodError = RunCommand(
        "chmod 700 -- " .. Quote(pipelinePath)
    )

    if not chmodOK then
        return Fail("Could not prepare the FFmpeg pipeline.\n```"
            .. tostring(chmodError) .. "```")
    end

    local pipelineCommand = table.concat({
        "cd", Quote(workDir), "&&",
        "bash", Quote(pipelinePath),
        Quote(inputPath),
        Quote(mapCopy),
        Quote(outputPath),
        Quote(string.format("%.6f", startOffset)),
        Quote(string.format("%.6f", segmentDuration)),
        Quote(tostring(outputWidth)),
        Quote(tostring(outputHeight)),
        Quote(hasAudio and "1" or "0"),
        "> /dev/null 2>", Quote(ffmpegLog)
    }, " ")

    local rendered, renderError = RunCommand(pipelineCommand)

    if not rendered or not FileExists(outputPath) then
        return Fail(
            "Preview1280 rendering failed.\n```"
            .. Tail(ReadFile(ffmpegLog) or renderError, 3000)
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
