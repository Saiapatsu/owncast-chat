renames = {
	["user ID"] = "*newname",
}

function bot()
	setfenv(assert(loadfile("./bot.lua")), getfenv())()
end

-- xpcall(bot, print)
