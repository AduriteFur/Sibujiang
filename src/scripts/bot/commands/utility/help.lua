local command = {
    Name = "help",
    Display = "help",
    Desc = "displays all the commands what they do and etc",
    Permission = 0, -- for members
    Enabled = true,
    --CommType = "dbg",
    CommSide = "slash",

    args = {}
}

function command.init(interaction, l, args)
    interaction:reply("WIP")
end

return command
