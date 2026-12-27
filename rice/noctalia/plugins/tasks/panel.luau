--!nonstrict
-- To-do list: type and Enter to add, tick to complete, undo the last tick.

local ENV = getfenv()

local tasks = noctalia.state.get("tasks") or {}
local status = noctalia.state.get("status") or {}
local shown = {}
local hidden = {} -- ticked, waiting for Google's answer
local lastDone = nil
local text, when = "", "none"
local inputCount, seq = 0, 0
local render

local WHEN = {
  { id = "none", label = "No date" },
  { id = "today", label = "Today", days = 0 },
  { id = "tomorrow", label = "Tomorrow", days = 1 },
  { id = "week", label = "In a week", days = 7 },
}

local function send(...)
  seq += 1
  noctalia.state.set("request", { seq = `{os.time()}-{seq}`, args = { ... } })
end

local function day(offset)
  return os.date("%Y-%m-%d", os.time() + offset * 86400)
end

local function dueText(due)
  if due == "" then
    return nil
  elseif due < day(0) then
    return "Late · " .. due, "error"
  elseif due == day(0) then
    return "Today", "primary"
  elseif due == day(1) then
    return "Tomorrow", "on_surface_variant"
  end
  return due, "on_surface_variant"
end

function onText(value)
  text = value
end

function onAdd()
  local title = string.match(text, "^%s*(.-)%s*$")
  if title == "" then
    return
  end
  local due = ""
  for _, choice in ipairs(WHEN) do
    if choice.id == when and choice.days then
      due = day(choice.days)
    end
  end
  send("add", title, due)
  text, when = "", "none"
  inputCount += 1
  render()
end

function onUndo()
  if lastDone then
    hidden[lastDone.id] = nil
    send("undo", lastDone.list, lastDone.id)
    lastDone = nil
    render()
  end
end

function onRefresh()
  send("list")
end

function onConnect()
  noctalia.runAsync("gnome-online-accounts-gtk", function() send("list") end, 600000)
  panel.close()
end

local function whenButton(choice)
  local name = "when_" .. choice.id
  ENV[name] = function()
    when = choice.id
    render()
  end
  return ui.button({
    key = name, text = choice.label, fontSize = 11, onClick = name,
    variant = when == choice.id and "primary" or "ghost",
  })
end

local function taskRow(index, task)
  local name = "done_" .. index
  ENV[name] = function()
    local target = shown[index]
    if target then
      hidden[target.id] = true
      lastDone = target
      send("done", target.list, target.id)
      render()
    end
  end
  local lines = { ui.label({ text = task.title, fontSize = 13, color = "on_surface", maxLines = 3 }) }
  if task.notes ~= "" then
    table.insert(lines, ui.label({ text = task.notes, fontSize = 11, color = "on_surface_variant", maxLines = 2 }))
  end
  local meta = {}
  local due, color = dueText(task.due)
  if due then
    table.insert(meta, ui.label({ text = due, fontSize = 11, color = color }))
  end
  if task.listTitle ~= "" then
    table.insert(meta, ui.label({ text = task.listTitle, fontSize = 11, color = "on_surface_variant" }))
  end
  if #meta > 0 then
    table.insert(lines, ui.row({ gap = 8 }, meta))
  end
  return ui.row({
    key = task.id, gap = 8, padding = 8, align = "center", radius = 10,
    fill = "surface_container/0.45", border = "outline_variant", borderWidth = 1,
  }, {
    ui.button({ glyph = "circle", variant = "ghost", onClick = name }),
    ui.column({ gap = 2, flexGrow = 1 }, lines),
  })
end

local function message(value, button)
  local children = { ui.label({ text = value, color = "on_surface_variant" }) }
  if button then
    table.insert(children, button)
  end
  return ui.column({ key = "message", flexGrow = 1, gap = 12, align = "center", justify = "center" }, children)
end

render = function()
  local rows = {}
  shown = {}
  for _, task in ipairs(tasks) do
    if not hidden[task.id] then
      table.insert(shown, task)
      table.insert(rows, taskRow(#shown, task))
    end
  end

  local header = {
    ui.glyph({ name = "checklist", size = 20, color = "primary" }),
    ui.label({ text = "To-do", fontSize = 16, fontWeight = "bold", flexGrow = 1 }),
  }
  if lastDone then
    table.insert(header, ui.button({ key = "undo", glyph = "arrow-back-up", text = "Undo", variant = "ghost", onClick = "onUndo" }))
  end
  table.insert(header, ui.button({ key = "refresh", glyph = "refresh", variant = "ghost", onClick = "onRefresh" }))
  local children = { ui.row({ key = "header", align = "center", gap = 8 }, header) }

  if status.login then
    table.insert(children, message(status.error, ui.button({
      text = "Connect Google", glyph = "login", variant = "primary", onClick = "onConnect",
    })))
  else
    if status.error then
      table.insert(children, ui.label({ key = "error", text = status.error, fontSize = 12, color = "error" }))
    end
    local choices = {}
    for _, choice in ipairs(WHEN) do
      table.insert(choices, whenButton(choice))
    end
    -- A fresh key empties the field after each added task.
    table.insert(children, ui.input({
      key = `new-{inputCount}`, focus = true, placeholder = "New task, then Enter",
      onChange = "onText", onSubmit = "onAdd",
    }))
    table.insert(children, ui.row({ key = "when", gap = 4 }, choices))
    if #rows > 0 then
      table.insert(children, ui.scroll({ key = "list", flexGrow = 1, gap = 6 }, rows))
    else
      table.insert(children, message(status.busy and "Loading…" or "Nothing to do"))
    end
  end
  panel.render(ui.column({ flexGrow = 1, gap = 10 }, children))
end

noctalia.state.watch("tasks", function(value)
  tasks = value or {}
  -- A ticked task stays hidden until Google's list no longer has it.
  local still = {}
  for _, task in ipairs(tasks) do
    still[task.id] = hidden[task.id]
  end
  hidden = still
  render()
end)

noctalia.state.watch("status", function(value)
  status = value or {}
  if status.error then
    hidden = {}
  end
  render()
end)

function onOpen(_context)
  text, when, lastDone = "", "none", nil
  inputCount += 1
  send("list")
  render()
end
