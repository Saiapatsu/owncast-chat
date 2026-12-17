-- Keep up with wss whenever it reconnects and actively send heartbeats
-- to detect disconnection

-- Meant to detect a broken pipe (unable to send anything) and coax websocat
-- into dropping it and reconnecting
function ping()
	local payload = '{"type":"PING"}\n'
	rawsend(payload)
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

evSet(evLine, "watchdog", 0, function(...) watchdog(...) end)

if pingtimer then
	timer.clearInterval(pingtimer)
end

pingtimer = timer.setInterval(300000, function()
	xpcall(resock, squawk)
	xpcall(ping, squawk)
end)

-- If ping() is doomed to fail, find out now instead of 5 min later
ping()
