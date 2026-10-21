json = require("json")
fs = require("fs")
timer = require("timer")
uv = require("uv")
utf8 = require("utf8")

local env = getfenv()

function ansim(a, b)
	return string.format("\027[%d;%dm", a, b)
end

c = {
	--theme-color-users-0: #bc1a32;
	--theme-color-users-1: #b3b3b3;
	--theme-color-users-2: #96c832;
	--theme-color-users-3: #2e8b57;
	--theme-color-users-4: #5f9ea0;
	--theme-color-users-5: #daa520;
	--theme-color-users-6: #847cfe;
	--theme-color-users-7: #ff4500;
	[0] = ansim(22, 31), -- 4 dark red
	[1] = ansim(01, 30), -- 8 dark gray
	[2] = ansim(01, 32), -- a light green
	[3] = ansim(22, 32), -- 2 dark green
	[4] = ansim(22, 36), -- 3 dark aqua
	[5] = ansim(22, 33), -- 6 gold/brown
	[6] = ansim(22, 35), -- 5 dark purple
	[7] = ansim(01, 31), -- c light red
	
	g = ansim(01, 30), -- dark gray, subdued
	w = ansim(01, 37), -- white, highlighted
	x = ansim(01, 31), -- light red, danger
	r = "\027[m", -- reset
	
	-- https://gist.github.com/ConnerWill/d4b6c776b509add763e17f9f113fd25b
	up = "\027[1A", -- "moves cursor up # lines"
}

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

local function xml(str, closing, tag)
	if tag == "p" then
		return ""
	elseif tag == "a" then
		return ""
	elseif tag == "img" then
		return str:match('alt="([^"]+)')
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

local function entity(str)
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

-- Filled in from config
renames = {}
chatc = {}

function setup()
	setfenv(assert(loadfile("./setup.lua")), env)()
end

xpcall(setup, print)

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

function ruleStr(str)
	local half = (columns - utf8.len(str) - 2) / 2
	return string.format("%s %s %s", string.rep("-", math.ceil(half)), str, string.rep("-", math.floor(half)))
end

local lastHour = nil
-- timestamp":"2026-01-19T23:53:58.051312309Z

-- Works on my machine
local tz = os.time(os.date("*t", now)) - os.time(os.date("!*t", now))
function parseTimestamp(str)
	local pat = "^(%d%d%d%d)%-(%d%d)%-(%d%d)T(%d%d):(%d%d):(%d%d)%.?%d*Z$"
	local Y, m, d, H, M, S = str:match(pat)
	local now = os.time()
	local t = os.time({
		year = Y, month = m, day = d,
		hour = H, min = M, sec = S,
	}) + tz
	-- print(str)
	-- print(os.date("%Y-%m-%d %H:%M:%S", t)) -- local time
	-- print(os.date("!%Y-%m-%d %H:%M:%S", t)) -- UTC
	return t
end -- snippet 80CD4129F5C2AED63979D9B95120D397 20260301220512

function padName(str)
	local len = utf8.len(str)
	if len < gutter - 1 then
		return string.rep(" ", gutter - len - 1) .. str, gutter
	else
		return str, len + 1
	end
end

function line(str)
	local x = json.parse(str)
	
	if type(x) ~= "table" then
		print(string.format("\r%s%s%s%s %s %s|%s%s%s|%s\n%s%s%s%s"
			, c.x, ruleStr("Failed to parse JSON"), c.r
			, type(str), type(x), c.x, c.r, str, c.x, c.r
			, c.x, rule, c.r, c.up
		))
		-- Might herald a disconnection, recover asap
		timer.setTimeout(1000, ping)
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
		print(string.format(chatfmt, color, name, tcolor, gutterwrap(neat, w), c.r))
		if type(onChat) == "function" then
			onChat(neat, x, say)
		end
		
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
		
	elseif x.type == "META" then
		-- Bouncer disconnected
		print(string.format("\r%s<%s> %s%s", c.g, x.type, str, c.r))
		timer.setTimeout(1000, function()
			xpcall(reopen, print)
			xpcall(resock, print)
		end)
		
	else
		print(string.format("\r%s<%s> %s%s", c.g, x.type, str, c.r))
	end
end

lastLine = nil

local function handleError(e)
	print(string.format("\r%s%s%s%s\n%s|%s%s%s|%s\n%s%s%s%s"
		, c.x, ruleStr("line() errored"), c.r
		, debug.traceback(e, 2)
		, c.x, c.r, lastLine, c.x, c.r
		, c.x, rule, c.r, c.up
	))
end

function line2(str)
	lastLine = str
	xpcall(line, handleError, str)
end

-- Current log file descriptor (a low fd number, not a handle or anything)
fd = nil
-- Half-read line
local half = ""
-- File read position because it's IMPOSSIBLE to set the seek position in node
local rpos = 0
-- Beginning of the tail
local tpos = 0
-- Whether last onRead() had any data; used as a gate to only clear/restore
-- readline when data starts/stops coming in, not inbetween every message
local hadData = false

-- Whether current line came from the tail of the log file, not scrollback
tailing = false

