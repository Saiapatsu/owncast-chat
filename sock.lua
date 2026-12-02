
SOCK_PORT = SOCK_PORT or 54197
SOCK_MAX_PAYLOAD = SOCK_MAX_PAYLOAD or 2048

-- Currently open connection to the websocket's input side (via ncat)
-- ncat pipes into websocat instead of holding both its input and output,
-- I guess TODO do that and get scrollback from the file but new stuff
-- from the socket so that it doesn't poll (but the polling was very
-- handy once)
-- global sock

-- Close socket
function unsock()
	if sock and sock._end then
		sock:_end()
	end
end

function resock()
	unsock()
	
	-- sock = require("net").connect(SOCK_PORT, "127.0.0.1", function(a) print("Socket connected") end)
	sock = require("net").connect(SOCK_PORT, "127.0.0.1")
end

function rawsend(...)
	if sock then
		sock:write(...)
	end
end

function rawsay(str)
	if not str:match("[^ ]") then return end
	local payload = string.format('{"type":"CHAT","body":%s}\n', json.stringify(tostring(str)))
	if #payload > SOCK_MAX_PAYLOAD then
		print(string.format("%sPayload is over %s byte limit%s", c.g, SOCK_MAX_PAYLOAD, c.r))
	end
	rawsend(payload)
end

function say(str)
	-- Owncast chat doesn't take kindly to leading > for some reason
	str = str:gsub("^>", "&gt;")
	
	-- Replace \n with HTML newline, splitting code fences as needed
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
	
	return rawsay(str)
end

function changeColor(id)
	id = tonumber(id)
	if type(id) ~= "number" and not c[id] then
		return print(string.format("%sNot a valid color, at least not here%s", c.g, c.r))
	end
	local payload = string.format('{"type":"COLOR_CHANGE","newColor":%d}\n', json.stringify(id))
	if #payload > SOCK_MAX_PAYLOAD then
		print(string.format("%sPayload is over %s byte limit%s", c.g, SOCK_MAX_PAYLOAD, c.r))
	end
	rawsend(payload)
end

function changeName(str)
	local payload = string.format('{"type":"NAME_CHANGE","newName":%s}\n', json.stringify(str))
	if #payload > SOCK_MAX_PAYLOAD then
		print(string.format("%sPayload is over %s byte limit%s", c.g, SOCK_MAX_PAYLOAD, c.r))
	end
	rawsend(payload)
end
