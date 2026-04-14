--!strict

local RunService = game:GetService("RunService")
if RunService:IsClient() then return end;



local HttpService = game:GetService("HttpService")
local LogService = game:GetService("LogService")

local MAX_PER_MINUTE = 200
local INTERVAL = 60 / MAX_PER_MINUTE
local ENDPOINT = "http://127.0.0.1:8585"

local totalThisMinute = 0
local resetTime = os.clock()

type LogEntry = {
	message: string,
	messageType: number,
	timestamp: number,
}

local lastLog: {LogEntry}? = nil

local function TableDifferent(a: any, b: any): boolean
	if a == b then
		return false
	end

	local typeA = typeof(a)
	local typeB = typeof(b)

	if typeA ~= typeB then
		return true
	end

	if typeA ~= "table" then
		return true
	end

	local visited: {[any]: any} = {}

	local function compare(t1: any, t2: any): boolean
		if t1 == t2 then
			return false
		end

		if visited[t1] and visited[t1] == t2 then
			return false
		end
		visited[t1] = t2

		for k, v1 in t1 do
			local v2 = t2[k]
			if v2 == nil then
				return true
			end

			local tV1 = typeof(v1)
			local tV2 = typeof(v2)

			if tV1 ~= tV2 then
				return true
			end

			if tV1 == "table" then
				if compare(v1, v2) then
					return true
				end
			else
				if v1 ~= v2 then
					return true
				end
			end
		end

		for k in t2 do
			if t1[k] == nil then
				return true
			end
		end

		return false
	end

	return compare(a, b)
end

local function GetLogSnapshot(): {LogEntry}
	local raw = LogService:GetLogHistory()
	local out = table.create(#raw)

	for i = 1, #raw do
		local entry = raw[i]
		out[i] = {
			message = tostring(entry.message),
			messageType = entry.messageType.Value,
			timestamp = entry.timestamp,
		}
	end

	return out
end

local function UpdateRateLimit()
	local now = os.clock()
	if now - resetTime >= 60 then
		resetTime = now
		totalThisMinute = 0
	end
end

local function PostSnapshot(snapshot: {LogEntry})
	local payload = {
		id = HttpService:GenerateGUID(false),
		sentAt = os.time(),
		logs = snapshot,
	}

	local okEncode, jsonOrErr = pcall(function()
		return HttpService:JSONEncode(payload)
	end)

	if not okEncode then
		--warn("Failed to encode log snapshot:", jsonOrErr)
		return
	end

	local json = jsonOrErr :: string

	local okRequest, responseOrErr = pcall(function()
		return HttpService:RequestAsync({
			Url = ENDPOINT,
			Method = "POST",
			Headers = {
				["Content-Type"] = "application/json",
			},
			Body = json,
		})
	end)

	if not okRequest then
		warn("Could not connect to T64 Server, ensure widget is open and that HTTP Requests are enabled. Report issues to 3gData on discord")
		return
	end

	local response = responseOrErr

	if response.Success then
		--print(
		--	string.format(
		--		"[LogSync] Sent %d logs | Status %d %s | RequestId %s",
		--		#snapshot,
		--		response.StatusCode,
		--		response.StatusMessage,
		--		payload.id
		--	)
		--)
	else
		--warn(
		--	string.format(
		--		"[LogSync] Request reached server but failed | Status %d %s | Body: %s | RequestId %s",
		--		response.StatusCode,
		--		response.StatusMessage,
		--		tostring(response.Body),
		--		payload.id
		--	)
		--)
	end
end

while task.wait(INTERVAL) do
	UpdateRateLimit()

	if totalThisMinute >= MAX_PER_MINUTE then
		continue
	end

	local snapshot = GetLogSnapshot()

	if lastLog ~= nil then
		if #snapshot == #lastLog then
			if not TableDifferent(snapshot, lastLog) then
				continue
			end
		end
	end

	lastLog = snapshot
	totalThisMinute += 1

	task.spawn(PostSnapshot, snapshot)
end
