# Sibujiang // [MANUAL]

## Clarification of stuff

src/scripts/bot/autorun is for stuff that run automatically usable for stuff like binding something to client events
you should not put commands into autorun as they do not run or get picked up by registerCommands.lua

use src/scripts/bot/commands for the commands
also edit bot.toml and add your own tokens to tokens.toml theres a tokens.example.toml file that is an example for this

## Structures

for commands they are infact modules look at avatar.lua or ban.lua (DOESNT EXIST JUST WAIT FOR IT TO EXIST) for an example of advanced commands and look at ping.lua for samples

for commands they are usually stored like this

```
local command = {
    Name = "sample",
    Display = "sample",
    Desc = "this is a sample",
    Permission = 0, -- for members
    Enabled = true,
    --CommType = "dbg",
    CommSide = "slash",

    args = {
        {
            Name = "arg",
            Display = "sample arg",
            Desc = "this arg is a sample it does nothing",
            Type = _G.tam.Enums.ArgumentType.STRING, --look globalAssign.lua for types
            Required = true
        },
    }
}

function command.init(interaction,l,args)

--[[
args is for wtv args are stored as their name idk what l is but ignore it
]]

interaction:Reply("if you see this it worked!")
end

return command
```
