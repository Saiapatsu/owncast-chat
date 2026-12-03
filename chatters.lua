
--------------------------------------------------------------------------------

if not tz then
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
end

--------------------------------------------------------------------------------
-- Discover files that could have recent messages in them

function msgSinceTs14Each(ts, fn)
	local fs = require "fs"
	local json = require "json"
	
	local dir = [[data]]
	
	local wss = {}
	local chat = {}
	
	for name in fs.scandirSync(dir) do
		if name:match("^wss%-%d%d%d%d%d%d%d%d%d%d%d%d%d%d") then
			table.insert(wss, name)
		elseif name:match("^chat%-%d%d%d%d%d%d%d%d%d%d%d%d%d%d") then
			table.insert(chat, name)
		end
	end
	
	-- Sort low->high in case they aren't already sorted
	table.sort(wss)
	table.sort(chat)
	
	for i = #wss, 1, -1 do
		local v = wss[i]
		local str = fs.readFileSync(dir .. "\\" .. v)
		
		for line in str:gmatch("[^\n]+") do
			local ob = json.parse(line)
			if ob then
				fn(ob)
			end
		end
		
		local ts2 = v:match("%d%d%d%d%d%d%d%d%d%d%d%d%d%d")
		if ts > ts2 then
			-- print("stopped", ts, ts2)
			-- This was the earliest file that could contain messages above this timestamp
			break
		end
	end
	
	for i = #chat, 1, -1 do
		local v = chat[i]
		local str = fs.readFileSync(dir .. "\\" .. v)
		
		local list = json.parse(str)
		if list then
			for _,ob in ipairs(list) do
				fn(ob)
			end
		end
		
		local ts2 = v:match("%d%d%d%d%d%d%d%d%d%d%d%d%d%d")
		if ts > ts2 then
			-- print("stopped", ts, ts2)
			-- This was the earliest file that could contain messages above this timestamp
			break
		end
	end
end

--------------------------------------------------------------------------------

local function see(seen, id, timestamp)
	if not (id and timestamp) then return end
	local t1 = parseTimestamp(timestamp)
	
	for t0, tbl in pairs(seen) do
		if t1 >= t0 and not tbl[id] then
			tbl[id] = true
			tbl.n = tbl.n + 1
		end
	end
end

function checkMsg(seen, ob)
	if type(ob) == "table" and ob.user then
		see(seen, ob.user.id, ob.timestamp)
	end
end

--------------------------------------------------------------------------------

local now = os.time()
local d14 = now - 14*24*60*60
local d7 = now - 7*24*60*60
local d1 = now - 1*24*60*60
local h4 = now - 4*60*60
local ts = os.date('%Y%m%d%H%M%S', math.min(d14, d7, d1, h4))
-- print("ts", ts)

-- Minimum timestamp and amount of (and set of) users seen within t0..now
local seen = {
	[d14] = {n = 0},
	[d7] = {n = 0},
	[d1] = {n = 0},
	[h4] = {n = 0},
}

msgSinceTs14Each(ts, function(ob)
	checkMsg(seen, ob)
end)

print("d14: " .. seen[d14].n)
print("d7: " .. seen[d7].n)
print("d1: " .. seen[d1].n)
print("h4: " .. seen[h4].n)
