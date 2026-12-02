json = require("json")
fs = require("fs")
timer = require("timer")
uv = require("uv")
utf8 = require("utf8")

local env = getfenv()

function mload(path)
	return setfenv(assert(loadfile(path)), env)()
end

--------------------------------------------------------------------------------

-- Timezone offset precalculated. Works on my machine, but doesn't adjust with DST
tz = os.time(os.date("*t", now)) - os.time(os.date("!*t", now)) -- + 3600

function parseTimestamp(str)
	local pat = "^(%d%d%d%d)%-(%d%d)%-(%d%d)T(%d%d):(%d%d):(%d%d)%.?%d*Z$"
	local Y, m, d, H, M, S = str:match(pat)
	-- local now = os.time()
	local t = os.time({
		year = Y, month = m, day = d,
		hour = H, min = M, sec = S,
	}) + tz
	-- print(str)
	-- print(os.date("%Y-%m-%d %H:%M:%S", t)) -- local time
	-- print(os.date("!%Y-%m-%d %H:%M:%S", t)) -- UTC
	return t
end -- snippet 80CD4129F5C2AED63979D9B95120D397 20260301220512

--------------------------------------------------------------------------------
-- Ordered map of [[string] = (function, priority)]
-- [number] = function
-- [string] = function
-- function = priority

local function rem(tbl, fn)
	for i,v in ipairs(tbl) do
		if v == fn then
			table.remove(tbl, i)
			return
		end
	end
end

function evSet(ev, k, priority, fn)
	if priority then
		-- Adding or updating
		if ev[k] then
			-- Remove previous function so it doesn't stay in limbo forever
			rem(ev, ev[k])
			ev[ev[k]] = nil
		else
			table.insert(ev, fn)
		end
		ev[k] = fn
		ev[fn] = priority
		table.sort(ev, function(a, b)
			return ev[a] < ev[b]
		end)
	elseif ev[fn] then
		-- Removing and can be removed
		ev[ev[k]] = nil
		ev[k] = nil
		rem(ev, fn)
		-- Else nothing to remove
	end
end

function evFire(ev, ...)
	-- Skip past the array part (big assumption)
	for i,fn in ipairs(ev) do
		fn(...)
	end
end

--------------------------------------------------------------------------------

-- Fired with each json line received
-- (str, ...json.parse(str))
evLine = {}

function rview()
	return mload("./view.lua")
end

function rread()
	return mload("./read.lua")
end

function rsock()
	return mload("./sock.lua")
end

function setup()
	return mload("./setup.lua")
end

function squawk(e, ...)
	return print(debug.traceback(e, 2), ...)
end

function watchdog(str, x)
	if type(x) ~= "table" then
		-- Non-table found, might be a websocat disconnection message, recover
		xpcall(resock, squawk)
		timer.setTimeout(1000, function()
			xpcall(ping, squawk)
			xpcall(resock, squawk)
			xpcall(ping, squawk)
		end)
	elseif x.type == "META" then
		-- Bouncer disconnected
		timer.setTimeout(1000, function()
			xpcall(resock, squawk)
			xpcall(reopen, squawk)
		end)
	end
end

evSet(evLine, "view", 0, function(...) line2(...) end)

evSet(evLine, "watchdog", 0, function(...) watchdog(...) end)

xpcall(rview, squawk)
xpcall(rread, squawk)
xpcall(rsock, squawk)
xpcall(setup, squawk)

xpcall(reopen, squawk)
xpcall(resock, squawk)
xpcall(readtimerOpen, squawk)

-- Meant to detect a broken pipe
function ping()
	local payload = '{"type":"PING"}\n'
	rawsend(payload)
end

pingtimer = timer.setInterval(300000, ping)

--------------------------------------------------------------------------------

local repl = require("repl")(process.stdin.handle, process.stdout.handle, "REPL active", env).start(nil, nil, columns)
homeClear = repl.homeClear
refreshLine = repl.refreshLine
