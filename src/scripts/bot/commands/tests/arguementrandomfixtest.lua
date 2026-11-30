local tam = _G.tam

local command = {
    Name = "arg_test",
    Display = "argument test",
    Desc = "a test command that tests specifically arguements being shuffled",
    Permission = 8,
    CommType = "dbg",
    Enabled = true,
    CommSide = "slash",

    args = {
        {
            Name = "alpha",
            Display = "Alpha",
            Desc = "First argument",
            Type = 3,
            Required = true
        },
        {
            Name = "bravo",
            Display = "Bravo",
            Desc = "Second argument",
            Type = 3,
            Required = true
        },
        {
            Name = "charlie",
            Display = "Charlie",
            Desc = "Third argument",
            Type = 3,
            Required = false
        },
        {
            Name = "delta",
            Display = "Delta",
            Desc = "Fourth argument",
            Type = 3,
            Required = false
        },
        {
            Name = "oil",
            Display = "oil",
            Desc = "oil",
            Type = 3,
            Required = false
        }
    }
}

function command.init(interaction, slashCommand, args)
    local output = {}

    for name, value in pairs(args) do
        output[#output + 1] = name .. ": " .. tostring(value)
    end

    interaction:reply(table.concat(output, "\n"))
end

return command
