-- Vista previa de los NPC: --script-param src=<npc_sprites.lua> ref=<personaje.png> o=<png> s=<escala>
dofile(app.params.src)
local sc = tonumber(app.params.s or 6)
local order = { "sereno","vecina","molinero","pescador","tabernero","clienta","frutera","panadero","tejedora","pescadero" }
local cellW, cellH = 44, 46
local W = cellW * (#order + 1)
local img = Image(W, cellH, ColorMode.RGB)
img:clear(Color{r=196,g=170,b=120})
local function put(x, y, c, a)
  if x < 0 or y < 0 or x >= W or y >= cellH then return end
  if a then
    local o = img:getPixel(x, y)
    local R, G, B = app.pixelColor.rgbaR(o), app.pixelColor.rgbaG(o), app.pixelColor.rgbaB(o)
    local t = a / 255
    img:drawPixel(x, y, app.pixelColor.rgba(math.floor(R+(c[1]-R)*t), math.floor(G+(c[2]-G)*t), math.floor(B+(c[3]-B)*t), 255))
  else img:drawPixel(x, y, app.pixelColor.rgba(c[1], c[2], c[3], 255)) end
end
-- personaje de referencia (primer frame de la hoja)
local ok, ref = pcall(function() return Image{fromFile=app.params.ref} end)
if ok and ref then
  for yy = 0, math.min(ref.height, 40) - 1 do for xx = 0, 39 do
    local p = ref:getPixel(xx, yy)
    if app.pixelColor.rgbaA(p) > 0 then img:drawPixel(xx + 2, yy + 4, p) end
  end end
end
for i, name in ipairs(order) do
  local SP = NPC_SPRITES[name]
  if SP then
    local pal = {}
    for k, v in pairs(NPC_PAL) do pal[k] = v end
    for k, v in pairs(SP.pal or {}) do pal[k] = v end
    pal.Z = (SP.pal or {}).W2 or pal.W
    local rows = {}
    for k, r in ipairs(SP.rows) do rows[k] = r end
    if SP.ext then for k = 1, 3 do rows[#rows + 1] = SP.ext end end
    local hh, ww = #rows, #rows[1]
    local x0 = i * cellW + math.floor((cellW - ww) / 2)
    local y0 = cellH - 3 - hh
    -- sombra de contacto
    for dx = -5, 5 do put(x0 + math.floor(ww/2) + dx + (SP.fx or 0), cellH - 3, {120,96,64}, 120) end
    for y, r in ipairs(rows) do
      for x = 1, #r do
        local ch = r:sub(x, x)
        if ch ~= "." and pal[ch] then put(x0 + x - 1, y0 + y - 1, pal[ch]) end
      end
    end
    for _, ln in ipairs(SP.lines or {}) do
      local ax, ay, bx, by = ln[1], ln[2], ln[3], ln[4]
      local L = math.max(math.abs(bx-ax), math.abs(by-ay))
      for k = 0, L do
        local t = k / math.max(L, 1)
        local qx, qy = math.floor(x0 + ax + (bx-ax)*t + 0.5), math.floor(y0 + ay + (by-ay)*t + 0.5)
        put(qx, qy, pal[ln[5]], ln[6])
        if ln[7] and t < ln[7] then put(qx, qy + 1, pal.c) end
      end
    end
    if SP.ext then -- mostrador tapando la parte baja, como en el puesto
      for y = cellH - 9, cellH - 1 do for x = x0 - 3, x0 + ww + 2 do put(x, y, y == cellH - 9 and {200,150,90} or {150,100,56}) end end
    end
  end
end
img:resize(W * sc, cellH * sc)
img:saveAs(app.params.o)
