
--------------------------------------------------------------------------------
-- ANSI control codes

-- Color
function ansim(a, b)
	return string.format("\027[%d;%dm", a, b)
end

c = {
	[0] = ansim(22, 31), -- bc1a32 4 dark red
	[1] = ansim(01, 30), -- b3b3b3 8 dark gray
	[2] = ansim(01, 32), -- 96c832 a light green
	[3] = ansim(22, 32), -- 2e8b57 2 dark green
	[4] = ansim(22, 36), -- 5f9ea0 3 dark aqua
	[5] = ansim(22, 33), -- daa520 6 gold/brown
	[6] = ansim(22, 35), -- 847cfe 5 dark purple
	[7] = ansim(01, 31), -- ff4500 c light red
	
	g = ansim(01, 30), -- dark gray, subdued
	w = ansim(01, 37), -- white, highlighted
	x = ansim(01, 31), -- light red, danger
	r = "\027[m", -- reset
	
	-- https://gist.github.com/ConnerWill/d4b6c776b509add763e17f9f113fd25b
	up = "\027[1A", -- "moves cursor up # lines"
}

--------------------------------------------------------------------------------
-- Text wrapping and tty measurement

-- Width in columns of the "gutter" to the left which is to be reserved for
-- usernames and system messages and kept clear of user-submitted messages
-- gutter = 11
-- Width in columns of the tty
-- columns = 
-- Everything derived from the above
-- chatfmt
-- renamefmt
-- wrapfind
-- spaces
-- spaces1

-- Update expected tty columns
function setColumns(_gutter, _columns)
	gutter = _gutter or gutter or 11
	columns = _columns or columns or uv.tty_get_winsize(process.stdout.handle)
	chatfmt = "\r%s%" .. gutter-1 .. "s%s %s%s"
	wrapfind = string.rep(".", columns - gutter)
	spaces = string.rep(" ", gutter)
	spaces1 = "%1" .. spaces
	rule = string.rep("-", columns)
end

setColumns()

