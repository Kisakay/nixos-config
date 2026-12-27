--!nonstrict
-- Only place that runs `google-tasks` (modules/nixos/scripts/google-tasks.py).
--   state "tasks"    open tasks
--   state "status"   { error, login, busy }
--   state "request"  { seq, args }: a command to run, its answer is the new list

local REFRESH_MS = 3 * 60 * 1000

local queue = {}
local busy = false

local function quote(text)
  return "'" .. string.gsub(tostring(text), "'", "'\\''") .. "'"
end

local function runNext()
  if busy or #queue == 0 then
    return
  end
  local args = table.remove(queue, 1)
  busy = true
  local words = { "google-tasks" }
  for _, arg in ipairs(args) do
    table.insert(words, quote(arg))
  end
  noctalia.state.set("status", { busy = true })
  noctalia.runAsync(table.concat(words, " "), function(result)
    busy = false
    local answer = result.exitCode == 0 and noctalia.json.decode(result.stdout) or nil
    if type(answer) ~= "table" then
      answer = { error = result.timedOut and "Google cannot be reached" or "google-tasks failed" }
    end
    if answer.tasks then
      noctalia.state.set("tasks", answer.tasks)
    elseif args[1] ~= "list" then
      noctalia.notifyError("Google Tasks", answer.error)
    end
    noctalia.state.set("status", { error = answer.error, login = answer.login })
    runNext()
  end, 90000)
end

noctalia.state.watch("request", function(request)
  if type(request) == "table" and request.args then
    table.insert(queue, request.args)
    runNext()
  end
end)

function update()
  if #queue == 0 and not busy then
    table.insert(queue, { "list" })
    runNext()
  end
end

noctalia.setUpdateInterval(REFRESH_MS)
