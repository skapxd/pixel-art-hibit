-- Plano del pueblo en baja definición: 3x3 escenas de 320x180 (960x540 px de
-- escena). 1 px del plano = 4 px de escena. Sin texturas ni luz: solo zonas,
-- caminos, agua y edificios, para decidir la estructura antes de detallar.
-- Columnas A-C (oeste a este), filas 1-3 (norte a sur).
-- Uso: aseprite -b --script-param out=<carpeta> --script plano_pueblo.lua
local PW, PH = 240, 135
local out = app.params["out"] or "."
local pc = app.pixelColor
local floor, sqrt, max, min, abs = math.floor, math.sqrt, math.max, math.min, math.abs
local img = Image(PW, PH, ColorMode.RGB)

local function clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end
local function C(c, a) return pc.rgba(clamp(floor(c[1]), 0, 255), clamp(floor(c[2]), 0, 255), clamp(floor(c[3]), 0, 255), a or 255) end
local function shade(c, k) return { c[1] * k, c[2] * k, c[3] * k } end
local function hash(ix, iy, s)
  local n = (floor(ix) * 73856093) ~ (floor(iy) * 19349663) ~ (floor(s) * 83492791)
  n = (n ~ (n >> 13)) * 1274126177
  n = n ~ (n >> 16)
  return (n & 0xffff) / 65535
end
local function vnoise(x, y, sc, s)
  local gx, gy = x / sc, y / sc
  local ix, iy = floor(gx), floor(gy)
  local fx, fy = gx - ix, gy - iy
  fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
  local a, b = hash(ix, iy, s), hash(ix + 1, iy, s)
  local c, d = hash(ix, iy + 1, s), hash(ix + 1, iy + 1, s)
  return (a + (b - a) * fx) + ((c + (d - c) * fx) - (a + (b - a) * fx)) * fy
end
local function put(x, y, c, a)
  x, y = floor(x), floor(y)
  if x >= 0 and y >= 0 and x < PW and y < PH then
    if a and a < 255 then
      local p = img:getPixel(x, y)
      local k = a / 255
      c = { pc.rgbaR(p) * (1 - k) + c[1] * k, pc.rgbaG(p) * (1 - k) + c[2] * k, pc.rgbaB(p) * (1 - k) + c[3] * k }
    end
    img:drawPixel(x, y, C(c))
  end
end
local function rect(x0, y0, x1, y1, c) for y = floor(y0), floor(y1) do for x = floor(x0), floor(x1) do put(x, y, c) end end end
local function disc(cx, cy, r, c)
  for y = floor(cy - r), floor(cy + r) do for x = floor(cx - r), floor(cx + r) do
    if (x + 0.5 - cx) ^ 2 + (y + 0.5 - cy) ^ 2 <= r * r then put(x, y, c) end
  end end
end
-- coordenadas de escena (tile, x, y locales) a plano
local function P(tc, tr, x, y) return 80 * tc + x / 4, 45 * tr + y / 4 end

---------------------------------------------------------------------------
-- Pasto
local G = { {112,148,58}, {126,160,64}, {140,172,74} }
for y = 0, PH - 1 do for x = 0, PW - 1 do
  local n = vnoise(x, y, 10, 1) * 0.7 + vnoise(x, y, 4, 2) * 0.3
  put(x, y, G[(n < 0.42) and 1 or ((n < 0.66) and 2 or 3)])
end end

-- Loma de la iglesia (B1): dos curvas de nivel
local function hill(x, y) local dx, dy = (x + 0.5 - 122) / 36, (y + 0.5 - 16) / 15; return dx * dx + dy * dy end
for y = 0, 44 do for x = 80, 165 do
  local h = hill(x, y) + (vnoise(x, y, 6, 3) - 0.5) * 0.15
  if h < 1 then
    local c = (h < 0.5) and {160,186,84} or {148,178,78}
    if (h > 0.46 and h < 0.52) or h > 0.94 then c = {118,150,60} end
    put(x, y, c)
  end
end end