-- Line-wrap a string such that it keeps a gutter of spaces to the left
-- after each wrap, UTF-8 aware as long as everything's one cell wide
local function gutterwrap(str, x)
	
	local rope = {}
	local atRightEdge = false
	local newline = false
	
	-- You can send newlines in chat, wrap within each
	for line in str:gmatch("[^\n]+") do
		if newline then
			if not atRightEdge then
				table.insert(rope, "\n")
			end
			table.insert(rope, spaces)
		else
			newline = true
		end
		
		local i = 1
		while true do
			-- utf8.offset returns the position of the n-th point, not
			-- a length, so must find the n+1-th point and cut up to it.
			local j = utf8.offset(line, columns-x+1, i)
			atRightEdge = j == #line + 1
			if i ~= 1 then
				table.insert(rope, spaces)
			end
			table.insert(rope, string.sub(line, i, j and j-1))
			-- table.insert(rope, string.format("%s j %s #line %s", atRightEdge and "edge" or "nedge", j, #line))
			-- table.insert(rope, atRightEdge and "edge" or "nedge")
			x = gutter
			if not j or j > #line then break end
			i = j
		end
	end
	
	-- If the last line we're about to send touches the right edge,
	-- send a cursor up command to counter the upcoming \n from print
	return table.concat(rope) .. (atRightEdge and c.up or "")
end

--------------------------------------------------------------------------------
-- Cleaning up/interpreting a message for display

local function xml(str, closing, tag)
	if tag == "p" then
		return ""
	elseif tag == "a" then
		return ""
	elseif tag == "img" then
		local alt = str:match('alt="([^"]+)')
		return emotes[alt] or alt
	elseif tag == "em" then
		return "*"
	elseif tag == "strong" then
		return "**"
	elseif tag == "code" then
		return "`"
	elseif tag == "br" then
		return "\n"
	else
		return closing == "" and "<" or ">"
	end
end

local escapes = {
	quot = '"',
	apos = "'",
	amp = "&",
	lt = "<",
	gt = ">",
}

function entity(str)
	local n = str:match("^#(%d+)$")
	if n then
		return string.char(n)
	end
	
	return escapes[str]
end

local function neaten(str)
	return str
		-- Remove newlines, they are also accompanied by a <br>
		:gsub("\n", "")
		-- Deal with HTML
		:gsub("(<(/?)([^> ]+)[^>]*>)", xml)
		-- Unescape XML entities
		:gsub("&([^; ]+);", entity)
end

--------------------------------------------------------------------------------
-- Display tweaks

-- Filled in from config
renames = renames or {}
chatc = chatc or {}
emotes = emotes or {}

local function uanon(user, str)
	str = str or user.displayName
	if str == "Anonymous" then
		return string.format("*%s", user.id)
	end
	return str
end

local function ucolor(user)
	return c[user.displayColor] or c.g
end

--------------------------------------------------------------------------------

function ruleStr(str)
	local half = (columns - utf8.len(str) - 2) / 2
	return string.format("%s %s %s", string.rep("-", math.ceil(half)), str, string.rep("-", math.floor(half)))
end

local lastHour = nil
-- timestamp":"2026-01-19T23:53:58.051312309Z

function padName(str)
	local len = utf8.len(str)
	if len < gutter - 1 then
		return string.rep(" ", gutter - len - 1) .. str, gutter
	else
		return str, len + 1
	end
end

--------------------------------------------------------------------------------

function line(str, x)
	-- local x = json.parse(str)
	
	if type(x) ~= "table" then
		print(string.format("\r%s%s%s%s %s %s|%s%s%s|%s\n%s%s%s%s"
			, c.x, ruleStr("Failed to parse JSON"), c.r
			, type(str), type(x), c.x, c.r, str, c.x, c.r
			, c.x, rule, c.r, c.up
		))
		return
	end
	
	if x.timestamp then
		local hour = x.timestamp:sub(1, 15) -- Every 10 minutes
		if hour ~= lastHour then
			lastHour = hour
			-- local str = x.timestamp:sub(1, 16):gsub("T", " ")
			-- print(string.format("%s%s%s%s", c.g, ruleStr(str), c.up, c.r))
			local date = os.date("%Y-%m-%d %H:%M", parseTimestamp(x.timestamp))
			print(string.format("%s%s%s%s", c.g, ruleStr(date), c.up, c.r))
		end
	end
	
	if x.type == "CHAT" then
		local color = ucolor(x.user)
		local tcolor = chatc[x.user.id] or c.r
		local name, w = padName(renames[x.user.id] or uanon(x.user))
		local neat = neaten(x.body)
		x.neat = neat
		print(string.format(chatfmt, color, name, tcolor, gutterwrap(neat, w), c.r))
		
	elseif x.type == "NAME_CHANGE" then
		local color = ucolor(x.user)
		local oldname = uanon(x.user, x.oldName)
		local name, w = padName(uanon(x.user))
		local ren = renames[x.user.id]
		if ren then
			print(string.format(chatfmt, color, name, c.g, gutterwrap("(" .. ren .. ") renamed from " .. oldname, w), c.r))
		else
			print(string.format(chatfmt, color, name, c.g, gutterwrap("renamed from " .. oldname, w), c.r))
		end
		
	elseif x.type == "CHAT_ACTION" then
		print(string.format("\r%s%s%s%s", c.g, ruleStr(neaten(x.body)), c.r, c.up))
		if tailing and x.body:match("Stay tuned,") then
			if type(onLive) == "function" then
				onLive(x)
			end
		end
		
	elseif x.type == "USER_PARTED" then
		local color = c.g
		local name, w = padName(renames[x.user.id] or uanon(x.user))
		print(string.format(chatfmt, color, name, c.g, gutterwrap("parted", w), c.r))
		
	elseif x.type == "USER_JOINED" then
		local color = c.g
		local name, w = padName(renames[x.user.id] or uanon(x.user))
		print(string.format(chatfmt, color, name, c.g, gutterwrap("joined", w), c.r))
		
	elseif x.type == "CONNECTED_USER_INFO" then
		local color = ucolor(x.user)
		local name = uanon(x.user)
		print(string.format("\r%sConnected as %s%s%s", c.g, color, name, c.r))
		
	-- elseif x.type == "META" then
		-- Bouncer disconnected
		
	else
		print(string.format("\r%s<%s> %s%s", c.g, x.type, str, c.r))
	end
end

local function handleError(e)
	print(string.format("\r%s%s%s%s\n%s|%s%s%s|%s\n%s%s%s%s"
		, c.x, ruleStr("line() errored"), c.r
		, debug.traceback(e, 2)
		, c.x, c.r, lastLine, c.x, c.r
		, c.x, rule, c.r, c.up
	))
end

function line2(str, ...)
	lastLine = str
	lastMsg = ...
	xpcall(line, handleError, str, ...)
end

evSet(evLine, "view", 0, function(...) line2(...) end)
