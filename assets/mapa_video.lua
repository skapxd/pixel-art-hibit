local S, O, PL = app.params.s, app.params.o, app.params.plan
local NIGHT = { ["Noche (luz)"] = true, ["Brillo"] = true, ["Luciernagas"] = true }
local TW, TH = 1280, 720
local tiles = { {"molino", 0, 1}, {"mercado", 1, 1}, {"pueblo", 1, 2} }
local function frameImg(spr, f, hideNight)
  local saved = {}
  for _, l in ipairs(spr.layers) do saved[l] = l.isVisible; if hideNight and NIGHT[l.name] then l.isVisible = false end end
  local im = Image(spr.width, spr.height, ColorMode.RGB); im:drawSprite(spr, f)
  for l, v in pairs(saved) do l.isVisible = v end
  if im.width ~= TW then im:resize(TW, TH) end   -- día 640x360 -> x2 exacto
  return im
end
local function planBg(mode)
  local plan = Image{fromFile = PL}; plan:resize(plan.width * 4, plan.height * 4)
  local pc = app.pixelColor
  for it in plan:pixels() do local c = it()
    local r, g, b = pc.rgbaR(c), pc.rgbaG(c), pc.rgbaB(c); local l = (r + g + b) / 3
    if mode == "noche" then r, g, b = r * 0.35, g * 0.38, b * 0.5 else r, g, b = (r + l) / 2 * 0.8, (g + l) / 2 * 0.8, (b + l) / 2 * 0.8 end
    it(pc.rgba(math.floor(r), math.floor(g), math.floor(b), 255)) end
  return plan
end
local spr = {}
for _, t in ipairs(tiles) do
  spr[t[1]] = { dia = app.open(S .. "/" .. t[1] .. "_noche.aseprite"), noche = app.open(S .. "/" .. t[1] .. "_noche_hd.aseprite") }
end
print("dur", spr.pueblo.dia.frames[1].duration, #spr.pueblo.dia.frames, #spr.pueblo.noche.frames)
for _, mode in ipairs({"dia", "noche"}) do
  local bg = planBg(mode)
  for f = 1, 16 do
    local o = Image(bg); 
    for _, t in ipairs(tiles) do
      local im = frameImg(spr[t[1]][mode], f, mode == "dia")
      o:drawImage(im, Point(t[2] * TW, t[3] * TH))
      if mode == "noche" then im:saveAs(string.format("%s/%s_%02d.png", O, t[1], f - 1)) end
    end
    o:saveAs(string.format("%s/mapa_%s_%02d.png", O, mode, f - 1))
  end
end
