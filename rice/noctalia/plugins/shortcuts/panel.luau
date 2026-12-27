--!nonstrict
-- Shortcut cheat sheet. Everything comes from ~/.config/niri/config.kdl, read
-- again each time the panel opens:
--   // ## Title                    starts a category
--   hotkey-overlay-title="Text"    shows the shortcut
--   hotkey-overlay-title=null      adds the key to the shortcut with the same action
--   (nothing)                      hidden shortcut

local sections = {}
local failure = nil
local query = ""
local openCount = 0

local KEYS = {
  Mod = "Super", Left = "←", Right = "→", Up = "↑", Down = "↓",
  Return = "Enter", Escape = "Esc",
  Print = "PrtSc", Page_Up = "PgUp", Page_Down = "PgDn",
  Period = ".", Minus = "-", Equal = "=", BracketLeft = "[", BracketRight = "]",
  WheelScrollUp = "Wheel ↑", WheelScrollDown = "Wheel ↓",
}

local function parseChord(chord)
  local keys = {}
  for _, key in ipairs(string.split(chord, "+")) do
    table.insert(keys, KEYS[key] or key)
  end
  return keys
end

local function load()
  sections, failure = {}, nil
  local base = noctalia.getenv("XDG_CONFIG_HOME") or noctalia.expandPath("~/.config")
  local path = base .. "/niri/config.kdl"
  local text, err = noctalia.readFile(path)
  if not text then
    failure = `Cannot read {path}: {err}`
    return
  end

  local inBinds, current, byAction = false, nil, {}
  for _, line in ipairs(string.split(text, "\n")) do
    if not inBinds then
      inBinds = string.match(line, "^binds%s*{") ~= nil
    elseif string.match(line, "^}") then
      break
    else
      local title = string.match(line, "^%s*// ## (.+)$")
      local chord, props, action = string.match(line, "^%s*([%w_%+]+)%s*(.-)%s*{%s*(.-)%s*}%s*$")
      if title then
        current = { title = title, binds = {} }
        table.insert(sections, current)
      elseif chord then
        local label = string.match(props, 'hotkey%-overlay%-title="(.-)"')
        if label then
          if not current then
            current = { title = "Other", binds = {} }
            table.insert(sections, current)
          end
          local bind = { label = label, chords = { parseChord(chord) } }
          table.insert(current.binds, bind)
          byAction[action] = byAction[action] or bind
        elseif string.find(props, "hotkey-overlay-title=null", 1, true) and byAction[action] then
          table.insert(byAction[action].chords, parseChord(chord))
        end
      end
    end
  end
end

-- Every typed word must appear in the category, the text or the keys.
local function matches(section, bind)
  local words = { section.title, bind.label }
  for _, keys in ipairs(bind.chords) do
    table.insert(words, table.concat(keys, "+"))
    table.insert(words, table.concat(keys, " "))
  end
  local haystack = string.lower(table.concat(words, " "))
  for word in string.gmatch(string.lower(query), "%S+") do
    if not string.find(haystack, word, 1, true) then
      return false
    end
  end
  return true
end

local function keycap(text)
  return ui.row({
    align = "center", justify = "center", paddingH = 7, paddingV = 2, minWidth = 26,
    radius = 6, fill = "primary/0.14", border = "primary/0.35", borderWidth = 1,
  }, { ui.label({ text = text, fontSize = 12, fontWeight = "medium", color = "primary" }) })
end

local function bindRow(bind)
  local caps = {}
  for index, keys in ipairs(bind.chords) do
    if index > 1 then
      table.insert(caps, ui.label({ text = "or", fontSize = 11, color = "on_surface_variant" }))
    end
    for _, key in ipairs(keys) do
      table.insert(caps, keycap(key))
    end
  end
  return ui.row({ align = "center", gap = 10 }, {
    ui.label({ text = bind.label, fontSize = 13, color = "on_surface", flexGrow = 1, maxLines = 2 }),
    ui.row({ align = "center", gap = 4 }, caps),
  })
end

local function render()
  local columns = { {}, {} }
  local heights = { 0, 0 }
  for _, section in ipairs(sections) do
    local rows = { ui.label({ text = section.title, fontSize = 14, fontWeight = "bold", color = "primary" }) }
    for _, bind in ipairs(section.binds) do
      if matches(section, bind) then
        table.insert(rows, bindRow(bind))
      end
    end
    if #rows > 1 then
      -- Into the shorter column.
      local side = heights[1] <= heights[2] and 1 or 2
      heights[side] += #rows + 1
      table.insert(columns[side], ui.column({
        key = section.title, gap = 7, padding = 14, radius = 12,
        fill = "surface_container/0.45", border = "outline_variant", borderWidth = 1,
      }, rows))
    end
  end

  local body
  if failure or heights[1] == 0 then
    body = ui.column({ key = "empty", flexGrow = 1, align = "center", justify = "center" }, {
      ui.label({ text = failure or "No shortcut found", color = "on_surface_variant" }),
    })
  else
    body = ui.scroll({ key = "list", flexGrow = 1 }, {
      ui.row({ gap = 12, align = "start" }, {
        ui.column({ gap = 12, flexGrow = 1, width = 470 }, columns[1]),
        ui.column({ gap = 12, flexGrow = 1, width = 470 }, columns[2]),
      }),
    })
  end

  panel.render(ui.column({ flexGrow = 1, gap = 14 }, {
    ui.row({ key = "header", align = "center", gap = 10 }, {
      ui.glyph({ name = "keyboard", size = 22, color = "primary" }),
      ui.label({ text = "Keyboard shortcuts", fontSize = 17, fontWeight = "bold", flexGrow = 1 }),
      -- A fresh key on each open: empty field, already focused.
      ui.input({
        key = `search-{openCount}`, width = 300, focus = true,
        placeholder = "Search: screenshot, volume…", onChange = "onSearch",
      }),
      ui.button({ glyph = "close", variant = "ghost", onClick = "onCloseClicked" }),
    }),
    body,
  }))
end

function onOpen(_context)
  openCount += 1
  query = ""
  load()
  render()
end

function onSearch(value)
  query = value
  render()
end

function onCloseClicked()
  panel.close()
end