-- Get filename of last log (wiping out the newline...) and open it
function open(path)
	if fd then
		p("Closing fd:", fs.closeSync(fd))
	end
	
	local function opened(...)
		if ... then
			fd = ...
		else
			p("Failed to open fd:", ...)
		end
	end
	
	if path then
		opened(fs.openSync(path, "r"))
	else
		local name = fs.readFileSync("data/wss-last.txt"):match("[^\r\n]+")
		opened(fs.openSync("data/" .. name, "r"))
	end
end

local function onRead(err, str)
	if err then return timer.clearInterval(readtimer) end
	
	if str == "" then
		if hadData then
			if tailing == false then
				-- I've since realized I added this extra check because I
				-- misunderstood something, it should stay though
				local size = fs.fstatSync(fd).size
				tailing = size == rpos
				if tailing == false then
					print(string.format("%stailing = false unexpectedly, size=%s rpos=%s%s"
						, c.x, size, rpos, c.r))
				end
			end
			refreshLine()
			hadData = false
		end
		return
	else
		if not hadData then
			homeClear()
			hadData = true
		end
	end
	
	local pos = str:match("()\n")
	if pos then
		-- New message arrived and there's a newline
		-- Finish the line in progress
		-- If it begins at tpos and isn't the start of the file, drop it because
		-- it's most likely cut off
		if rpos - #half ~= tpos or tpos == 0 then
			line2(half .. str:sub(1, pos - 1))
		end
		pos = pos + 1
		while true do
			local b = str:match("()\n", pos)
			if b then
				line2(str:sub(pos, b - 1))
				pos = b + 1
			else
				half = str:sub(pos)
				break
			end
		end
	else
		-- New message but no newline, as if longer than the read buffer
		half = half .. str
	end
	
	rpos = rpos + #str
	
	-- There may be more data
	fs.read(fd, 4096, rpos, onRead)
end

-- Seek to tail, discard any line it might've jumped into the middle of unless
-- that line is at the beginning of the file
function tail(_leap)
	if not fd then
		return print("tail: fd missing")
	end
	
	-- We're about to get scrollback
	tailing = false
	
	local size = fs.fstatSync(fd).size
	local leap = math.min(size, _leap or 12*4096)
	tpos = size - leap
	rpos = tpos
	fs.read(fd, leap, rpos, onRead)
end

function reopen(path)
	open(path)
	tail()
end

reopen()

-- I don't know how tail -f does it on Windows but it has a very slight
-- delay sometimes, so it may very well be polling
readtimer = timer.setInterval(500, function()
	if fd then
		fs.read(fd, nil, rpos, onRead)
	end
end)

-- Currently open connection to the websocket's input side (via ncat)
-- ncat pipes into websocat instead of holding both its input and output,
-- I guess TODO do that and get scrollback from the file but new stuff
-- from the socket so that it doesn't poll (but the polling was very
-- handy once)
sock = nil

function resock()
	if sock and sock._end then
		sock:_end()
	end
	
	-- sock = require("net").connect(54197, "127.0.0.1", function(a) print("Socket connected") end)
	sock = require("net").connect(54197, "127.0.0.1")
	
	maxSocketPayloadSize = 2048
end

resock()

function rawsay(str)
	if not str:match("[^ ]") then return end
	local payload = string.format('{"type":"CHAT","body":%s}\n', json.stringify(tostring(str)))
	if #payload > maxSocketPayloadSize then
		print(string.format("%sPayload is over %s byte limit%s", c.g, maxSocketPayloadSize, c.r))
	end
	sock:write(payload)
end

function say(str)
	str = str:gsub("^>", "&gt;")
	local tick = false
	str = str:gsub("([^`]*)(`*)", function(s, ticks)
		-- For each backtick-separated span, replace newlines with <br> and, if
		-- within backticks, escape out of the backticks
		-- If newline happens to follow a backslash, escape backslashes
		if tick then
			s = s:gsub("(\\*)\n", "%1%1`<br>`")
		else
			s = s:gsub("(\\*)\n", "%1%1<br>")
		end
		-- If span ends with backslashes, they may or may not be there to escape
		-- a backtick
		local nslashes = #s:match("\\*$")
		if nslashes % 2 == 0 then
			tick = not tick
		end
		return s .. ticks
	end)
	-- return str
	return rawsay(str)
end

function changeColor(id)
	id = tonumber(id)
	if type(id) ~= "number" and not c[id] then
		return print(string.format("%sNot a valid color, at least not here%s", c.g, c.r))
	end
	local payload = string.format('{"type":"COLOR_CHANGE","newColor":%d}\n', json.stringify(id))
	if #payload > maxSocketPayloadSize then
		print(string.format("%sPayload is over %s byte limit%s", c.g, maxSocketPayloadSize, c.r))
	end
	sock:write(payload)
end

function changeName(str)
	local payload = string.format('{"type":"NAME_CHANGE","newName":%s}\n', json.stringify(str))
	if #payload > maxSocketPayloadSize then
		print(string.format("%sPayload is over %s byte limit%s", c.g, maxSocketPayloadSize, c.r))
	end
	sock:write(payload)
end

function ping()
	local payload = '{"type":"PING"}\n'
	sock:write(payload)
end

pingtimer = timer.setInterval(300000, ping)

local repl = require("repl")(process.stdin.handle, process.stdout.handle, "REPL active", env).start(nil, nil, columns)
homeClear = repl.homeClear
refreshLine = repl.refreshLine
