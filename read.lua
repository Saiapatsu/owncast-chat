
-- global fdRead: current log file descriptor (a low fd number, not a handle or anything)
-- global readtimer: uv timer to read from open file

-- Whether current line came from the tail of the log file, not scrollback
tailing = false

-- Half-read line
local half = ""
-- File read position because it's IMPOSSIBLE to set the seek position in node
local rpos = 0
-- Beginning of the tail
local tpos = 0
-- Whether last onRead() had any data; used as a gate to only clear/restore
-- readline when data starts/stops coming in, not inbetween every message
local hadData = false

-- Get filename of last log and open it
function readOpen(path)
	if fdRead then
		p("Closing fdRead:", fs.closeSync(fdRead))
	end
	
	local function opened(...)
		if ... then
			fdRead = ...
		else
			p("Failed to open fdRead:", ...)
		end
	end
	
	if path then
		opened(fs.openSync(path, "r"))
	else
		-- Read first line without the trailing newline
		local name = fs.readFileSync("data/wss-last.txt"):match("[^\r\n]+")
		opened(fs.openSync("data/" .. name, "r"))
	end
end

local function onRead(err, str)
	if err then
		return timer.clearInterval(readtimer)
	end
	
	if str == "" then
		if hadData then
			if tailing == false then
				-- I've since realized I added this extra check because I
				-- misunderstood something, it should stay though
				local size = fs.fstatSync(fdRead).size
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
			local line = half .. str:sub(1, pos - 1)
			evFire(evLine, line, json.parse(line))
		end
		pos = pos + 1
		while true do
			local b = str:match("()\n", pos)
			if b then
				local line = str:sub(pos, b - 1)
				evFire(evLine, line, json.parse(line))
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
	fs.read(fdRead, 4096, rpos, onRead)
end

-- Seek to tail, discard any line it might've jumped into the middle of unless
-- that line is at the beginning of the file
function tail(_leap)
	if not fdRead then
		return print("tail: fdRead missing")
	end
	
	-- We're about to get scrollback
	tailing = false
	
	local size = fs.fstatSync(fdRead).size
	local leap = math.min(size, _leap or 12*4096)
	tpos = size - leap
	rpos = tpos
	fs.read(fdRead, leap, rpos, onRead)
end

function reopen(path)
	readOpen(path)
	tail()
end

function readtimerOpen()
	if readtimer then
		timer.clearInterval(readtimer)
	end
	
	-- I don't know how tail -f does it on Windows but it has a very slight
	-- delay sometimes, so it may very well be polling
	readtimer = timer.setInterval(500, function()
		if fdRead then
			fs.read(fdRead, nil, rpos, onRead)
		end
	end)
end