-- Río: baja de norte a sur por la columna A
local function riverX(y) return 40 + 7 * math.sin(y / 19 + 0.5) + 3 * math.sin(y / 7.3) end
local function riverHW(y) return 2.6 + 0.9 * vnoise(0, y, 12, 4) + ((y > 100) and 0.8 or 0) end
local function inRiver(x, y) return abs(x + 0.5 - riverX(y)) <= riverHW(y) end

-- Campos (A3 y C3): parcelas con surcos y setos
local function field(x0, y0, x1, y1, c, dir, seed)
  for y = y0, y1 do for x = x0, x1 do
    local cx = c
    if ((dir == "h") and (y % 2 == 0)) or ((dir == "v") and (x % 2 == 0)) then cx = shade(c, 0.86) end
    if x == x0 or x == x1 or y == y0 or y == y1 then
      cx = (hash(x, y, seed) < 0.75) and {72,104,46} or shade(c, 0.8)
    end
    if not inRiver(x, y) then put(x, y, cx) end
  end end
end
local WHEAT, PLOW, GREEN = {214,186,96}, {150,112,72}, {112,160,70}
field(2, 94, 30, 110, WHEAT, "h", 1)
field(2, 113, 26, 133, PLOW, "h", 2)
field(50, 94, 76, 109, GREEN, "v", 3)
field(52, 122, 77, 133, WHEAT, "h", 4)
field(212, 94, 237, 112, GREEN, "v", 5)
field(214, 116, 238, 133, WHEAT, "h", 6)
field(170, 122, 198, 133, PLOW, "h", 7)

-- Bosque (A1, C1 y bordes de B1)
local function inForest(x, y)
  local n = (vnoise(x, y, 7, 8) - 0.5) * 8
  if y > 46 + n then return false end
  if x < 80 then
    if abs(x + 0.5 - riverX(y)) < riverHW(y) + 3 then return false end
    if (x - 22) ^ 2 + ((y - 24) * 1.4) ^ 2 < 110 then return false end   -- claro del aserradero
    if y > 36 + n and x > 50 then return false end                       -- se abre hacia el molino
    return true
  end
  if x >= 160 then
    if y > 34 + n and x < 200 then return false end                      -- borde hacia el barrio este
    return true
  end
  return (x < 92 + n and y < 30 + n) or (x > 152 + n and y < 26 + n)
end
local trees = {}
for gy = -1, 48, 3 do for gx = -1, PW, 3 do
  local x, y = gx + hash(gx, gy, 9) * 2.5, gy + hash(gx, gy, 10) * 2.5
  if inForest(floor(x), floor(y)) then table.insert(trees, { x, y, 1.8 + hash(gx, gy, 11) * 1.2, hash(gx, gy, 12) < 0.25 }) end
end end
local function drawTree(t)
  local x, y, r, pine = t[1], t[2], t[3], t[4]
  local base = pine and {52,96,76} or {66,112,52}
  disc(x + 0.8, y + 0.8, r, {40,70,40})
  disc(x, y, r, base)
  disc(x - r * 0.35, y - r * 0.35, r * 0.45, shade(base, 1.3))
end
table.sort(trees, function(a, b) return a[2] < b[2] end)

-- Río (encima de los campos, debajo de los árboles de la orilla)
for y = 0, PH - 1 do for x = 0, 79 do
  local d = abs(x + 0.5 - riverX(y))
  local hw = riverHW(y)
  if d <= hw then
    local c = {58,118,160}
    if d > hw - 1 then c = {44,92,132} end
    if hash(x, y, 13) < 0.06 then c = {130,190,210} end
    put(x, y, c)
  elseif d <= hw + 1 then put(x, y, {150,140,100}) end
end end
for _, t in ipairs(trees) do drawTree(t) end

---------------------------------------------------------------------------
-- Caminos
local DIRT, DIRTE = {200,172,114}, {164,138,90}
local function road(pts, w)
  for pass = 1, 2 do
    for i = 1, #pts - 1 do
      local a, b = pts[i], pts[i + 1]
      local n = floor(sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2) * 3) + 1
      for k = 0, n do
        local t = k / n
        local x, y = a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t
        if pass == 1 then disc(x, y, w / 2 + 0.6, DIRTE) else disc(x, y, w / 2, DIRT) end
      end
    end
  end
