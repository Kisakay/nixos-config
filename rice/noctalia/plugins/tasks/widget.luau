--!nonstrict
-- Next to the clock: number of open tasks, red when one is due or late.

local tasks = noctalia.state.get("tasks") or {}
local status = noctalia.state.get("status") or {}

local function render()
  local today, due = os.date("%Y-%m-%d"), 0
  local rows = {}
  for _, task in ipairs(tasks) do
    if task.due ~= "" and task.due <= today then
      due += 1
    end
    if #rows < 6 then
      table.insert(rows, { task.title, task.due })
    end
  end
  if status.error then
    rows = { { "Google Tasks", status.error } }
  elseif #rows == 0 then
    rows = { { "Google Tasks", "Nothing to do" } }
  end
  local color = due > 0 and "error" or "on_surface"
  barWidget.setGlyph("checklist")
  barWidget.setText((barWidget.isVertical() or #tasks == 0) and "" or tostring(#tasks))
  barWidget.setColor(color)
  barWidget.setGlyphColor(color)
  barWidget.setTooltip(rows)
end

noctalia.state.watch("tasks", function(value)
  tasks = value or {}
  render()
end)

noctalia.state.watch("status", function(value)
  status = value or {}
  render()
end)

function onClick()
  noctalia.togglePanel("kisakay/tasks:panel")
end

function update()
  render()
end

noctalia.setUpdateInterval(60000)
render()
