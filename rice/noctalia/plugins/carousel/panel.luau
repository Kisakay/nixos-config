--!nonstrict
-- Wallpaper carousel: preview, previous / next, and how often it changes.

local UNITS = {
  { value = "minutes", label = "Minutes", seconds = 60 },
  { value = "hours", label = "Hours", seconds = 3600 },
  { value = "days", label = "Days", seconds = 86400 },
}
local ORDERS = {
  { value = "random", label = "Random", glyph = "arrows-shuffle" },
  { value = "alphabetical", label = "A to Z", glyph = "sort-ascending-letters" },
}

local carousel = noctalia.state.get("carousel") or {}
local open = false
local badValue = false
local inputCount, seq = 0, 0

local function send(action, changes)
  seq += 1
  noctalia.state.set("request", { seq = `{os.time()}-{seq}`, action = action, changes = changes })
end

local function indexOf(choices, value)
  for index, choice in ipairs(choices) do
    if choice.value == value then
      return index, choice
    end
  end
  return 1, choices[1]
end

local function segments(choices)
  local options = {}
  for _, choice in ipairs(choices) do
    table.insert(options, { label = choice.label, value = choice.value, glyph = choice.glyph })
  end
  return options
end

local function remaining()
  if not carousel.enabled then
    return "Paused"
  end
  local _, unit = indexOf(UNITS, carousel.unit)
  local left = math.max(0, carousel.last + carousel.value * unit.seconds - os.time())
  if left < 60 then
    return `Next change in {left} s`
  elseif left < 3600 then
    return `Next change in {math.ceil(left / 60)} min`
  end
  local minutes = math.ceil(left / 60)
  local days, hours = minutes // 1440, minutes % 1440 // 60
  if days > 0 then
    return `Next change in {days} d {hours} h`
  end
  return `Next change in {hours} h {minutes % 60} min`
end

local function render()
  if not open or not carousel.unit then
    return
  end
  local output = noctalia.focusedOutputName()
  local path = output and noctalia.wallpaperPath(output)
  local status, color = remaining(), "on_surface_variant"
  if badValue then
    status, color = "Type a whole number from 1 to 999", "error"
  elseif carousel.error then
    status, color = carousel.error, "error"
  end

  panel.render(ui.column({ flexGrow = 1, gap = 14, align = "stretch" }, {
    ui.row({ key = "header", align = "center", gap = 8 }, {
      ui.glyph({ name = "slideshow", size = 20, color = "primary" }),
      ui.label({ text = "Wallpaper carousel", fontSize = 16, fontWeight = "bold", flexGrow = 1 }),
      ui.toggle({ key = "enabled", checked = carousel.enabled, onChange = function(value)
        send("set", { enabled = value == "true" })
      end }),
    }),
    ui.row({ key = "preview", align = "center", justify = "space_between", gap = 8 }, {
      ui.button({ glyph = "chevron-left", variant = "ghost", tooltip = "Previous", onClick = function() send("previous") end }),
      ui.image({ key = "image", path = path or "", width = 304, height = 190, radius = 12, fit = "cover" }),
      ui.button({ glyph = "chevron-right", variant = "ghost", tooltip = "Next", onClick = function() send("next") end }),
    }),
    ui.label({ key = "status", text = status, fontSize = 12, color = color, textAlign = "center" }),
    ui.row({ key = "every", align = "center", gap = 8 }, {
      ui.label({ text = "Every", fontSize = 13 }),
      ui.input({ key = `value-{inputCount}`, value = tostring(carousel.value), width = 64, onChange = function(text)
        local value = string.match(text, "^%s*(%d+)%s*$")
        value = value and tonumber(value)
        badValue = not value or value < 1 or value > 999
        if badValue then
          render()
        else
          send("set", { value = value })
        end
      end }),
      ui.segmented({ key = "unit", options = segments(UNITS), selectedIndex = indexOf(UNITS, carousel.unit) - 1,
        onChange = function(_, value) send("set", { unit = value }) end }),
    }),
    ui.row({ key = "order", align = "center", gap = 8 }, {
      ui.label({ text = "Order", fontSize = 13 }),
      ui.segmented({ key = "orders", options = segments(ORDERS), selectedIndex = indexOf(ORDERS, carousel.order) - 1,
        onChange = function(_, value) send("set", { order = value }) end }),
    }),
    ui.button({ key = "browse", glyph = "photo", text = "Choose a wallpaper", variant = "outline", onClick = function()
      noctalia.runAsync({ "noctalia", "msg", "panel-open", "wallpaper" })
    end }),
  }))
end

noctalia.state.watch("carousel", function(value)
  carousel = value or {}
  render()
end)

function onOpen(_context)
  open, badValue = true, false
  inputCount += 1
  render()
end

function onClose()
  open = false
end

function update()
  render()
end

noctalia.setUpdateInterval(1000)