end
-- eje norte-sur: iglesia, plaza del mercado, cruce del barrio sur
road({ {121, 21}, {119, 32}, {119.5, 45}, {119.5, 58} }, 3)
road({ {119.5, 74}, {120, 82}, {119, 90}, {119.5, 104}, {119.5, 118} }, 3.2)
-- eje este-oeste por el mercado: salida oeste, puente, plaza, barrio este, salida este
road({ {0, 72}, {18, 73}, {40, 71.5}, {62, 73}, {80, 74}, {96, 73.5} }, 3.2)
road({ {144, 73}, {160, 73.5}, {182, 72}, {204, 73}, {222, 72.5}, {240, 72} }, 3.2)
-- camino del barrio sur (es el camino este-oeste de la escena del pueblo)
road({ {44, 121}, {62, 120.5}, {80, 119}, {100, 118}, {120, 118.5}, {140, 118}, {160, 119}, {176, 118}, {190, 114} }, 3)
-- sendas: molino, aserradero, herrería
road({ {41, 72}, {46, 66}, {50, 60} }, 2)
road({ {50, 58}, {52, 46}, {44, 38}, {30, 29} }, 2)
road({ {186, 72}, {188, 62} }, 2)

-- Puente sobre el río
do
  local rx = riverX(72)
  for x = floor(rx - 5), floor(rx + 5) do
    for y = 70, 74 do put(x, y, (y == 70 or y == 74) and {96,66,42} or {168,124,74}) end
  end
end

-- Plaza del mercado (B2): la escena mercado_noche
do
  for y = 50, 85 do for x = 90, 152 do
    local dx, dy = (x + 0.5 - 120) / 28, (y + 0.5 - 71) / 12.5
    if dx * dx + dy * dy <= 1 + (vnoise(x, y, 4, 14) - 0.5) * 0.25 then
      put(x, y, (dx * dx + dy * dy > 0.88) and {150,144,132} or {178,172,158})
    end
  end end
  local fx, fy = P(1, 1, 160, 92)
  disc(fx, fy, 3, {150,146,140}); disc(fx, fy, 2, {70,140,170}); put(fx - 1, fy - 1, {180,230,240})
end
-- Cruce del barrio sur (B3): donde estaba el pozo queda una placita de tierra
do
  local cx, cy = P(1, 2, 158, 118)
  for y = cy - 5, cy + 5 do for x = cx - 9, cx + 9 do
    local dx, dy = (x + 0.5 - cx) / 9, (y + 0.5 - cy) / 5
    if dx * dx + dy * dy <= 1 then put(x, y, DIRT) end
  end end
  disc(cx + 2, cy - 1, 2, {66,112,52}); put(cx + 1, cy - 2, {100,150,70})    -- árbol viejo en el centro
end
-- Estanque del barrio sur
do
  local cx, cy = P(1, 2, 150, 164)
  for y = floor(cy - 3), floor(cy + 3) do for x = floor(cx - 7), floor(cx + 7) do
    local dx, dy = (x + 0.5 - cx) / 6.8, (y + 0.5 - cy) / 2.9
    if dx * dx + dy * dy <= 1 then put(x, y, (dy < -0.4) and {44,100,120} or {58,128,140}) end
  end end
end

---------------------------------------------------------------------------
-- Edificios: techo, pared abajo, sombra a la derecha
local function building(x0, y0, x1, y1, roof, wall, wallH)
  x0, y0, x1, y1 = floor(x0), floor(y0), floor(x1), floor(y1)
  wallH = wallH or max(1, floor((y1 - y0) * 0.35))
  rect(x1 + 1, y0 + 1, x1 + 1, y1 + 1, {60,80,40}); rect(x0 + 1, y1 + 1, x1 + 1, y1 + 1, {60,80,40})
  for y = y0, y1 do for x = x0, x1 do
    local c
    if y > y1 - wallH then c = wall else
      c = roof
      if y == y0 then c = shade(roof, 1.2) elseif y == y1 - wallH then c = shade(roof, 0.75) end
    end
    if x == x0 or x == x1 or y == y1 then c = shade(c, 0.6) end
    put(x, y, c)
  end end
