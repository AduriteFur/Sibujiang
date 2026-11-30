local tam = _G.tam

local command = {
    Name = "array_arg_test",
    Display = "array_arg_test",
    Desc = "array arg test",
    Permission = 8,
    CommType = "dbg",
    Enabled = true,
    CommSide = "slash", -- slash user message

    args = {
        {
            Name = "member",
            Display = "Member",
            Desc = "target",
            Type = _G.tam.Enums.ArgumentType.USER,
            Required = true
        },
        {
            Name = "time",
            Display = "Time",
            Desc = "timeout duration in minutes (0.5 to 10080)",
            Type = _G.tam.Enums.ArgumentType.NUMBER,
            Required = true,
            MinValue = 0.5,
            MaxValue = 10080
        },
        {
            Name = "reason",
            Display = "Reason",
            Desc = "reason for the timeout",
            Type = _G.tam.Enums.ArgumentType.STRING,
            Required = false
        },
        {
            Name = "verbose",
            Display = "Verbose",
            Desc = "shows an embed or not",
            Type = _G.tam.Enums.ArgumentType.BOOLEAN,
            Required = false
        }
    }
}

function command.init(interaction, l, args)
    print("member:", args.member)
    print("time:", args.time)
    print("reason:", args.reason)
    print("verbose:", args.verbose)

    interaction:reply({
        content = string.format(
            "member: %s\ntime: %s\nreason: %s\nverbose: %s",
            tostring(args.member),
            tostring(args.time),
            tostring(args.reason),
            tostring(args.verbose)
        )
    })
end

return command
