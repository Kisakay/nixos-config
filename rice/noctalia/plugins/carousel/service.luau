--!nonstrict
-- Changes the wallpaper on a timer. Noctalia's own rotation counts in seconds,
-- stops at 24 h and starts over at each login: here the last change is kept on
-- disk, so "every 3 days" holds across reboots.
--   state "carousel"  { enabled, value, unit, order, last, error }
--   state "request"   { seq, action = "set" | "next" | "previous", changes }

local TICK_MS = 5000
local RETRY = 60 -- seconds before trying again after a failure
local UNITS = { minutes = 60, hours = 3600, days = 86400 }
local FILE = noctalia.pluginDataDir() .. "/carousel.json"

local config = { enabled = false, value = 30, unit = "minutes", order = "random", last = os.time() }
local paths = nil -- wallpaper of each screen at the last tick
local busy = false
local retryAt = 0
local failure = nil

local function valid(key, value)
  if key == "enabled" then
    return type(value) == "boolean"
  elseif key == "value" then
    return type(value) == "number" and value >= 1 and value <= 999 and value % 1 == 0
  elseif key == "unit" then
    return UNITS[value] ~= nil
  elseif key == "order" then
    return value == "random" or value == "alphabetical"
  end
  return key == "last" and type(value) == "number"
end

local function merge(changes)
  for key, value in pairs(changes) do
    if valid(key, value) then
      config[key] = value
    end
  end
end

local function publish()
  local shown = table.clone(config)
  shown.error = failure
  noctalia.state.set("carousel", shown)
end

local function save()
  local ok, err = noctalia.writeFile(FILE, noctalia.json.encode(config, true))
  if not ok then
    noctalia.log("cannot save the carousel: " .. tostring(err))
  end
  publish()
end

local function restart()
  config.last = os.time()
  retryAt = 0
  save()
end

local function switch(command)
  if busy then
    return
  end
  busy = true
  noctalia.runAsync({ "noctalia", "msg", command }, function(result)
    busy = false
    if result.exitCode == 0 then
      failure = nil
      restart()
    else
      failure = "Could not change the wallpaper"
      retryAt = os.time() + RETRY
      noctalia.log(`{command} failed: {result.stdout} {result.stderr}`)
      publish()
    end
  end)
end

-- A wallpaper picked by hand stays for a full interval.
local function changedByHand()
  local before, changed = paths, false
  paths = {}
  for _, output in ipairs(noctalia.outputs()) do
    local path = noctalia.wallpaperPath(output.name)
    paths[output.name] = path
    if before and before[output.name] and path and before[output.name] ~= path then
      changed = true
    end
  end
  return changed
end

noctalia.state.watch("request", function(request)
  if type(request) ~= "table" then
    return
  end
  if request.action == "set" then
    merge(request.changes or {})
    -- Noctalia's own rotation would change the wallpaper on top of this one.
    if config.enabled then
      noctalia.runAsync({ "noctalia", "msg", "config-set", "wallpaper.automation.enabled", "false" })
    end
    restart()
  elseif request.action == "next" then
    switch(config.order == "random" and "wallpaper-random" or "wallpaper-next")
  elseif request.action == "previous" then
    switch("wallpaper-previous")
  end
end)

function update()
  if busy then
    return
  end
  if changedByHand() then
    restart()
    return
  end
  local now = os.time()
  if config.last > now then -- the clock went back
    restart()
  end
  if config.enabled and next(paths) and now >= retryAt and now - config.last >= config.value * UNITS[config.unit] then
    switch(config.order == "random" and "wallpaper-random" or "wallpaper-next")
  end
end

local saved = noctalia.fileExists(FILE) and noctalia.json.decode(noctalia.readFile(FILE) or "")
if type(saved) == "table" then
  merge(saved)
end
publish()
noctalia.setUpdateInterval(TICK_MS)