end
local STONEW, WOODW = {176,170,160}, {176,128,78}
-- B2 (mercado): taberna y almacén, puestos
do
  local function H(x, y, w, rh, wh, roof, wall)
    local a, b = P(1, 1, x, y); local c, d = P(1, 1, x + w, y + rh + wh)
    building(a, b, c, d, roof, wall, floor(wh / 4))
  end
  H(14, 2, 86, 32, 26, {128,120,136}, STONEW)
  H(212, 8, 76, 30, 22, {184,134,80}, WOODW)
  for _, s in ipairs({ {56, 106, 38, {184,62,56}}, {226, 104, 38, {62,122,90}}, {82, 150, 36, {66,98,166}}, {202, 150, 36, {204,152,60}} }) do
    local a, b = P(1, 1, s[1], s[2] - 30); local c, d = P(1, 1, s[1] + s[3], s[2])
    for y = floor(b), floor(d) do for x = floor(a), floor(c) do
      local cc = (y < floor(b) + 4) and ((x % 2 == 0) and s[4] or {236,226,200}) or WOODW
      if y == floor(d) then cc = shade(WOODW, 0.6) end
      put(x, y, cc)
    end end
  end
  -- guirnalda
  for x = 110, 130 do put(x, 61 + floor(2 * math.sin((x - 110) / 20 * math.pi) + 0.5), {255,190,110}) end
end
-- B3 (pueblo): las cuatro casas de la escena
for _, h in ipairs({ {16, 12, 70, 34, 26, {138,132,128}, STONEW}, {200, 6, 80, 38, 26, {176,100,74}, WOODW},
                     {22, 134, 66, 28, 18, {108,124,150}, WOODW}, {214, 138, 74, 26, 17, {120,140,100}, STONEW} }) do
  local a, b = P(1, 2, h[1], h[2]); local c, d = P(1, 2, h[1] + h[3], min(180, h[2] + h[4] + h[5]))
  building(a, b, c, d, h[6], h[7], floor(h[5] / 4))
end
-- B1: iglesia con torre, casa del cura, cementerio
building(110, 9, 127, 20, {110,104,122}, STONEW, 3)
building(128, 3, 133, 20, {96,90,108}, STONEW, 3)
put(130, 2, {200,190,150}); put(131, 2, {200,190,150})
building(99, 16, 106, 22, {168,96,70}, STONEW, 2)
for y = 12, 23 do for x = 137, 152 do
  if x == 137 or x == 152 or y == 12 or y == 23 then put(x, y, {150,146,138}) end
end end
for gy = 0, 2 do for gx = 0, 3 do
  local x, y = 140 + gx * 3 + (gy % 2), 15 + gy * 3
  put(x, y, {220,216,206}); put(x, y + 1, {190,186,176}); put(x - 1, y, {200,196,186}); put(x + 1, y, {200,196,186})
end end
disc(150, 15, 1.6, {44,80,60})
-- A1: aserradero en el claro, con troncos
building(16, 20, 27, 26, {130,98,66}, WOODW, 2)
for i = 0, 2 do rect(18 + i * 3, 29, 19 + i * 3, 30, {150,108,66}); put(18 + i * 3, 29, {204,166,110}) end
-- A2: molino de agua con su rueda, y dos casas junto al puente
do
  local rx = riverX(57) + riverHW(57) + 1
  building(rx + 2, 51, rx + 12, 61, {150,92,64}, STONEW, 3)
  disc(rx, 58, 2.6, {96,66,42}); disc(rx, 58, 1.4, {150,110,70}); put(rx, 58, {96,66,42})
end
building(56, 76, 66, 83, {120,132,152}, WOODW, 2)
building(62, 60, 72, 67, {168,96,70}, STONEW, 2)
-- C2: barrio este con la herrería (fuego en la puerta)
building(164, 52, 176, 60, {150,98,70}, WOODW, 2)
building(181, 50, 195, 60, {84,80,88}, STONEW, 3)
put(190, 59, {255,150,60}); put(191, 59, {255,200,110})
building(201, 54, 213, 62, {176,120,80}, WOODW, 2)
building(168, 79, 180, 87, {120,140,110}, STONEW, 2)
building(190, 81, 204, 89, {170,90,70}, WOODW, 2)
building(214, 78, 226, 86, {128,120,136}, STONEW, 2)
-- C3: granja con granero, casa, pozo y cercos
building(174, 96, 190, 107, {170,70,56}, WOODW, 4)
building(196, 99, 207, 107, {150,112,80}, STONEW, 2)
disc(200, 113, 1.8, {150,146,140}); put(200, 113, {60,120,150})
for x = 168, 209 do if x % 2 == 0 then put(x, 92, {120,84,50}); put(x, 120, {120,84,50}) end end
for y = 92, 120 do if y % 2 == 0 then put(168, y, {120,84,50}); put(209, y, {120,84,50}) end end

