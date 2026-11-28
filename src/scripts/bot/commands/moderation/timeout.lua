local json = require("json")

local embedSuccessjson = [[
{
  "content": null,
  "embeds": [
    {
      "title": ":ballot_box_with_check: %s got timed out for %s",
      "color": 5832543
    }
  ],
  "attachments": []
}
]]

local embedFailjson = [[
{
  "content": null,
  "embeds": [
    {
      "title": ":x: %s failed to be timed out",
      "description": "INSERT REASON WHY",
      "color": 16734296
    }
  ],
  "attachments": []
}
]]

local command = {
    Name = "timeout",
    Display = "timeout",
    Desc = "timeout a member for a specified duration",
    Permission = 1099511627776,
    Enabled = true,
    --CommType = "dbg",
    CommSide = "slash",

    args = {
        memberArg = {
            Name = "member",
            Display = "Member",
            Desc = "target",
            Type = _G.tam.Enums.ArgumentType.USER,
            Required = true
        },
        timeArg = {
            Name = "time",
            Display = "Time",
            Desc = "timeout duration in minutes (0.5 to 10080)",
            Type = _G.tam.Enums.ArgumentType.NUMBER,
            Required = true,
            MinValue = 0.5,
            MaxValue = 10080
        },
        reasonArg = {
            Name = "reason",
            Display = "Reason",
            Desc = "reason for the timeout",
            Type = _G.tam.Enums.ArgumentType.STRING,
            Required = false,
        },
        verboseArg = {
            Name = "verbose",
            Display = "Verbose",
            Desc = "shows an embed or not",
            Type = _G.tam.Enums.ArgumentType.BOOLEAN,
            Required = false,
        },
    }
}

function command.init(interaction, l, args)
    local guild = interaction.guild
    local member = args.member
    local time = args.time
    local reason = args.reason or "No reason provided"
    local verbose = args.verbose or false

    local success, err = pcall(function()
        guild:setTimeout(member, time * 60, reason)
    end)

    if success then
        local embedSuccess = json.decode(embedSuccessjson)
        embedSuccess.embeds[1].title = string.format(
            embedSuccess.embeds[1].title,
            member.username,
            time .. " minutes"
        )

        interaction:reply(embedSuccess, not verbose)
    else
        local embedFail = json.decode(embedFailjson)
        embedFail.embeds[1].title = string.format(
            embedFail.embeds[1].title,
            member.username
        )

        embedFail.embeds[1].description = tostring(err)
        interaction:reply(embedFail, true)
    end
end

return command
