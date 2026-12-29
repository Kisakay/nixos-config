--!nonstrict
-- CPU and RAM, refreshed while the panel is open.

local open = false

local function row(name, percent, detail)
  local color = percent >= 90 and "error" or "primary"
  return ui.column({ key = name, gap = 6 }, {
    ui.row({ gap = 8, align = "center" }, {
      ui.label({ text = name, fontSize = 13, fontWeight = "bold", flexGrow = 1 }),
      ui.label({ text = detail, fontSize = 12, color = "on_surface_variant" }),
    }),
    ui.progress({ progress = math.clamp(percent / 100, 0, 1), fill = color, track = "surface_container", height = 6, radius = 3 }),
  })
end

local function render()
  local stats = noctalia.systemStats()
  if not stats then
    panel.render(ui.label({ text = "System monitor is disabled", color = "on_surface_variant" }))
    return
  end
  local cpu, ram = stats.cpu.usagePercent or 0, stats.ram.usagePercent or 0
  local cpuText = string.format("%.0f %%", cpu)
  if stats.cpu.tempC then
    cpuText ..= string.format(" · %.0f °C", stats.cpu.tempC)
  end
  local ramText = string.format("%.1f / %.1f GB · %.0f %%", (stats.ram.usedMb or 0) / 1024, (stats.ram.totalMb or 0) / 1024, ram)
  panel.render(ui.column({ flexGrow = 1, gap = 16, justify = "center" }, {
    row("CPU", cpu, cpuText),
    row("RAM", ram, ramText),
  }))
end

function onOpen(_context)
  open = true
  render()
end

function onClose()
  open = false
end

function update()
  if open then
    render()
  end
end

noctalia.setUpdateInterval(2000)