-- Árboles sueltos (los de las escenas ya hechas, más algunos del plano)
local loose = {}
for _, t in ipairs({ {16, 80}, {304, 74}, {306, 14}, {22, 152}, {58, 168}, {292, 152}, {262, 170}, {118, 18}, {192, 26} }) do
  local x, y = P(1, 1, t[1], t[2]); table.insert(loose, { x, y, 2, false })
end
for _, t in ipairs({ {112, 30}, {133, 58}, {300, 26}, {306, 64}, {290, 94}, {8, 92}, {110, 162}, {196, 160}, {304, 152}, {6, 158}, {178, 30} }) do
  local x, y = P(1, 2, t[1], t[2]); table.insert(loose, { x, y, 2, false })
end
for _, t in ipairs({ {84, 64}, {88, 100}, {44, 88}, {150, 60}, {232, 60}, {228, 98}, {160, 100}, {6, 60}, {236, 130} }) do
  table.insert(loose, { t[1], t[2], 2.2, false })
end
table.sort(loose, function(a, b) return a[2] < b[2] end)
for _, t in ipairs(loose) do drawTree(t) end

---------------------------------------------------------------------------
-- Rótulos (letra de 3x5) y cuadrícula de escenas
local FONT = {
  A = {".#.","#.#","###","#.#","#.#"}, B = {"##.","#.#","##.","#.#","##."}, C = {".##","#..","#..","#..",".##"},
  D = {"##.","#.#","#.#","#.#","##."}, E = {"###","#..","##.","#..","###"}, G = {".##","#..","#.#","#.#",".##"},
  H = {"#.#","#.#","###","#.#","#.#"}, I = {"###",".#.",".#.",".#.","###"}, J = {"..#","..#","..#","#.#",".#."},
  L = {"#..","#..","#..","#..","###"}, M = {"#.#","###","###","#.#","#.#"}, N = {"##.","#.#","#.#","#.#","#.#"},
  O = {".#.","#.#","#.#","#.#",".#."}, P = {"##.","#.#","##.","#..","#.."}, Q = {".#.","#.#","#.#","##.",".##"},
  R = {"##.","#.#","##.","#.#","#.#"}, S = {".##","#..",".#.","..#","##."}, T = {"###",".#.",".#.",".#.",".#."},
  U = {"#.#","#.#","#.#","#.#","###"}, Z = {"###","..#",".#.","#..","###"}, F = {"###","#..","##.","#..","#.."},
  ["1"] = {".#.","##.",".#.",".#.","###"}, ["2"] = {"##.","..#",".#.","#..","###"}, ["3"] = {"##.","..#",".#.","..#","##."},
}
local function text(x, y, s, col)
  local glyphs = {}
  for _, cp in utf8.codes(s) do
    local ch = utf8.char(cp)
    if ch == "Í" then table.insert(glyphs, { FONT.I, true }) else table.insert(glyphs, { FONT[ch] }) end
  end
  local function each(fn)
    for i, g in ipairs(glyphs) do
      local gx = x + (i - 1) * 4
      if g[1] then
        for r = 1, 5 do for c = 1, 3 do if g[1][r]:sub(c, c) == "#" then fn(gx + c - 1, y + r - 1) end end end
        if g[2] then fn(gx + 1, y - 2) end
      end
    end
  end
  each(function(px, py)
    for dy = -1, 1 do for dx = -1, 1 do put(px + dx, py + dy, {28,26,30}, 200) end end
  end)
  each(function(px, py) put(px, py, col or {250,246,232}) end)
end
-- NPC: un punto por persona, del color de su ropa. Cada uno aparece una sola
-- vez en el mapa, donde lo pone su oficio. Los de las escenas hechas usan sus
-- coordenadas reales (pies del sprite: x + 4, y + 12).
do
  local function npc(px, py, c)
    px, py = floor(px), floor(py)
    -- figurita: contorno oscuro, cabeza clara y cuerpo del color de la ropa
    for y = py - 3, py + 1 do for x = px - 1, px + 1 do put(x, y, {30,24,30}) end end
    put(px, py - 2, {236,206,170})
    put(px, py, c); put(px, py - 1, c)
    put(px - 2, py, {30,24,30}); put(px + 2, py, {30,24,30}); put(px - 2, py - 1, {30,24,30}); put(px + 2, py - 1, {30,24,30})
    put(px - 1, py, c); put(px + 1, py, c); put(px - 1, py - 1, c); put(px + 1, py - 1, c)
  end
  local A2, B2, B3 = function(x, y) return P(0, 1, x + 4, y + 12) end, function(x, y) return P(1, 1, x + 4, y + 12) end, function(x, y) return P(1, 2, x + 4, y + 12) end
  local list = {
    { {B3(78, 106)}, {74,84,104} },     -- sereno
    { {B3(250, 59)}, {150,84,96} },     -- vecina
    { {B3(186, 109)}, {112,96,156} },   -- viajero (protagonista)
    { {B2(68, 47)}, {116,84,62} },      -- tabernero
    { {B2(64, 108)}, {124,92,150} },    -- clienta
    { {B2(72, 82)}, {150,74,60} },     -- vendedores
    { {B2(240, 80)}, {214,200,170} },
    { {B2(96, 126)}, {170,120,64} },
    { {B2(214, 126)}, {70,96,140} },
    { {A2(220, 70)}, {186,176,156} },   -- molinero
    { {A2(86, 138)}, {92,110,84} },     -- pescador
    { {104, 23}, {40,36,44} },        -- cura (B1, a la puerta de la iglesia)
    { {29, 28}, {140,90,60} },        -- aserrador (A1)
    { {190, 62}, {90,70,60} },        -- herrero (C2, frente a la fragua)
    { {182, 104}, {120,140,80} },     -- granjero (C3, junto al granero)
  }
  for _, n in ipairs(list) do
    local x, y = n[1][1], n[1][2]
    npc(x, y, n[2])
  end
end
text(106, 25, "IGLESIA"); text(138, 27, "CEMENTERIO")
text(6, 4, "BOSQUE"); text(196, 8, "BOSQUE"); text(4, 36, "ASERRADERO")
text(50, 30, "RÍO", {190,228,250})
text(10, 52, "MOLINO"); text(26, 78, "PUENTE")
text(106, 83, "MERCADO", {255,226,150})
text(170, 64, "HERRERO"); text(196, 91, "GRANJA"); text(204, 115, "POZO")
text(6, 88, "CAMPOS"); text(98, 110, "CRUCE"); text(126, 123, "ESTANQUE")

for x = 0, PW - 1 do
  for _, y in ipairs({ 45, 90 }) do if (x // 2) % 2 == 0 then put(x, y, {250,250,250}, 150) end end
end
for y = 0, PH - 1 do
  for _, x in ipairs({ 80, 160 }) do if (y // 2) % 2 == 0 then put(x, y, {250,250,250}, 150) end end
end
-- escenas ya hechas: borde dorado
for _, t in ipairs({ {1, 1}, {1, 2} }) do
  local x0, y0, x1, y1 = 80 * t[1] + 1, 45 * t[2] + 1, 80 * t[1] + 79, 45 * t[2] + 44
  for x = x0, x1 do put(x, y0, {255,206,90}); put(x, y1, {255,206,90}) end
  for y = y0, y1 do put(x0, y, {255,206,90}); put(x1, y, {255,206,90}) end
end
local cols = { "A", "B", "C" }
for r = 0, 2 do for c = 0, 2 do text(80 * c + 70 - ((c == 2) and 1 or 0), 45 * r + 38, cols[c + 1] .. tostring(r + 1), {200,200,210}) end end

local spr = Sprite(PW, PH, ColorMode.RGB)
spr.cels[1].image = img
spr:saveAs(out .. "/plano_pueblo.aseprite")
