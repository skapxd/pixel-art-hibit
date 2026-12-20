-- Molino de agua y puente (escena A2 del plano), al oeste del mercado.
-- Misma técnica y sistema de luz que pueblo_noche.lua.
-- Técnica: tejas y ladrillos grandes con luz arriba-izquierda, contornos del color
-- del objeto, follaje en racimos, bordes de pasto orgánicos. Luz nocturna animada.
-- Uso: aseprite -b --script-param out=<carpeta> --script molino_noche.lua

-- Escala del mundo: 2 = personajes de ~16x26 px. Las posiciones y tamaños de
-- los objetos se multiplican por S; las texturas (tejas, ladrillos, tablas,
-- piedras) conservan su tamaño en px, así que a mayor escala, más detalle.
SCALE = 2
local S = SCALE
local W, H = 320 * S, 180 * S
local out = app.params["out"] or "."
local pc = app.pixelColor
local floor, sqrt, max, min, abs = math.floor, math.sqrt, math.max, math.min, math.abs

local function clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end
local function C(c, a)
  return pc.rgba(clamp(floor(c[1]), 0, 255), clamp(floor(c[2]), 0, 255), clamp(floor(c[3]), 0, 255), floor(a or c[4] or 255))
end
local function shade(c, k) return { c[1] * k, c[2] * k, c[3] * k } end

local BAYER = { {0,8,2,10}, {12,4,14,6}, {3,11,1,9}, {15,7,13,5} }
local function bayer(x, y) return (BAYER[(y % 4) + 1][(x % 4) + 1] + 0.5) / 16 end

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
  local top = a + (b - a) * fx
  local bot = c + (d - c) * fx
  return top + (bot - top) * fy
end

-- Escena A2: al oeste del mercado (B2). En coordenadas del pueblo (B3), su
-- esquina está en (-320, -180). El ruido usa coordenadas globales, así el
-- pasto y los caminos siguen sin corte al cruzar a las escenas vecinas.
OX, OY = -320 * SCALE, -180 * SCALE
local vnoiseRaw = vnoise
vnoise = function(x, y, sc, s) return vnoiseRaw(x + OX, y + OY, sc, s) end
-- ruido en coordenadas globales de escala 1 (las formas de caminos se calculan ahí)
vn1 = function(x, y, sc, s) return vnoiseRaw(x + OX / SCALE, y + OY / SCALE, sc, s) end

local function newImg() return Image(W, H, ColorMode.RGB) end
-- OWN registra qué árbol o arbusto ocupa cada píxel de la capa Árboles (para la luz)
-- OWN: qué objeto ocupa cada píxel de las capas de objetos (para la luz)
-- EMIT: píxeles que emiten luz (vidrios encendidos): la noche no los oscurece
-- BLOCK: bases de objetos que tapan la luz según su altura
local OWN, curOwner, OWNIMG, EMIT, BLOCK = {}, nil, {}, {}, {}
local function set(img, x, y, c)
  x, y = floor(x), floor(y)
  if x >= 0 and y >= 0 and x < W and y < H then
    img:drawPixel(x, y, c)
    if OWNIMG[img] then OWN[y * W + x] = curOwner or false end
  end
end
local function emit(x0, y0, x1, y1)
  for y = y0, y1 do for x = x0, x1 do
    if x >= 0 and y >= 0 and x < W and y < H then EMIT[y * W + x] = true end
  end end
end
local function addBlock(x0, y0, x1, y1, hb, o)
  table.insert(BLOCK, { x0, y0, x1, y1, hb = hb, o = o })
end
local function setc(img, x, y, c, a) set(img, x, y, C(c, a)) end
local function rect(img, x0, y0, x1, y1, c)
  for y = y0, y1 do for x = x0, x1 do set(img, x, y, c) end end
end
local function ellipse(img, cx, cy, rx, ry, c)
  for y = floor(cy - ry), floor(cy + ry) do
    for x = floor(cx - rx), floor(cx + rx) do
      local dx, dy = (x - cx) / rx, (y - cy) / ry
      if dx * dx + dy * dy <= 1 then set(img, x, y, c) end
    end
  end
end
local function line(img, x0, y0, x1, y1, c)
  local n = max(abs(x1 - x0), abs(y1 - y0))
  for i = 0, n do
    local t = (n == 0) and 0 or i / n
    set(img, x0 + (x1 - x0) * t + 0.5, y0 + (y1 - y0) * t + 0.5, c)
  end
end
local function sprite(img, x0, y0, rows, pal)
  for j, row in ipairs(rows) do
    for i = 1, #row do
      local ch = row:sub(i, i)
      if pal[ch] then setc(img, x0 + i - 1, y0 + j - 1, pal[ch]) end
    end
  end
end

---------------------------------------------------------------------------
-- Antialiasing a mano (arte subpíxel). En los escalones de una diagonal o de
-- una curva va un píxel de tono intermedio: dos tonos según cuánto ocuparía el
-- trazo ese píxel. El tono es el color del trazo con alfa, así se mezcla con lo
-- que haya detrás (pasto, piedra, agua). Nada en rectas ni en tramos de 45°, y
-- solo sobre píxeles vacíos de la capa.
---------------------------------------------------------------------------
AA_LV = { { 0.34, 150 }, { 0.17, 80 } }   -- { cobertura mínima, alfa del tono }
function aaAlpha(cov)
  for _, l in ipairs(AA_LV) do if cov >= l[1] then return l[2] end end
end
function aaFree(img, x, y)
  return x >= 0 and y >= 0 and x < W and y < H and pc.rgbaA(img:getPixel(x, y)) == 0
end
-- trazo de 1 px dado por sus píxeles, en orden por el eje mayor. Se arma en
-- tramos (píxeles seguidos a la misma altura) y en cada escalón entre dos
-- tramos van tonos intermedios en las dos esquinas de adentro: más píxeles y
-- más fuertes cuanto más largo el tramo. Tramos de 1 px (45°): nada. Un tramo
-- de 2 o 3 px solo pone su esquina si es un quiebre en una línea de 45° (el
-- otro tramo mide 1); entre tramos cortos (pendiente 1:2, 1:3) el tono quedaría
-- pegado a todo lo largo del trazo y lo engordaría.
function aaPath(img, pts, steep, c, a)
  local runs = {}
  for _, p in ipairs(pts) do
    local u, v = steep and p[2] or p[1], steep and p[1] or p[2]
    local r = runs[#runs]
    if r and r.v == v then r.u1 = u else table.insert(runs, { v = v, u0 = u, u1 = u }) end
  end
  local function put(u, v, cov)
    local al = aaAlpha(cov)
    if not al then return end
    local x, y = steep and v or u, steep and u or v
    if aaFree(img, x, y) then set(img, x, y, C(c, al * (a or 255) / 255)) end
  end
  local function ok(L, Lo) return L >= 4 or (L >= 2 and Lo == 1) end
  for i = 1, #runs - 1 do
    local r1, r2 = runs[i], runs[i + 1]
    if abs(r2.v - r1.v) == 1 then
      local L1, L2 = abs(r1.u1 - r1.u0) + 1, abs(r2.u1 - r2.u0) + 1
      local d = (r2.u0 > r1.u1) and 1 or -1
      for k = 1, 3 do
        if ok(L1, L2) then put(r1.u1 - d * (k - 1), r2.v, 0.5 - (k - 0.5) / L1) end
        if ok(L2, L1) then put(r2.u0 + d * (k - 1), r1.v, 0.5 - (k - 0.5) / L2) end
      end
    end
  end
end
-- mismas muestras que el trazo sólido (i / n); tmax corta el trazo antes del final
function aaLine(img, x0, y0, x1, y1, c, a, tmax)
  local dx, dy = x1 - x0, y1 - y0
  local n = max(abs(dx), abs(dy))
  if n == 0 then return end
  local pts = {}
  for i = 0, n do
    local t = i / n
    if tmax and t >= tmax then break end
    table.insert(pts, { floor(x0 + dx * t + 0.5), floor(y0 + dy * t + 0.5) })
  end
  aaPath(img, pts, abs(dy) > abs(dx), c, a)
end
-- contorno de una forma grande. inside(fx, fy) en coordenadas continuas (el
-- píxel x ocupa [x, x + 1)); nrm(fx, fy): normal hacia afuera. Cada píxel de
-- afuera pegado a la forma toma el color del píxel de la forma que tiene al
-- lado (hacia adentro) con alfa según su cobertura (muestreo 4x4).
-- opt.over: el píxel de afuera ya está pintado en la misma capa (agua, junta
--   del empedrado): el tono se mezcla con ese color en vez de ir con alfa.
-- opt.runs: el tramo de 45° se decide por el largo real de los escalones de la
--   silueta (tramo de 1 px = 45°, sin AA) y no por la normal.
AA_DIAG = 1.35   -- |nx|/|ny| dentro de este margen = tramo de 45°: sin AA
function aaShape(img, x0, y0, x1, y1, inside, nrm, skip, opt)
  opt = opt or {}
  local function inPx(x, y) return inside(x + 0.5, y + 0.5) end
  -- fila (o columna) del primer píxel de la forma en esa columna (o fila),
  -- buscando desde 3 px afuera hacia adentro
  local function edge(x, y, horiz, s)
    local st = (horiz and y or x) + 3 * s
    for k = 0, 9 do
      local u = st - s * k
      if (horiz and inPx(x, u)) or (not horiz and inPx(u, y)) then return u end
    end
  end
  local list = {}
  for y = y0, y1 do for x = x0, x1 do
    if not inPx(x, y) and (opt.over or aaFree(img, x, y)) and not (skip and skip(x, y)) then
      local near = false
      for j = -1, 1 do for i = -1, 1 do if inPx(x + i, y + j) then near = true end end end
      if near then
        local cov = 0
        for j = 0, 3 do for i = 0, 3 do if inside(x + (i + 0.5) / 4, y + (j + 0.5) / 4) then cov = cov + 1 end end end
        local al = aaAlpha(cov / 16)
        if al then
          local nx, ny = nrm(x + 0.5, y + 0.5)
          local ax, ay = abs(nx), abs(ny)
          local flat
          if opt.runs then
            local horiz = ay >= ax
            local s = horiz and ((ny > 0) and 1 or -1) or ((nx > 0) and 1 or -1)
            local e0 = edge(x, y, horiz, s)
            local em = horiz and edge(x - 1, y, true, s) or edge(x, y - 1, false, s)
            local ep = horiz and edge(x + 1, y, true, s) or edge(x, y + 1, false, s)
            flat = e0 ~= nil and (em == e0 or ep == e0)
          else
            flat = ax > ay * AA_DIAG or ay > ax * AA_DIAG
          end
          if flat then
            local best, bc = -1e9, nil
            for _, d in ipairs({ {1,0}, {-1,0}, {0,1}, {0,-1} }) do
              local qx, qy = x + d[1], y + d[2]
              if inPx(qx, qy) and not aaFree(img, qx, qy) then
                local sc = -(d[1] * nx + d[2] * ny)
                if sc > best then best, bc = sc, img:getPixel(qx, qy) end
              end
            end
            if bc then table.insert(list, { x, y, bc, al }) end
          end
        end
      end
    end
  end end
  for _, p in ipairs(list) do
    local c = p[3]
    if opt.over then
      local e, t = img:getPixel(p[1], p[2]), p[4] / 255
      local function mix(f) return floor(f(e) + (f(c) - f(e)) * t + 0.5) end
      set(img, p[1], p[2], pc.rgba(mix(pc.rgbaR), mix(pc.rgbaG), mix(pc.rgbaB), math.max(pc.rgbaA(e), pc.rgbaA(c))))
    else
      set(img, p[1], p[2], pc.rgba(pc.rgbaR(c), pc.rgbaG(c), pc.rgbaB(c), floor(p[4] * pc.rgbaA(c) / 255)))
    end
  end
end

---------------------------------------------------------------------------
-- Paleta (colores "de día"; la capa Noche los oscurece)
---------------------------------------------------------------------------
local G = { dark = {108,138,52}, base = {132,160,62}, light = {154,178,74}, rim = {80,110,44}, tuft = {92,124,48} }
local DIRT = { base = {196,170,112}, light = {212,188,128}, dark = {176,150,98}, ao = {150,126,84} }
local STONE = { {172,166,154}, {160,154,144}, {184,178,166} }
local MORTAR = {112,106,102}
local WOOD = { base = {170,124,72}, hi = {204,158,96}, lo = {136,96,58}, line = {98,66,42}, out = {74,50,34} }
local FOL = {
  green  = { out = {60,86,40}, dark = {98,128,46}, base = {134,162,58}, hi = {170,190,80}, top = {204,212,112} },
  -- otoño apagado de noche: ocre, no crema, para que no compita con los faroles
  autumn = { out = {78,52,30}, dark = {118,82,40}, base = {146,106,50}, hi = {164,124,60}, top = {176,140,76} },
  -- pino: verde azulado oscuro, distinto de los frondosos
  pine   = { out = {30,58,50}, dark = {44,86,70}, base = {62,112,84}, hi = {86,138,98}, top = {118,164,112} },
  -- arbusto rojizo (agracejo): vino apagado, no compite con los faroles
  shrubRed = { out = {72,34,36}, dark = {112,52,50}, base = {146,72,62}, hi = {172,96,74}, top = {196,124,90} },
}

---------------------------------------------------------------------------
-- Datos de la escena
---------------------------------------------------------------------------
local houses = {
  -- molino (piedra, tejas rojas) y choza del pescador al otro lado del río
  { x = 188, y = 4, w = 74, roofH = 30, wallH = 26, door = 8, windows = {64}, chimney = 18,
    lantern = true, roofC = {172,104,72}, wallType = "stone" },
  { x = 26, y = 32, w = 54, roofH = 22, wallH = 16, door = 22, windows = {6, 40},
    lantern = true, roofC = {118,130,150}, wallType = "wood" },
}
for i, h in ipairs(houses) do
  for _, k in ipairs({ "x", "y", "w", "roofH", "wallH", "door", "chimney" }) do if h[k] then h[k] = h[k] * S end end
  if h.windows then for j = 1, #h.windows do h.windows[j] = h.windows[j] * S end end
  h.seed = 40 + i
  h.wallTop = h.y + h.roofH
  h.wallBot = h.wallTop + h.wallH - 1
  h.doorX = h.x + h.door
end

local lamps = { {100, 106}, {154, 104}, {30, 128}, {290, 106} }
local trees = {
  {12, 18, 10, "pine"}, {64, 8, 9, "pine"}, {116, 6, 8, "pine"}, {98, 70, 8, "autumn", "izq"},
  {14, 152, 11, "green", "ancho"}, {80, 162, 9, "pine"}, {300, 22, 10, "pine"}, {296, 66, 9, "green", "alto"},
  {184, 160, 10, "autumn", "ancho"}, {300, 160, 9, "green", "der"},
}
local bushes = { {150, 150, 5}, {64, 96, 5}, {10, 84, 5}, {300, 94, 6}, {176, 98, 5}, {222, 150, 5} }
local rocks = { {40, 140, 6, 4}, {206, 132, 7, 5} }
local well = {-200, -200}
local pond = {-200, -200, 1, 1}
local hero = {-60, -60}
SCENE = "molino_noche"   -- globales: el script HD los lee y no cuentan en el límite de 200 locales
REFL = { {130, 94}, {118, 130} }

-- Río: el mismo trazado que en el plano (plano_pueblo.lua), escalado x4.
-- Fila de plano = 45 + y / 4 (esta escena es la fila 2 del plano).
-- riverX1/riverHW1 en escala 1; riverX/riverHW en px de la escena.
function riverX1(y)
  local yp = 45 + y / 4
  return 4 * (40 + 7 * math.sin(yp / 19 + 0.5) + 3 * math.sin(yp / 7.3))
end
function riverHW1(y)
  local yp = 45 + y / 4
  return 4 * (2.6 + 0.9 * vnoiseRaw(0, yp, 12, 4) + ((yp > 100) and 0.8 or 0))
end
local function riverX(y) return riverX1(y / S) * S end
local function riverHW(y) return riverHW1(y / S) * S end
local function inRiver(x, y)
  local d = x + 0.5 - riverX(y)
  local hw = riverHW(y) + (vnoise(x, y, 6 * S, d < 0 and 41 or 42) - 0.5) * 3 * S
  return math.abs(d) <= hw
end
-- Canal del molino: sale del río aguas arriba, pasa bajo la rueda, cruza bajo
-- el camino por una alcantarilla y sigue al sur a regar los campos (A3).
CANAL = { {160, 62}, {196, 66}, {232, 68}, {254, 76}, {262, 94}, {258, 114}, {246, 140}, {250, 165}, {252, 184} }
for _, p in ipairs(CANAL) do p[1], p[2] = p[1] * S, p[2] * S end
local inCanal
do
  local CH = {}
  for y = 0, H - 1 do for x = 140 * S, W - 1 do
    local best = 1e9
    for i = 1, #CANAL - 1 do
      local a, b = CANAL[i], CANAL[i + 1]
      local vx, vy = b[1] - a[1], b[2] - a[2]
      local t = clamp(((x + 0.5 - a[1]) * vx + (y + 0.5 - a[2]) * vy) / (vx * vx + vy * vy), 0, 1)
      local dx, dy = x + 0.5 - (a[1] + vx * t), y + 0.5 - (a[2] + vy * t)
      best = math.min(best, dx * dx + dy * dy)
    end
    CH[y * W + x] = math.sqrt(best)
  end end
  inCanal = function(x, y)
    local d = CH[y * W + x]
    return d ~= nil and d <= (5 + (vnoise(x, y, 5 * S, 43) - 0.5) * 1.6) * S
  end
end
local function inWater(x, y)
  if x < 0 or y < 0 or x >= W or y >= H then return false end
  return inRiver(x, y) or inCanal(x, y)
end
BRIDGE = { x0 = floor(riverX(116 * S) - riverHW(116 * S)) - 8 * S, x1 = floor(riverX(116 * S) + riverHW(116 * S)) + 8 * S, y0 = 109 * S, y1 = 122 * S }
-- NPC: el molinero junto a la senda de su puerta; un pescador con farol en
-- la orilla oeste, río abajo del puente
-- (en escala 1: la tabla se multiplica por S más abajo)
NPCS = {
  { 216, 80, spr = "molinero" },
  { floor(riverX1(150) - riverHW1(150)) - 12, 134, spr = "pescador", lantern = true },
}

---------------------------------------------------------------------------
-- Máscaras: caminos de tierra, plaza y estanque
---------------------------------------------------------------------------
-- Datos de la escena a la escala del mundo
for _, l in ipairs(lamps) do l[1], l[2] = l[1] * S, l[2] * S end
for _, t in ipairs(trees) do t[1], t[2], t[3] = t[1] * S, t[2] * S, t[3] * S end
for _, b in ipairs(bushes) do b[1], b[2], b[3] = b[1] * S, b[2] * S, b[3] * S end
for _, r in ipairs(rocks) do for k = 1, 4 do r[k] = r[k] * S end end
for k = 1, 2 do well[k] = well[k] * S; hero[k] = hero[k] * S end
for k = 1, 4 do pond[k] = pond[k] * S end
for _, n in ipairs(NPCS or {}) do n[1], n[2] = n[1] * S, n[2] * S end
for _, r in ipairs(REFL or {}) do r[1], r[2] = r[1] * S, r[2] * S end
-- Geometría del empedrado: distancia real (en px) al pie del brocal, que es una
-- elipse de 10x5 centrada en (158,121). Cada anillo tiene el mismo ancho en px
-- en todo su contorno, y la posición a lo largo del anillo se mide en px de arco
-- (las piedras de una hilada salen del mismo largo).
local PCX, PCY, PRX, PRY = well[1], well[2] + 7 * S, 10 * S, 5 * S
local ESAMP = {}
do
  local N, acc, phi0 = 720, 0, nil
  local px, py
  for i = 0, N do
    local t = -math.pi + i / N * math.pi * 2
    local x, y = PCX + PRX * math.cos(t), PCY + PRY * math.sin(t)
    local phi = math.atan(PRX * math.sin(t), PRY * math.cos(t))   -- normal hacia afuera
    if phi0 then
      while phi < phi0 - math.pi do phi = phi + math.pi * 2 end
      while phi > phi0 + math.pi do phi = phi - math.pi * 2 end
    end
    if px then acc = acc + sqrt((x - px) ^ 2 + (y - py) ^ 2) end
    ESAMP[i] = { x, y, acc, phi }
    px, py, phi0 = x, y, phi
  end
  ESAMP.n, ESAMP.len, ESAMP.phiStart = N, acc, ESAMP[0][4]
end
-- PD: distancia al pie del brocal (negativa adentro); PA: arco del pie; PPHI: normal
local PD, PA, PPHI = {}, {}, {}
for y = 60 * S, 176 * S do for x = 96 * S, 222 * S do
  local fx, fy = x + 0.5, y + 0.5
  local best, bi = 1e9, 0
  for i = 0, ESAMP.n - 1, 2 do
    local s = ESAMP[i]
    local dd = (fx - s[1]) ^ 2 + (fy - s[2]) ^ 2
    if dd < best then best, bi = dd, i end
  end
  for i = max(0, bi - 2), min(ESAMP.n - 1, bi + 2) do
    local s = ESAMP[i]
    local dd = (fx - s[1]) ^ 2 + (fy - s[2]) ^ 2
    if dd < best then best, bi = dd, i end
  end
  local dx, dy = (fx - PCX) / PRX, (fy - PCY) / PRY
  local inside = dx * dx + dy * dy < 1
  local k = y * W + x
  PD[k] = inside and -sqrt(best) or sqrt(best)
  PA[k] = ESAMP[bi][3]
  PPHI[k] = ESAMP[bi][4] - ESAMP.phiStart
end end
local function footDist(x, y)
  local d = PD[y * W + x]
  return d or 99
end
-- Ensanche de tierra, primera pasada: generoso (las hiladas completas entran
-- enteras al este, norte y oeste; hacia el sur se achica para que el pasto
-- festonee cerca del cordón). Después de ubicar las piedras se recorta para que
-- siga a la última hilada (ver más abajo).
local function inPlazaRaw(x, y) return false end
-- Caminos de tierra: el eje serpentea apenas, el ancho cambia en tramos (se
-- angosta donde se pisa menos) y se abre en los cruces y en las entradas.
-- Cerca de la plaza el camino este-oeste queda centrado en y=114 (las lenguas
-- de empedrado entran por su eje).
local function bump(v, c, s) local t = (v - c) / s; return math.exp(-t * t) end
local function inRoadRaw(x, y)
  x, y = x / S, y / S
  local vnoise = vn1
  local B0, B1 = BRIDGE.x0 / S, BRIDGE.x1 / S
  local riverX, riverHW = riverX1, riverHW1
  -- camino este-oeste: el camino oeste del mercado con las mismas fórmulas
  -- (en coordenadas del mercado, xm = x - 320), se angosta en el puente
  local xm = x + OX / S
  local cy = 116 + 2.4 * math.sin(xm / 23 + 0.3)
  local hw = 7.6 + (vnoise(x, 0, 30, 24) - 0.5) * 3.5
  local nb = bump(x, (B0 + B1) / 2, 34)
  hw = hw * (1 - nb) + 6.2 * nb
  cy = cy * (1 - nb) + 115.5 * nb
  if y >= cy - hw + (vnoise(x, 0, 7, 25) - 0.5) * 3 * (1 - nb) and y <= cy + hw + (vnoise(x, 0, 7, 26) - 0.5) * 3 * (1 - nb) then return true end
  -- entradas: de la puerta al camino
  for _, h in ipairs(houses) do
    if y > h.wallBot / S and y < 112 then
      local cx = h.doorX / S + 5 + (vnoise(0, y, 9, h.seed) - 0.5) * 2.4
      local half = 5 + 3 * clamp((y - 100) / 8, 0, 1) + (vnoise(0, y, 5, h.seed + 3) - 0.5) * 1.6
      if abs(x - cx) <= half then return true end
    end
  end
  -- senda hacia el norte (al bosque y al aserradero, escena A1), por la orilla este
  if y < 104 then
    local sx = riverX(y) + riverHW(y) + 9 + 2 * math.sin(y / 13)
    if y < 60 and abs(x - sx) <= 3.2 + (vnoise(0, y, 6, 44) - 0.5) * 1.5 then return true end
  end
  return false
end
local function inPathRaw(x, y) return (inRoadRaw(x, y) or inPlazaRaw(x, y)) and not inWater(x, y) end
-- Orilla del estanque: una elipse deformada por ondas lentas (un lóbulo al
-- oeste, una entrada al noreste) y, encima, un corrimiento en px de la orilla:
-- arriba y abajo entrantes y salientes de 2 a 3 px (que ningún tramo quede
-- recto), y en los costados ondas cortas para que las diagonales no sean
-- escaleras parejas.
local function pondR(a)
  return 1 + 0.07 * math.sin(2 * a + 0.6) + 0.06 * math.sin(3 * a + 2.1) + 0.035 * math.sin(5 * a + 4.0)
end
local PL = { pond[1] / S, pond[2] / S, pond[3] / S, pond[4] / S }
local function pondOff(x, y)
  local s = clamp((PL[2] - y) / 8 + 0.5, 0, 1)          -- 1 arriba, 0 abajo
  local top = 1.5 * math.sin(x / 3.9 + 0.7) + 0.75 * math.sin(x / 2.1 + 2.3)
  local bot = 1.6 * math.sin(x / 3.6 + 2.9) + 0.7 * math.sin(x / 2.3 + 0.4)
  local oy = top * s + bot * (1 - s)
  local ox = 1.1 * math.sin(y / 1.8 + ((x < PL[1]) and 0.5 or 2.2))
  return ox, oy
end
local function inPond(x, y)
  if true then return inWater(x, y) end
  x, y = (x + 0.5) / S - 0.5, (y + 0.5) / S - 0.5
  local ox, oy = pondOff(x, y)
  local dx, dy = (x - ox - PL[1]) / PL[3], (y - oy - PL[2]) / PL[4]
  local r = pondR(math.atan(dy, dx))
  return dx * dx + dy * dy <= r * r
end

local PATH, PLAZA = {}, {}
for y = 0, H - 1 do for x = 0, W - 1 do
  PATH[y * W + x] = inPathRaw(x, y)
  PLAZA[y * W + x] = inPlazaRaw(x, y)
end end
local function isPath(x, y)
  if x < 0 or y < 0 or x >= W or y >= H then return false end
  return PATH[y * W + x]
end
local function isPlaza(x, y)
  if x < 0 or y < 0 or x >= W or y >= H then return false end
  return PLAZA[y * W + x]
end

---------------------------------------------------------------------------
-- Capa: Suelo
---------------------------------------------------------------------------
local suelo = newImg()

-- Empedrado del pozo: hiladas concéntricas alrededor del pie del brocal.
-- Pegado al brocal, una línea de sombra de contacto y un cordón de piedra gris
-- (más oscura y cálida que el brocal); después, hiladas de adoquín de arenisca
-- de 5 px de ancho con junta de 1 px. Las tres primeras rodean el pozo; más
-- afuera, unas pocas piedras siguen el eje de los caminos (este, oeste y norte).
-- Una piedra se dibuja entera o no se dibuja: si el pasto la cortaría o el pozo
-- la tapa casi toda, se descarta.
local CURB_N, COB_LEN = 11, 9 * S   -- piedras del cordón; largo de un adoquín (px)
local function ringOf(d)
  d = d / S
  if d >= 1 and d < 5 then return 0, S, 4 * S end
  if d < 6 then return nil end
  local k = floor((d - 6) / 6)
  local d0 = 6 + 6 * k
  if d - d0 < 5 then return k + 1, d0 * S, 5 * S end
  return nil
end
-- Lo que el pozo y el barril de la plaza tapan del suelo
local function wellCovers(x, y)
  -- dentro del arriate (tierra y pasto alrededor del tronco)
  return footDist(x, y) < 0
end
-- Raíces del árbol viejo: 6 rayos desde el pie del tronco, que se afinan y se
-- tuercen un poco; arriba la luz, abajo el contorno
local ROOTS = { {-2.9, 13 * S}, {-2.3, 9 * S}, {-0.35, 12 * S}, {0.25, 9 * S}, {2.6, 8 * S}, {0.9, 7 * S} }
local function ROOTAT(x, y)
  local bx, by = 159.5 * S, 120 * S
  local dx, dy = (x + 0.5 - bx), (y + 0.5 - by) * 2
  local dist = sqrt(dx * dx + dy * dy)
  if dist < 2 * S then return nil end
  local a = math.atan(dy, dx)
  for i, r in ipairs(ROOTS) do
    if dist <= r[2] then
      local aa = r[1] + 0.12 * math.sin(dist / 2.5 + i)
      local da = (a - aa + math.pi) % (2 * math.pi) - math.pi
      local wpx = abs(da) * dist
      local wd = (1.6 * (1 - dist / r[2]) + 0.6) * S
      if wpx <= wd then return (da < 0) and {140,100,64} or ((wpx > wd - 0.7) and {80,56,38} or {110,78,50}) end
    end
  end
  return nil
end
local SID, SRING, STONES = {}, {}, {}
for y = 60 * S, 176 * S do for x = 96 * S, 222 * S do
  local d = footDist(x, y)
  if isPath(x, y) and d >= 1 then
    local ring, d0, rw = ringOf(d)
    if ring then
      local k = y * W + x
      local dm = d0 + rw / 2
      local Lk = ESAMP.len + math.pi * 2 * dm
      local n = (ring == 0) and CURB_N or floor(Lk / COB_LEN + 0.5)
      -- la punta de la lengua (hilada 6) va corrida media piedra respecto de la
      -- anterior: así no queda alineada con ella formando una franja recta
      local off = hash(ring, 0, 81) + ((ring == 6) and 0.4 or 0)
      local sa = (PA[k] + dm * PPHI[k]) / Lk * n + off
      local s = floor(sa) % n
      local fs = sa - floor(sa)
      local da = min(fs, 1 - fs) * Lk / n
      local dr = min(d - d0, d0 + rw - d)
      -- el cordón va a tope (lo separa el contorno de cada piedra); los adoquines
      -- llevan junta de 1 px y esquinas apenas redondeadas
      if ring == 0 or (da >= 0.5 and not (dr < 1 and da < 1.2)) then
        local id = ring * 100 + s + 1
        local st = STONES[id]
        if not st then st = { ring = ring, px = {} }; STONES[id] = st end
        table.insert(st.px, { x, y })
      end
    end
  end
end end
local function safeGround(x, y)
  -- el festón de pasto cuelga 2 px sobre la tierra: la piedra tiene que quedar debajo
  return isPath(x, y) and isPath(x, y - 1) and isPath(x, y - 2)
    and isPath(x - 1, y) and isPath(x + 1, y) and isPath(x, y + 1)
end
local TIP = {}
for id, st in pairs(STONES) do
  local keep, sx, sy = true, 0, 0
  local vx0, vy0, vx1, vy1, vis = 1e9, 1e9, -1e9, -1e9, 0
  for _, p in ipairs(st.px) do
    sx, sy = sx + p[1], sy + p[2]
    if st.ring <= 3 and not safeGround(p[1], p[2]) then keep = false end
    if st.ring >= 4 and (p[2] < 102 * S or p[2] > 126 * S) then keep = false end
    if not wellCovers(p[1], p[2]) then
      vis = vis + 1
      vx0, vy0, vx1, vy1 = min(vx0, p[1]), min(vy0, p[2]), max(vx1, p[1]), max(vy1, p[2])
    end
  end
  local cx, cy = sx / #st.px, sy / #st.px
  -- tamaño mínimo de lo que se ve: si queda menos de 3x3 px, no se dibuja
  if vis > 0 and (vx1 - vx0 < 2 or vy1 - vy0 < 2 or vis < 8) then keep = false end
  if st.ring >= 4 then
    -- lenguas por los caminos este y oeste: dos piedras de ancho al salir de la
    -- plaza, una sola más afuera y la última suelta y corrida del eje
    local lim = ({ 9, 7, 8 })[st.ring - 3]
    if not lim or abs(cy - 114 * S) > lim * S or not inRoadRaw(floor(cx), floor(cy)) then keep = false end
    if keep and st.ring == 6 then
      -- punta: de las candidatas queda una sola, la más cercana a una línea corrida
      -- del eje (abajo al este, arriba al oeste)
      local side = cx > well[1] and 1 or 2
      local score = abs(cy - (side == 1 and 118 or 110) * S)
      if not TIP[side] or score < TIP[side].score then TIP[side] = { id = id, st = st, score = score } end
      keep = false
    end
  end
  if keep then
    for _, p in ipairs(st.px) do SID[p[2] * W + p[1]] = id; SRING[p[2] * W + p[1]] = st.ring end
  end
end
for _, t in pairs(TIP) do
  for _, p in ipairs(t.st.px) do SID[p[2] * W + p[1]] = t.id; SRING[p[2] * W + p[1]] = 6 end
end
-- Recorte del ensanche: la tierra de la plaza llega 2 px más allá de la última
-- hilada en todo el contorno (los caminos siguen siendo tierra); donde una
-- lengua de empedrado entra en un camino, el camino se abre lo mismo.
do
  local near = {}
  for k in pairs(SRING) do
    do
      local x, y = k % W, floor(k / W)
      for dy = -3 * S, 3 * S do for dx = -3 * S, 3 * S do
        local dd = dx * dx + dy * dy
        local kk = (y + dy) * W + x + dx
        if not near[kk] or dd < near[kk] then near[kk] = dd end
      end end
    end
  end
  for y = 0, H - 1 do for x = 0, W - 1 do
    local k = y * W + x
    local dd = near[k]
    if not PATH[k] and SRING[k] == nil and footDist(x, y) >= 22 * S and abs(y - 114 * S) < 16 * S and dd and dd <= (5 + vnoise(x, y, 5 * S, 17) * 2) * S * S then
      -- la lengua ensancha el camino lo justo para que la piedra no toque el pasto
      PATH[k], PLAZA[k] = true, true
    elseif PLAZA[k] then
      local lim = (2.2 + vnoise(x, y, 5 * S, 16) * 0.9) * S
      local ok = footDist(x, y) < 6 * S or wellCovers(x, y) or (dd and dd <= lim * lim)
      if not ok then
        PLAZA[k] = false
        PATH[k] = inRoadRaw(x, y)
      end
    end
  end end
end
local function stoneAt(x, y)
  -- el cruce es de tierra pisada: sin empedrado (las piedras se calculan igual
  -- porque el recorte del ensanche las usa, pero no se dibujan)
  if true then return nil end
  if x < 0 or y < 0 or x >= W or y >= H then return nil end
  return SID[y * W + x]
end
local function footGrass(x, y) return footDist(x, y) < (1.5 + (vnoise(x, y, 5 * S, 31) - 0.5) * 7) * S end
local CURB = { base = { {178,156,116}, {170,148,110}, {184,162,122} }, hi = {214,194,150}, lo = {136,114,84} }
local COB = { base = { {206,184,142}, {198,176,134}, {212,192,150} }, hi = {234,216,176}, lo = {182,160,120} }
local JOINT = {138,114,80}           -- junta y contorno del empedrado: tierra en sombra
local FOOT_SHADOW = {66,66,82}       -- sombra de contacto: tono oscuro de la piedra del brocal

for y = 0, H - 1 do
  for x = 0, W - 1 do
    local c
    local id = stoneAt(x, y)
    if id then
      local P = (SRING[y * W + x] == 0) and CURB or COB
      c = P.base[floor(hash(id, 0, 62) * 3) + 1]
      if stoneAt(x + 1, y) ~= id or stoneAt(x, y + 1) ~= id then c = P.lo
      elseif stoneAt(x - 1, y) ~= id or stoneAt(x, y - 1) ~= id then c = P.hi end
    elseif ROOTAT(x, y) and footDist(x, y) < 3 * S then
      c = ROOTAT(x, y)
    elseif footGrass(x, y) then
      -- pasto al pie del árbol: nadie pisa entre las raíces; borde comido por el camino
      local n = vnoise(x, y, 4 * S, 33)
      c = (n < 0.4) and G.dark or G.base
      if not footGrass(x + 1, y) or not footGrass(x, y + 1) then c = G.rim end
    elseif isPath(x, y) then
      local n = vnoise(x, y, 22 * S, 5)
      c = (n > 0.64) and DIRT.light or ((n < 0.34) and DIRT.dark or DIRT.base)
      if not isPath(x, y - 1) or not isPath(x, y - 2) then c = DIRT.ao
      elseif not isPath(x, y - 3) or not isPath(x, y - 4) then c = DIRT.dark
      elseif stoneAt(x - 1, y) or stoneAt(x, y - 1) or stoneAt(x + 1, y) or stoneAt(x, y + 1) then c = JOINT end
    else
      local n = vnoise(x, y, 40 * S, 1) * 0.8 + vnoise(x, y, 18 * S, 2) * 0.2
      c = (n < 0.42) and G.dark or ((n < 0.66) and G.base or G.light)
      if isPath(x, y + 1) or isPath(x + 1, y) or isPath(x - 1, y) then c = G.rim
      elseif isPath(x, y - 1) then c = G.light end
    end
    setc(suelo, x, y, c)
  end
end

-- Matas que cuelgan sobre el borde del camino (festón): cada tramo de pasto
-- cuelga 1 a 3 px con la punta redondeada, separados por tramos rectos
for y = 0, H - 2 do
  for x = 0, W - 1 do
    if not isPath(x, y) and isPath(x, y + 1) then
      local seg = floor((x + floor(hash(0, y, 63) * 12)) / 12)
      local lx = (x + floor(hash(0, y, 63) * 12)) % 12
      local len = floor(hash(seg, y, 64) * 4)                 -- 0 a 3 px
      local w = 4 + floor(hash(seg, y, 65) * 4)
      if lx < w and len > 0 then
        local edge = (lx == 0 or lx == w - 1) and 1 or 0
        for k = 1, len - edge do setc(suelo, x, y + k, (k == len - edge) and G.tuft or G.rim) end
      end
    end
  end
end

-- Piedritas en la tierra (3x2 px, luz arriba)
for gy = 0, H / (10 * S) do for gx = 0, W / (16 * S) do
  if hash(gx, gy, 64) < 0.55 then
    local x, y = gx * 16 * S + floor(hash(gx, gy, 65) * 14 * S), gy * 10 * S + floor(hash(gx, gy, 66) * 8 * S)
    if isPath(x, y) and isPath(x + 3, y + 2) and not isPlaza(x, y) and footDist(x, y) > 60 * S and isPath(x, y - 4) then
      setc(suelo, x, y, {226,208,160}); setc(suelo, x + 1, y, {214,196,148}); setc(suelo, x + 2, y, {200,180,136})
      setc(suelo, x, y + 1, {186,166,124}); setc(suelo, x + 1, y + 1, {170,150,112}); setc(suelo, x + 2, y + 1, {150,128,92})
      setc(suelo, x + 1, y + 2, {160,136,96}); setc(suelo, x + 2, y + 2, {160,136,96})
    end
  end
end end

-- Matitas en el pasto (hojas en abanico, oscuras abajo y claras en la punta) y florcitas
for gy = 0, H / (12 * S) do for gx = 0, W / (14 * S) do
  if hash(gx, gy, 67) < 0.6 then
    local x, y = gx * 14 * S + floor(hash(gx, gy, 68) * 12 * S), gy * 12 * S + floor(hash(gx, gy, 69) * 10 * S)
    if not isPath(x, y) and not isPath(x, y + 3) and not isPath(x - 3, y) and not isPath(x + 3, y) and not inPond(x, y) then
      local big = hash(gx, gy, 71) < 0.4
      local rows = big and { "l..l..l", ".t.t.t.", "..ttt..", "...t..." } or { "l...l", ".t.t.", "..t.." }
      sprite(suelo, x - (big and 3 or 2), y - #rows + 1, rows, { t = G.tuft, l = G.light })
    end
  end
end end
local flowerCols = { {240,240,226}, {244,214,96}, {226,150,176} }
for i = 1, 22 * S * S - 30 do
  local x, y = floor(hash(i, 1, 70) * W), floor(hash(i, 2, 70) * H)
  if not isPath(x, y) and not isPath(x + 2, y + 3) and not isPath(x - 2, y) and not inPond(x, y) then
    local c = flowerCols[(i % 3) + 1]
    sprite(suelo, x - 1, y - 1, { ".p.", "pcp", ".pg", "..g" }, { p = c, c = {240,200,80}, g = G.tuft })
  end
end

---------------------------------------------------------------------------
-- Capa: Agua (estanque con orilla de rocas)
---------------------------------------------------------------------------
local agua = newImg()
local WATER = { deep = {34,100,116}, base = {44,124,134}, light = {62,146,150}, dash = {176,226,224} }
do
  local MUD, LIT, STONE_EDGE = {120,98,70}, {174,154,110}, {150,146,140}
  for y = 0, H - 1 do for x = 0, W - 1 do
    if inWater(x, y) then
      local c = WATER.base
      local riv = inRiver(x, y)
      if riv and abs(x + 0.5 - riverX(y)) < riverHW(y) * 0.4 then c = shade(WATER.base, 0.9) end
      -- la orilla oeste (y la de arriba) tapa la luz de arriba a la izquierda
      if not inWater(x - 1, y) or not inWater(x - 2, y) or not inWater(x, y - 1) or not inWater(x, y - 2) then c = WATER.deep
      elseif not inWater(x + 1, y) or not inWater(x + 2, y) then c = WATER.light end
      setc(agua, x, y, c)
    elseif inWater(x - 1, y) or inWater(x + 1, y) or inWater(x, y + 1) or inWater(x, y - 1) then
      -- orilla: barro; la que mira al oeste recibe la luz. El canal, junto
      -- al molino, va entre piedras.
      local c = inWater(x - 1, y) and LIT or MUD
      if inCanal(x + 1, y) or inCanal(x - 1, y) or inCanal(x, y + 1) or inCanal(x, y - 1) then
        if y < 100 * S then c = ((x + y) % 5 == 0) and shade(STONE_EDGE, 0.8) or STONE_EDGE end
      end
      setc(agua, x, y, c)
    end
  end end
  -- rayas de corriente (fijas; la capa animada las mueve)
  for i = 1, 26 * S do
    local y = floor(hash(i, 1, 45) * H)
    local x = floor(riverX(y) + (hash(i, 2, 45) - 0.5) * riverHW(y))
    if inRiver(x, y) and inRiver(x, y + 5) and not (y >= BRIDGE.y0 - 2 and y <= BRIDGE.y1 + 3) then
      for k = 0, 4 do setc(agua, x, y + k, WATER.light) end
    end
  end
end

---------------------------------------------------------------------------
-- Rocas (se usan en la orilla del estanque y sueltas)
---------------------------------------------------------------------------
local ROCK = { hi = {206,202,192}, base = {164,160,154}, dark = {128,124,122}, out = {88,86,90} }
local function drawRock(img, x0, y0, w, h)
  local cx, cy, rx, ry = x0 + w / 2, y0 + h / 2, w / 2, h / 2
  local function inR(x, y)
    local dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
    if dy > 0 then dy = dy * 0.8 end
    return dx * dx + dy * dy <= 1
  end
  for y = y0, y0 + h do for x = x0, x0 + w do
    if inR(x, y) then
      local s = (x + 0.5 - cx) / rx + (y + 0.5 - cy) / ry
      local c = (s < -0.7) and ROCK.hi or ((s < 0.4) and ROCK.base or ROCK.dark)
      if not inR(x + 1, y) or not inR(x, y + 1) then c = ROCK.out
      elseif not inR(x - 1, y) or not inR(x, y - 1) then c = (s < 0) and ROCK.hi or ROCK.base end
      setc(img, x, y, c)
    end
  end end
end
-- Piedras en el río, con espuma del lado de arriba (de donde viene el agua)
for _, r in ipairs({ { 96, 6, 4, -0.5 }, { 150, 5, 3, 0.45 }, { 30, 7, 5, 0.2 }, { 172, 4, 3, -0.3 } }) do
  r[2], r[3] = r[2] * S, r[3] * S
  local y = r[1] * S
  local x = floor(riverX(y) + r[4] * riverHW(y))
  drawRock(agua, x, y, r[2], r[3])
  for k = 2, r[2] - 2 do setc(agua, x + k, y - 1, WATER.dash); if k % 3 ~= 0 then setc(agua, x + k, y - 2, WATER.dash) end end
end

---------------------------------------------------------------------------
-- Capa: Edificios
---------------------------------------------------------------------------
local edif = newImg()

-- Tejas orgánicas: cada fila tiene tejas de ancho variable; cada teja puede
-- arrancar un píxel más abajo (deja ver más de la fila de arriba), tiene las
-- puntas de abajo redondeadas, luz arriba-izquierda, sombra de la fila superior
-- y, a veces, un desportillado en el borde inferior.
-- fillY1: hasta dónde llega el fondo oscuro (debajo solo quedan las puntas de
-- las tejas: el alero festoneado); startY: dónde arranca la primera fila (puede
-- ser antes de y0, para que la última fila caiga justo en el alero).
local function shingles(img, x0, y0, x1, y1, base, sh, sw, seed, dim, fillY1, startY, rowsOut)
  -- fondo: el hueco oscuro entre tejas
  for y = y0, fillY1 or y1 do for x = x0, x1 do setc(img, x, y, shade(base, 0.52 * dim)) end end
  local j = 0
  local rowTop = startY or y0
  while rowTop <= (fillY1 or y1) do
    local pos, id = x0 - floor(hash(j, 0, seed + 1) * sw), 0
    while pos <= x1 do
      local bw = sw - 2 + floor(hash(id, j, seed + 2) * 4)          -- ancho variable
      local top = rowTop + ((hash(id, j, seed + 3) < 0.3) and 1 or 0) -- borde superior desparejo
      local bot = min(rowTop + sh - 1 + ((hash(id, j, seed + 4) < 0.25) and 1 or 0), y1)
      local t = (0.84 + hash(id, j, seed) * 0.28) * dim
      local u = (hash(id, j, seed + 5) - 0.5) * 0.1                   -- leve variación de matiz
      local body = { base[1] * t * (1 + u), base[2] * t, base[3] * t * (1 - u) }
      local chip = (hash(id, j, seed + 6) < 0.14) and (1 + floor(hash(id, j, seed + 7) * (bw - 2))) or -1
      if rowsOut then
        rowsOut[j] = rowsOut[j] or {}
        table.insert(rowsOut[j], { pos = pos, bw = bw, top = top, body = body, id = id })
      end
      for y = top, bot do
        for x = pos, pos + bw - 1 do
          if x >= x0 and x <= x1 and y >= y0 then
            local lx, ly, last = x - pos, y - top, bot - top
            local c
            local round = (ly == last and (lx <= 2 or lx >= bw - 2)) or (ly == last - 1 and (lx == 1 or lx == bw - 1))
            if lx == 0 or round then c = nil                           -- junta y punta curva
            elseif ly == last and lx == chip then c = nil              -- desportillado
            elseif ly == last then c = shade(body, 0.58)               -- borde inferior curvo
            elseif ly == 0 and j > 0 then c = shade(body, 0.76)        -- sombra de la fila de arriba
            elseif ly == last - 1 then c = shade(body, 1.1)            -- labio que recibe luz
            elseif lx == 1 and ly <= 2 then c = shade(body, 1.12)      -- luz arriba-izquierda
            elseif lx == bw - 1 then c = shade(body, 0.88)
            else c = shade(body, 0.94 + 0.08 * ly / last) end
            if c then setc(img, x, y, c) end
          end
        end
      end
      pos, id = pos + bw, id + 1
    end
    rowTop, j = rowTop + sh, j + 1
  end
end

local function outlineRect(img, x0, y0, x1, y1, c)
  for x = x0, x1 do setc(img, x, y0, c); setc(img, x, y1, c) end
  for y = y0, y1 do setc(img, x0, y, c); setc(img, x1, y, c) end
end

-- Termina un bloque de tejas dibujado en tmp: muerde los bordes laterales fila
-- por fila (las tejas de la punta no quedan a escuadra), redondea las esquinas
-- de arriba, contornea la silueta real con el tono oscuro del material y la
-- copia a img. Devuelve el alero (último píxel de cada columna) y los píxeles.
local function finishTiles(tmp, img, x0, y0, x1, y1, base, seed, rowOf, topDip, noCut)
  local function A(x, y)
    if x < x0 or x > x1 or y < y0 or y > y1 then return false end
    return pc.rgbaA(tmp:getPixel(x, y)) > 0
  end
  -- bordes laterales y borde de arriba desparejos
  for y = y0, noCut and (y0 - 1) or y1 do
    local r = rowOf(y)
    local dl = (hash(r, 1, seed + 30) < 0.45) and 1 or 0
    local dr = (hash(r, 2, seed + 30) < 0.45) and 1 or 0
    for x = x0, x1 do
      local cut = x < x0 + dl or x > x1 - dr
      if topDip and y == y0 and hash(floor((x - x0 + 3) / 7), 0, seed + 31) < 0.35 then cut = true end
      if cut then tmp:drawPixel(x, y, pc.rgba(0, 0, 0, 0)) end
    end
  end
  -- esquinas de arriba redondeadas
  for _, sx in ipairs(noCut and {} or { 1, -1 }) do
    local xs = (sx == 1) and x0 or x1
    for k = 0, 3 do
      local x = xs + sx * k
      local y = y0; while y <= y1 and not A(x, y) do y = y + 1 end
      if A(x, y) and not A(x - sx, y) then tmp:drawPixel(x, y, pc.rgba(0, 0, 0, 0)); break end
    end
  end
  local OUT = C(shade(base, 0.4))
  local eave, pix = {}, {}
  for y = y0, y1 do for x = x0, x1 do
    if A(x, y) then
      local c = tmp:getPixel(x, y)
      if not A(x - 1, y) or not A(x + 1, y) or not A(x, y - 1) or not A(x, y + 1) then c = OUT end
      set(img, x, y, c)
      pix[y * W + x] = true
      eave[x] = max(eave[x] or y, y)
    end
  end end
  return eave, pix
end

-- Techo: vertiente trasera, cumbrera de tejas curvas (bultos) y vertiente
-- delantera cuyas tejas sobresalen 2 px del alero, con las puntas redondeadas.
-- La silueta no es un rectángulo: en los costados cada fila termina en una
-- punta redondeada que sobresale 1 o 2 px (alternando entre filas), el borde de
-- arriba sigue las puntas de las tejas de la primera fila (unas más altas que
-- otras, con un valle en cada junta) y la cumbrera son tejas curvas que montan
-- sobre la vertiente trasera, con un remate más grande en cada punta.
local function drawRoof(img, h)
  local x0, x1, y0, yb = h.x - 3 * S, h.x + h.w + 2 * S, h.y, h.wallTop - 1
  local X0, X1 = x0 - 2, x1 + 2
  local base = h.roofC
  local OUTC = shade(base, 0.4)
  local ridge = y0 + floor(h.roofH * 0.26)
  local tmp = newImg()
  local CLR = pc.rgba(0, 0, 0, 0)
  local backRows = {}
  shingles(tmp, X0, y0, X1, ridge - 1, base, 4, 7, h.seed, 0.8, nil, nil, backRows)
  -- vertiente delantera: las filas se cuentan desde el alero para que la
  -- última sea entera y cuelgue sobre la pared
  local eb = yb + 2
  local fy0 = ridge + 3
  local n = math.ceil((eb - fy0 + 1) / 6)
  local start = eb - n * 6 + 1
  shingles(tmp, X0, fy0, X1, eb + 1, base, 6, 8, h.seed + 7, 1.0, yb, start)
  local function cut(x, y) if x >= X0 and x <= X1 then tmp:drawPixel(x, y, CLR) end end
  local function put(x, y, c) tmp:drawPixel(x, y, C(c)) end
  local function A(x, y)
    if x < X0 or x > X1 or y < y0 - 1 or y > eb + 1 then return false end
    return pc.rgbaA(tmp:getPixel(x, y)) > 0
  end

  -- 1) costados: cada fila termina en una punta redondeada; una fila sobresale
  -- 1 o 2 px y la siguiente queda al ras (izquierda y derecha desfasadas)
  local function band(y)
    if y < ridge then
      local j = floor((y - y0) / 4)
      return j, y0 + 4 * j, y0 + 4 * j + 3
    end
    local j = min(floor((y - start) / 6), n - 1)
    return 100 + j, start + 6 * j, start + 6 * j + 5
  end
  for y = y0, eb + 1 do
    if y >= ridge - 3 and y <= ridge + 2 then
      -- tramo de la cumbrera: lo cierran los remates
      for x = X0, x0 - 2 do cut(x, y) end
      for x = x1 + 2, X1 do cut(x, y) end
    else
      local r, bt, bb = band(y)
      for side = 1, 2 do
        local par = (side == 1) and (r % 2 == 0) or (r % 2 == 1)
        local e = par and (1 + ((hash(r, side, h.seed + 33) < 0.5) and 1 or 0)) or 0
        local edge = (y == bt or y == min(bb, eb)) and e > 0
        if side == 1 then
          for x = X0, x0 - e - 1 do cut(x, y) end
          if edge then cut(x0 - e, y) end
        else
          for x = x1 + e + 1, X1 do cut(x, y) end
          if edge then cut(x1 + e, y) end
        end
      end
    end
  end

  -- 2) borde de arriba: las puntas de las tejas de la primera fila. Unas
  -- montan 1 px más arriba, otras quedan 1 px abajo, y en cada junta hay un valle.
  for _, t in ipairs(backRows[0] or {}) do
    local lv = hash(t.id, 9, h.seed + 34)
    local T = (lv < 0.42) and (y0 - 1) or ((t.top > y0 or lv > 0.85) and (y0 + 1) or y0)
    if t.bw <= 6 and T < y0 then T = y0 end
    for x = t.pos, t.pos + t.bw - 1 do
      local lx = x - t.pos
      local lim = T
      if lx == 0 then lim = T + 2 elseif lx == 1 or lx == t.bw - 1 then lim = T + 1 end
      if T < y0 and lx >= 2 and lx <= t.bw - 2 and A(x, y0) then put(x, y0 - 1, shade(t.body, 1.1)) end
      for y = y0 - 1, lim - 1 do cut(x, y) end
    end
  end

  -- 3) cumbrera: tejas curvas de 3 a 4 px de alto que montan sobre la vertiente
  -- trasera; una de cada cuatro, más o menos, queda 1 px más baja
  -- (corren de remate a remate: los remates se dibujan encima)
  local pos, id = x0 - 1, 0
  while pos <= x1 + 1 do
    local len = 5 + floor(hash(id, 0, h.seed + 40) * 3)
    if pos + len - 1 > x1 + 1 then len = x1 + 1 - pos + 1 end
    if len < 3 then break end
    local tall = hash(id, 1, h.seed + 40) >= 0.25 and len >= 4
    local T = tall and (ridge - 3) or (ridge - 2)
    for x = pos, pos + len - 1 do
      local lx, last = x - pos, len - 1
      if lx > 0 and lx < last then put(x, T, OUTC) end
      put(x, T + 1, (lx == 0 or lx == last) and OUTC or shade(base, lx <= 2 and 1.45 or 1.3))
      for y = T + 2, ridge do
        local c
        if lx == 0 then c = OUTC
        elseif lx == last then c = shade(base, 0.82)
        elseif y == T + 2 then c = shade(base, lx <= 2 and 1.3 or 1.18)
        else c = shade(base, lx <= 2 and 1.12 or 1.0) end
        put(x, y, c)
      end
      put(x, ridge + 1, (lx == 0) and shade(base, 0.45) or shade(base, lx == last and 0.62 or 0.74))
      put(x, ridge + 2, OUTC)
    end
    pos, id = pos + len, id + 1
  end
  -- remates de las puntas: una teja redonda más grande que sobresale
  for _, cx in ipairs({ x0 + 1.5, x1 - 0.5 }) do
    local cy, rx, ry = ridge - 0.5, 3.6, 3.4
    local function inF(x, y)
      local dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
      return dx * dx + dy * dy <= 1
    end
    for y = floor(cy - ry) - 1, floor(cy + ry) + 1 do
      for x = floor(cx - rx) - 1, floor(cx + rx) + 1 do
        if inF(x, y) then
          local s = (x + 0.5 - cx) / rx + (y + 0.5 - cy) / ry
          local c = (s < -0.6) and shade(base, 1.48) or ((s < 0.35) and shade(base, 1.15) or shade(base, 0.8))
          if not inF(x - 1, y) or not inF(x + 1, y) or not inF(x, y - 1) or not inF(x, y + 1) then c = OUTC end
          put(x, y, c)
        end
      end
    end
  end

  -- 4) esquinas de arriba redondeadas 2 px
  for _, sx in ipairs({ 1, -1 }) do
    local xs = (sx == 1) and X0 or X1
    local done = false
    for y = y0 - 1, ridge - 4 do
      if done then break end
      for k = 0, 7 do
        local x = xs + sx * k
        if A(x, y) then
          cut(x, y); cut(x + sx, y)
          for k2 = 0, 7 do
            local x2 = xs + sx * k2
            if A(x2, y + 1) then cut(x2, y + 1); break end
          end
          done = true
          break
        end
      end
    end
  end

  -- sin picos: en las dos filas de arriba, un tramo de menos de 3 px que
  -- asoma sobre lo que tiene debajo se quita (las puntas quedan romas)
  for y = y0 - 1, y0 + 1 do
    local x = X0
    while x <= X1 do
      if A(x, y) and not A(x, y - 1) then
        local xe = x
        while xe + 1 <= X1 and A(xe + 1, y) and not A(xe + 1, y - 1) do xe = xe + 1 end
        if xe - x < 2 and not A(x - 1, y) and not A(xe + 1, y) and y < y0 + 1 then
          for xx = x, xe do cut(xx, y) end
        end
        x = xe + 1
      else
        x = x + 1
      end
    end
  end

  local eave, pix = finishTiles(tmp, img, X0, y0 - 1, X1, eb + 1, base, h.seed,
    function() return 0 end, false, true)
  h.eave, h.roofPix = eave, pix
end

-- Chimenea: un cuerpo con volumen que atraviesa la vertiente trasera y queda
-- detrás de la cumbrera. Cara frontal de ladrillo a la escala de las tejas
-- (luz arriba a la izquierda, lado derecho en sombra), remate que sobresale
-- 1 px con la tapa visible en 3/4 y el hueco oscuro, tejas que se acomodan
-- alrededor del pie y sombra sobre el techo hacia abajo a la derecha.
-- Registra sus píxeles en h.chimPix (1 = cuerpo, que mira al sur; 2 = tapa,
-- que mira al cielo) para la luz y la sombra proyectada.
local function drawChimney(img, h)
  local reddish = h.roofC[1] > h.roofC[2] + 40
  -- ladrillo cálido sobre techos fríos; piedra clara sobre el techo rojo
  local MAT = reddish and {184,172,152} or {164,98,72}
  local OUT = shade(MAT, 0.42)
  local JOINT = shade(MAT, 0.62)
  local ridge = h.y + floor(h.roofH * 0.26)
  local bx0 = h.x + h.chimney - 1          -- cuerpo: 9 px de ancho a escala 1
  local bx1 = bx0 + 9 * S - 1
  local top = max(h.y - 8 * S, 1)               -- remate: 4 px (contorno, tapa, hueco, frente); dentro del lienzo
  local bodyTop = top + 4
  local foot = ridge - 4                    -- el pie queda detrás de la cumbrera
  local pix = {}
  local function put(x, y, c, kind)
    if x < 0 or y < 0 or x >= W or y >= H then return end
    setc(img, x, y, c)
    pix[y * W + x] = kind
  end
  -- 1) sombra sobre el techo, abajo a la derecha: 2 px, un solo tono suave
  for y = bodyTop + 2, foot + 2 * S do
    for x = bx1 + 1, bx1 + 2 * S do
      local idx = y * W + x
      if h.roofPix[idx] and not (x == bx1 + 2 * S and y == foot + 2 * S) then
        local px = img:getPixel(x, y)
        setc(img, x, y, { pc.rgbaR(px) * 0.78, pc.rgbaG(px) * 0.78, pc.rgbaB(px) * 0.8 })
      end
    end
  end
  -- 2) cuerpo: hiladas de 4 px, ladrillos de 5 px desfasados, tono por ladrillo
  for y = bodyTop, foot do
    local r = floor((y - bodyTop) / 4)
    local ly = (y - bodyTop) % 4
    for x = bx0, bx1 do
      local c
      if x == bx0 or x == bx1 then
        c = OUT
      else
        local off = (r % 2) * 3
        local bxi = floor((x - bx0 - 1 + off) / 6)
        local lx = (x - bx0 - 1 + off) % 6
        local tone = 0.92 + 0.16 * hash(bxi, r, h.seed + 90)
        if ly == 3 or lx == 5 then
          c = JOINT
        else
          c = shade(MAT, tone)
          if ly == 0 then c = shade(c, 1.1) end
        end
        if x == bx0 + 1 then c = shade(c, 1.14)            -- canto iluminado
        elseif x >= bx1 - 2 then c = shade(c, x == bx1 - 1 and 0.72 or 0.84) end  -- lado en sombra
      end
      put(x, y, c, 1)
    end
  end
  -- 3) remate: sobresale 1 px a cada lado. Fila 0: contorno; fila 1: borde
  -- de la tapa (claro a la izquierda); fila 2: hueco oscuro con borde a los
  -- lados; fila 3: frente del remate. Esquinas romas.
  local cx0, cx1 = bx0 - 1, bx1 + 1
  for y = top, bodyTop - 1 do
    local ly = y - top
    for x = cx0, cx1 do
      local c
      local corner = (x == cx0 or x == cx1) and (ly == 0 or ly == 3)
      if corner then
        c = nil
      elseif ly == 0 or x == cx0 or x == cx1 then
        c = OUT
      elseif ly == 1 then
        c = shade(MAT, (x <= cx0 + 3) and 1.3 or 1.14)
      elseif ly == 2 then
        if x >= cx0 + 2 and x <= cx1 - 2 then c = {32, 24, 26}
        else c = shade(MAT, (x <= cx0 + 1) and 1.22 or 1.0) end
      else
        c = shade(MAT, (x <= cx0 + 3) and 0.88 or 0.7)
      end
      if c then put(x, y, c, (ly == 3) and 1 or 2) end
    end
  end
  -- línea de contacto bajo el remate
  for x = bx0 + 1, bx1 - 1 do put(x, bodyTop, shade(MAT, 0.66), 1) end
  -- 4) pie: tejas de la vertiente trasera que se montan sobre el ladrillo
  local base = h.roofC
  local x = bx0 - 1
  local i = 0
  while x <= bx1 + 1 do
    local len = (i % 2 == 0) and 4 or 3
    local up = (i % 2 == 0) and 1 or 0
    for k = 0, len - 1 do
      local xx = x + k
      if xx <= bx1 + 1 then
        local yTop = foot - up
        if k > 0 and k < len - 1 then put(xx, yTop - 1, shade(base, 0.42), 1) end
        for y = yTop, foot do
          local c = shade(base, (k <= 1) and 1.12 or 0.96)
          if k == len - 1 then c = shade(base, 0.7) end
          if y == foot then c = shade(base, 0.6) end
          put(xx, y, c, 1)
        end
      end
    end
    x = x + len
    i = i + 1
  end
  h.chimPix = pix
end

local function drawWall(img, h)
  local x0, x1, y0, y1 = h.x, h.x + h.w - 1, h.wallTop, h.wallBot
  h.extraWall = {}
  local function wallPx(x, y, c)
    setc(img, x, y, c)
    if x < x0 or x > x1 or y > y1 then h.extraWall[y * W + x] = true end
  end
  -- ladrillos irregulares por fila
  local rows = {}
  if h.wallType == "stone" then
    for r = 0, floor(h.wallH / 4) + 1 do
      local map, pos, id = {}, x0 - floor(hash(r, 0, 72) * 6), 0
      while pos <= x1 do
        local bw = 5 + floor(hash(id, r, 73) * 5)
        for xx = pos, pos + bw - 1 do map[xx] = { id, xx - pos, bw } end
        pos, id = pos + bw, id + 1
      end
      rows[r] = map
    end
  end
  -- tablas de ancho desparejo (4 a 6 px)
  local planks = {}
  do
    local pos, id = x0, 0
    while pos <= x1 do
      local bw = 4 + floor(hash(id, 3, 83 + h.seed) * 3)
      for xx = pos, pos + bw - 1 do planks[xx] = { id, xx - pos, bw } end
      pos, id = pos + bw, id + 1
    end
  end
  local beam = y0 + floor(h.wallH / 2)
  for y = y0, y1 do
    for x = x0, x1 do
      local c
      if h.wallType == "stone" then
        local r, ly = floor((y - y0) / 4), (y - y0) % 4
        local b = rows[r][x]
        local lx, bw = b[2], b[3]
        c = STONE[floor(hash(b[1], r, 74 + h.seed) * 3) + 1]
        if ly == 3 or lx == 0 then c = MORTAR
        elseif ly == 0 or lx == 1 then c = shade(c, 1.1)
        elseif lx == bw - 1 or ly == 2 then c = shade(c, 0.9) end
      else
        local pl = planks[x]
        local p, lx, bw = pl[1], pl[2], pl[3]
        c = shade(WOOD.base, 0.93 + hash(p, 0, 80 + h.seed) * 0.14)
        if lx == 0 then c = WOOD.line elseif lx == 1 then c = WOOD.hi elseif lx == bw - 1 then c = WOOD.lo end
        local ky = y0 + 4 + floor(hash(p, 1, 81) * (h.wallH - 10))
        if hash(p, 2, 82) < 0.35 and y == ky and lx == 2 then c = WOOD.line end
        if y == beam then c = WOOD.hi elseif y == beam + 1 then c = WOOD.base elseif y == beam + 2 then c = WOOD.out end
      end
      -- postes de esquina
      local px = (x <= x0 + 4) and (x - x0) or ((x >= x1 - 4) and (x - (x1 - 4)) or nil)
      if px then c = ({ WOOD.out, WOOD.hi, WOOD.base, WOOD.lo, WOOD.out })[px + 1] end
      -- sombra del alero: sigue el festón de las tejas
      local ey = h.eave and h.eave[x] or (y0 - 1)
      if y == ey + 1 then c = shade(c, 0.45) elseif y == ey + 2 then c = shade(c, 0.62) elseif y == ey + 3 then c = shade(c, 0.8) end
      if y > ey then setc(img, x, y, c) end
    end
  end
  -- la viga de las casas de madera asoma por los costados
  if h.wallType ~= "stone" then
    for _, sx in ipairs({ -1, 1 }) do
      local xe = (sx == -1) and (x0 - 1) or (x1 + 1)
      wallPx(xe, beam, WOOD.hi); wallPx(xe, beam + 1, WOOD.lo); wallPx(xe, beam + 2, WOOD.out)
      wallPx(xe + sx, beam, WOOD.out); wallPx(xe + sx, beam + 1, WOOD.out)
    end
  end
  -- cimiento: piedras de largo y alto desparejos; algunas asoman 1 px hacia
  -- arriba o hacia el suelo, y las de las puntas pueden salirse del costado
  local pos, id = x0 - ((hash(0, 5, h.seed + 90) < 0.5) and 1 or 0), 0
  while pos <= x1 do
    local bw = 6 + floor(hash(id, 0, h.seed + 90) * 8)
    local xe = pos + bw - 1
    if xe > x1 - 3 and xe < x1 + 1 then xe = x1 + ((hash(id, 4, h.seed + 90) < 0.5) and 1 or 0) end
    local top = y1 - 4 - ((hash(id, 1, h.seed + 90) < 0.3) and 1 or 0)
    local bot = y1 + ((hash(id, 2, h.seed + 90) < 0.3) and 1 or 0)
    local tone = 0.9 + hash(id, 3, h.seed + 90) * 0.18
    for y = top, bot do
      for x = pos, xe do
        local lx, ly = x - pos, y - top
        local corner = (ly == 0 and (x == pos or x == xe)) or (y == bot and bot > y1 and (x == pos or x == xe))
        if not corner then
          local c
          if x == xe or y == bot then c = {80,78,80}
          elseif ly == 0 then c = shade({150,146,140}, tone)
          elseif lx == 0 then c = shade({140,136,132}, tone)
          elseif ly == 1 and lx == 1 then c = shade({160,156,150}, tone)
          else c = shade({124,120,118}, tone) end
          wallPx(x, y, c)
        end
      end
    end
    pos, id = xe + 1, id + 1
  end
end

local function drawWindow(img, h, wx, wy, flowers)
  local N = 9 * S - 1                      -- 17 px
  local mid = floor(N / 2)
  for y = wy, wy + N - 1 do for x = wx, wx + N - 1 do
    local lx, ly = x - wx, y - wy
    local c
    if lx == 0 or lx == N - 1 or ly == 0 or ly == N - 1 then c = WOOD.out
    elseif lx == 1 or ly == 1 then c = WOOD.hi
    elseif lx == N - 2 or ly == N - 2 then c = WOOD.lo
    elseif lx == mid or ly == mid then c = WOOD.base
    elseif lx == mid + 1 or ly == mid + 1 then c = WOOD.lo
    else
      -- vidrio: más claro arriba a la izquierda de cada hoja, una línea de reflejo
      local qx, qy = (lx < mid) and (lx - 2) or (lx - mid - 2), (ly < mid) and (ly - 2) or (ly - mid - 2)
      local top = ly < mid
      c = top and ((qx + qy < 4) and {255,244,196} or {255,230,156}) or ((qx + qy < 4) and {252,212,120} or {240,184,92})
      if qx == qy + 3 then c = shade(c, 1.06) end
    end
    setc(img, x, y, c)
  end end
  if flowers then
    rect(img, wx - 2, wy + N, wx + N + 1, wy + N + 2, C(WOOD.base))
    rect(img, wx - 2, wy + N, wx + N + 1, wy + N, C(WOOD.hi))
    rect(img, wx - 2, wy + N + 3, wx + N + 1, wy + N + 3, C(WOOD.out))
    for i = 0, N + 3 do
      local fx = wx - 2 + i
      local hgt = 1 + floor(hash(i, 0, h.seed + 55) * 3)
      for k = 1, hgt do setc(img, fx, wy + N - k, (k == hgt) and {128,170,70} or {94,140,60}) end
      if i % 4 == 1 then
        local fc = ({ {240,240,226}, {244,200,90}, {230,140,170} })[(i // 4) % 3 + 1]
        setc(img, fx, wy + N - hgt - 1, fc); setc(img, fx + 1, wy + N - hgt - 1, shade(fc, 0.8))
      end
    end
  else
    rect(img, wx - 2, wy + N, wx + N + 1, wy + N, C({206,198,184}))
    rect(img, wx - 2, wy + N + 1, wx + N + 1, wy + N + 1, C({168,160,148}))
    rect(img, wx - 2, wy + N + 2, wx + N + 1, wy + N + 2, C({120,112,104}))
  end
  emit(wx + 2, wy + 2, wx + N - 3, wy + N - 3)
  h.lights = h.lights or {}
  table.insert(h.lights, { wx + mid, wy + mid })
end

local function drawDoor(img, h)
  local DW, DH = 11 * S - 1, 14 * S       -- 21x28
  local dx, dy = h.doorX, h.wallBot - DH + 1
  local function inDoor(lx, ly)
    -- arco rebajado arriba
    local r = DW / 2
    local cx = (DW - 1) / 2
    if ly < 4 then
      local ex = abs(lx - cx) / r
      return ly >= floor(4 * ex * ex)
    end
    return true
  end
  -- marco de piedra: dovelas en el arco, jambas de bloques
  for y = dy - 2, h.wallBot do for x = dx - 2, dx + DW + 1 do
    local lx, ly = x - dx, y - dy
    if not (lx >= 0 and lx < DW and inDoor(lx, ly)) then
      local near = (lx >= -2 and lx <= DW + 1) and (inDoor(clamp(lx, 0, DW - 1), ly + 2) or lx < 0 or lx >= DW)
      if near and (lx < 0 or lx >= DW or ly < 6) then
        local light = lx < 0 or (ly < 6 and lx < DW / 2)
        local c = light and {196,190,178} or {136,132,126}
        if (ly + 40) % 6 == 0 and (lx < 0 or lx >= DW) then c = {110,106,102} end
        if lx == -2 or lx == DW + 1 then c = shade(c, 0.85) end
        setc(img, x, y, c)
      end
    end
  end end
  for y = dy, h.wallBot do for x = dx, dx + DW - 1 do
    local lx, ly = x - dx, y - dy
    if inDoor(lx, ly) then
      local c = {122,84,54}
      if lx % 3 == 0 then c = {88,58,38} elseif lx % 3 == 1 then c = {148,106,68} end
      if not inDoor(lx, ly - 1) then c = {70,46,32} end
      -- herrajes: dos bisagras largas
      if (ly == 6 or ly == 7 or ly == DH - 8 or ly == DH - 7) and lx >= 1 and lx <= 11 then
        c = (ly % 2 == 0) and {84,80,88} or {52,48,56}
        if lx == 11 then c = {40,36,44} end
      end
      if lx == DW - 1 then c = shade(c, 0.78) end
      setc(img, x, y, c)
    end
  end end
  -- tirador
  setc(img, dx + DW - 5, dy + 15, {250,224,124}); setc(img, dx + DW - 5, dy + 16, {196,160,72})
  setc(img, dx + DW - 4, dy + 16, {120,92,44})
  -- umbral oscuro y escalón de piedra de 3 px
  rect(img, dx, h.wallBot, dx + DW - 1, h.wallBot, C({56,40,30}))
  rect(img, dx - 3, h.wallBot + 1, dx + DW + 2, h.wallBot + 1, C({206,200,190}))
  rect(img, dx - 3, h.wallBot + 2, dx + DW + 2, h.wallBot + 2, C({176,170,160}))
  rect(img, dx - 3, h.wallBot + 3, dx + DW + 2, h.wallBot + 3, C({120,116,112}))
  setc(img, dx - 3, h.wallBot + 1, {176,170,160}); setc(img, dx + DW + 2, h.wallBot + 3, {96,92,90})
  -- alero con postes
  if h.awning then
    local ax0, ax1, ay0, ay1 = dx - 7, dx + DW + 6, dy - 15, dy - 5
    rect(img, ax0 + 1, ay1 + 1, ax1 - 1, ay1 + 1, C(WOOD.out))
    local tmp = newImg()
    shingles(tmp, ax0, ay0, ax1, ay1 + 1, h.roofC, 4, 6, h.seed + 20, 1.0, ay1 - 1, ay1 - 9)
    finishTiles(tmp, img, ax0, ay0, ax1, ay1 + 1, h.roofC, h.seed + 20,
      function(y) return floor((y - ay0) / 4) end, false)
    -- viga bajo el alero y postes de 3 px con zapata
    rect(img, ax0 + 2, ay1 + 2, ax1 - 2, ay1 + 2, C(WOOD.hi))
    rect(img, ax0 + 2, ay1 + 3, ax1 - 2, ay1 + 3, C(WOOD.lo))
    for _, px in ipairs({ dx - 6, dx + DW + 3 }) do
      for y = ay1 + 4, h.wallBot + 1 do
        setc(img, px, y, WOOD.hi); setc(img, px + 1, y, WOOD.base); setc(img, px + 2, y, WOOD.out)
      end
      rect(img, px - 1, h.wallBot + 2, px + 3, h.wallBot + 3, C({150,146,140}))
      rect(img, px - 1, h.wallBot + 3, px + 3, h.wallBot + 3, C({96,92,90}))
    end
  end
  -- farolito colgado de un brazo de hierro
  if h.lantern then
    local lx, ly = dx + DW + (h.awning and 8 or 4), dy + 3
    rect(img, lx - 2, ly - 2, lx + 3, ly - 2, C({40,32,30}))
    setc(img, lx + 1, ly - 1, {40,32,30})
    sprite(img, lx - 1, ly, { ".ooo.", "ooooo", "oLWLo", "oWWWo", "oLWLo", "ooooo", "..o.." },
      { o = {44,34,32}, L = {255,206,110}, W = {255,248,214} })
    emit(lx, ly + 2, lx + 2, ly + 4)
    h.lanternPos = { lx + 1, ly + 3 }
  end
end

for _, h in ipairs(houses) do
  drawRoof(edif, h)      -- primero el techo: la pared sabe dónde termina el alero
  drawWall(edif, h)
  if h.chimney then drawChimney(edif, h) end
  local wy = h.wallTop + ((h.wallH >= 24 * S) and 6 * S or 3 * S)
  for i, rx in ipairs(h.windows) do drawWindow(edif, h, h.x + rx, wy, h.wallH >= 24 * S and i % 2 == 0) end
  drawDoor(edif, h)
end

---------------------------------------------------------------------------
-- Capa: Props
---------------------------------------------------------------------------
local props = newImg()
OWNIMG[props] = true

-- Cerca de troncos: postes a distancias desparejas, de alto distinto, alguno
-- vencido hacia un lado; travesaños de 4 px de poste a poste y, en un tramo,
-- el de arriba se soltó de un extremo y cuelga. Medidas a escala 2.
local function fence(xa, xb, y, gapA, gapB, seed)
  local posts = {}
  local function section(a, b)
    local first = #posts + 1
    local x = a
    while x <= b - 12 do
      table.insert(posts, x)
      x = x + 15 + floor(hash(#posts, 0, seed) * 9)        -- 15 a 23 px
    end
    table.insert(posts, b)
    if #posts - first >= 2 and posts[#posts] - posts[#posts - 1] < 12 then table.remove(posts, #posts - 1) end
  end
  section(xa, gapA - 7)
  local gapPost = #posts
  section(gapB + 1, xb)
  local off = {}
  for k = 1, #posts do
    local o = ({ -1, 0, 0, 1 })[floor(hash(k, 7, seed) * 4) + 1]
    if k > 1 then o = clamp(o, off[k - 1] - 1, off[k - 1] + 1) end
    off[k] = o
  end
  local function railOff(k, xx)
    local pa, pb = posts[k], posts[k + 1]
    local mid = pa + 3 + floor((pb - pa - 3) * (0.35 + 0.3 * hash(k, 8, seed)))
    return (xx < mid) and off[k] or off[k + 1]
  end
  local hang = nil
  for k = 2, #posts - 1 do
    local pa, pb = posts[k], posts[k + 1]
    local nearLamp = false
    for _, l in ipairs(lamps) do
      if abs(l[2] - y) < 24 and l[1] >= pa - 12 and l[1] <= pb + 12 then nearLamp = true end
    end
    if not hang and k ~= gapPost and not nearLamp and hash(k, 3, seed) < 0.35 then hang = k end
  end
  -- tabla: luz arriba, veta en el medio, sombra y contorno abajo
  local function plank(xx, yy, k)
    setc(props, xx, yy, WOOD.hi); setc(props, xx, yy + 1, WOOD.base)
    setc(props, xx, yy + 2, (hash(xx // 5, k, seed + 9) < 0.25) and WOOD.line or WOOD.lo); setc(props, xx, yy + 3, WOOD.out)
  end
  for k = 1, #posts - 1 do
    local pa, pb = posts[k], posts[k + 1]
    if k ~= gapPost then
      local dyTop = (hash(k, 4, seed) < 0.3) and 1 or 0
      for xx = pa + 3, pb + 2 do
        local ro = railOff(k, xx)
        plank(xx, y + 2 + ro, k)
        if hang ~= k then plank(xx, y - 7 + dyTop + ro, k + 50) end
      end
      if hang == k then
        local x0, x1 = pa + 5, pb - 1
        local drop = (pb - pa >= 18) and 6 or 4
        local y0 = y - 7 + dyTop + off[k]
        for xx = x0, x1 do
          local yy = y0 + floor((xx - x0 + 0.5) / (x1 - x0 + 1) * (drop + 1))
          setc(props, xx, yy - 1, WOOD.out)
          plank(xx, yy, k + 50)
          if xx == x1 then for q = 0, 3 do setc(props, xx, yy + q, WOOD.out) end end
        end
      end
    end
  end
  -- postes de 6 px: contorno, luz, cuerpo, veta, sombra, contorno
  for k, px in ipairs(posts) do
    local lean = 0
    if hash(k, 2, seed) < 0.18 then lean = (hash(k, 5, seed) < 0.5) and -1 or 1 end
    local yo = off[k]
    local top = y - 14 + floor(hash(k, 1, seed) * 6) + yo
    if lean ~= 0 then top = y - 17 + floor(hash(k, 1, seed) * 3) + yo end
    for yy = top, y + 8 + yo do
      local ox = (lean ~= 0 and yy <= y - 9 + yo) and lean or 0
      local vein = (hash(yy // 4, k, seed + 3) < 0.3) and WOOD.line or WOOD.base
      setc(props, px + ox, yy, WOOD.out); setc(props, px + 1 + ox, yy, WOOD.hi)
      setc(props, px + 2 + ox, yy, WOOD.base); setc(props, px + 3 + ox, yy, vein)
      setc(props, px + 4 + ox, yy, WOOD.lo); setc(props, px + 5 + ox, yy, WOOD.out)
    end
    local ox = lean
    -- punta: corte plano con la madera clara del corte, redondeada, o en bisel
    local tip = floor(hash(k, 9, seed) * 3)
    local CUT = {226,184,120}
    if tip == 0 then
      for q = 1, 4 do setc(props, px + q + ox, top, (q <= 2) and CUT or WOOD.hi) end
      for q = 1, 4 do setc(props, px + q + ox, top - 1, WOOD.out) end
    elseif tip == 1 then
      for q = 2, 3 do setc(props, px + q + ox, top - 2, WOOD.out) end
      setc(props, px + 1 + ox, top - 1, WOOD.out); setc(props, px + 4 + ox, top - 1, WOOD.out)
      setc(props, px + 2 + ox, top - 1, CUT); setc(props, px + 3 + ox, top - 1, WOOD.hi)
      for q = 1, 4 do setc(props, px + q + ox, top, (q <= 2) and CUT or WOOD.hi) end
    else
      for q = 0, 5 do
        local yy = top - 3 + floor(q * 0.7)
        setc(props, px + q + ox, yy, WOOD.out)
        for r = yy + 1, top do if q >= 1 and q <= 4 then setc(props, px + q + ox, r, (q <= 2) and CUT or WOOD.hi) end end
      end
    end
    rect(props, px - 1, y + 9 + yo, px + 6, y + 9 + yo, C({60,44,32}))
    rect(props, px, y + 10 + yo, px + 5, y + 10 + yo, C({60,44,32}, 140))
  end
end
local h1, h2 = houses[1], houses[2]
local function placeFence(xa, xb, y, gapA, gapB)
  curOwner = { shape = "flat", base = y + 9 }
  fence(xa, xb, y, gapA, gapB, 150 + xa)
  addBlock(xa, y + 6, gapA - 1, y + 9, 18, curOwner)
  addBlock(gapB + 1, y + 6, xb + 6, y + 9, 18, curOwner)
  BLOCK[#BLOCK].leak, BLOCK[#BLOCK - 1].leak = 0.5, 0.5
  curOwner = nil
end

-- Barril de 15x19: tapa elíptica con el aro, duelas que se abomban, dos
-- zunchos de hierro; luz arriba a la izquierda
local function placeBarrel(x, base)
  local BW, BH = 15, 19
  local y = base - BH + 1
  curOwner = { shape = "round", cx = x + 7.5, cy = y + 10, r = 9, base = base }
  local cx = 7
  local function inLid(lx, ly, rx, ry) local dx, dy = (lx - cx) / rx, (ly - 2.5) / ry; return dx * dx + dy * dy <= 1 end
  local function halfW(ly) return (ly < 3 or ly > BH - 3) and 6 or 7 end
  for ly = 0, BH - 1 do
    for lx = 0, BW - 1 do
      local c
      if ly <= 5 and inLid(lx, ly, 7.4, 2.9) then
        c = inLid(lx, ly, 5.6, 1.8) and ((lx + ly < 8) and {206,160,104} or {186,140,88}) or {150,108,66}
        if not inLid(lx, ly - 1, 7.4, 2.9) or not inLid(lx - 1, ly, 7.4, 2.9) or not inLid(lx + 1, ly, 7.4, 2.9) then c = {60,40,28} end
        if (lx == 5 or lx == 9) and inLid(lx, ly, 5.6, 1.8) then c = {150,108,66} end
      elseif ly >= 3 and abs(lx - cx) <= halfW(ly) then
        local rel = (lx - (cx - halfW(ly))) / (2 * halfW(ly))
        c = (rel < 0.18) and {196,140,84} or ((rel < 0.55) and {170,118,70} or ((rel < 0.82) and {150,102,60} or {112,76,46}))
        if lx % 3 == 1 and rel > 0.1 and rel < 0.9 then c = shade(c, 0.9) end
        if ly == 6 or ly == 7 or ly == BH - 6 or ly == BH - 5 then
          c = (ly == 6 or ly == BH - 6) and ((rel < 0.3) and {150,148,156} or {104,100,108}) or {70,66,74}
        end
        if ly == 6 then c = (rel < 0.3) and {150,148,156} or {104,100,108} end
        if abs(lx - cx) == halfW(ly) or ly == BH - 1 then c = {60,40,28} end
      end
      if c then setc(props, x + lx, y + ly, c) end
    end
  end
  addBlock(x + 2, base - 6, x + 12, base, 19, curOwner)
  curOwner = nil
end
placeBarrel(172 * S, 57 * S)
-- Cajón de 17x17: tapa en 3/4 con tablas, frente con marco y riostra
local function placeCrate(x, y, base)
  base = base or (y + 16)
  curOwner = { shape = "flat", base = base }
  for ly = 0, 16 do for lx = 0, 16 do
    local c
    if lx == 0 or lx == 16 or ly == 0 or ly == 16 or ly == 5 then c = {74,50,34}
    elseif ly <= 4 then
      c = (lx % 5 == 0) and {176,130,78} or ((ly == 1) and {226,184,122} or {214,170,108})
    else
      local frame = lx <= 2 or lx >= 14 or ly <= 7 or ly >= 14
      if frame then
        c = (lx == 1 or ly == 6) and {196,150,94} or ((lx == 15 or ly == 15) and {136,96,58} or {176,130,78})
      else
        local d = (lx - 3) - (ly - 8) * 10 / 6
        if abs(d) <= 1 then c = (d < 0) and {196,150,94} or {120,84,52}
        else c = ((ly - 8) % 3 == 2) and {136,96,58} or {164,120,72} end
      end
    end
    setc(props, x + lx, y + ly, c)
  end end
  addBlock(x, base - 5, x + 16, base, 16, curOwner)
  curOwner = nil
end
placeCrate(12 * S, 60 * S)

-- Macetas junto a las puertas: maceta de barro de 9 px con borde y planta
local function placePot(x, y)
  curOwner = { shape = "round", cx = x + 4, cy = y + 5, r = 6, base = y + 11 }
  sprite(props, x, y, {
    "..g.G.g..", ".gGgGgGg.", "gGgGGgGgg", ".gGgggGg.", "ooooooooo", "oRRRRRRro", ".oPPPPpo.", ".oPPPPpo.", ".oPPPppo.", "..ooooo..",
  }, { g = {94,140,60}, G = {150,184,80}, o = {112,60,40}, R = {214,132,88}, r = {176,100,66}, P = {196,112,72}, p = {164,90,58} })
  curOwner = nil
end
placePot(h1.doorX - 18, h1.wallBot - 9)
placePot(h2.doorX - 20, h2.wallBot - 9)

-- Rueda del molino: de frente (eje norte-sur), apoyada en el canal. La parte
-- fija (la sombra sobre la pared) va en Props; aro, rayos y paletas giran en
-- una capa animada. Abajo, el agua tapa la rueda. Medidas a escala S.
ANIM_LAYERS = {}
WHEEL = { x = 232 * S, y = 61 * S, r = 15 * S }
do
  local WX, WY, R = WHEEL.x, WHEEL.y, WHEEL.r
  -- la rueda queda detrás del agua y de la orilla cercana: en cada columna, desde
  -- la primera fila de agua (bajo WY + 8S) hacia abajo no se dibuja nada de la rueda
  local WTOP = {}
  for x = WX - R - 8, WX + R + 8 do
    for y = WY + 8 * S, WY + 12 * S do if inWater(x, y) then WTOP[x] = y; break end end
  end
  local function sub(x, y) return y >= WY + 8 * S and (y >= (WTOP[x] or 1e9) or y >= WY + 12 * S) end
  curOwner = { shape = "round", cx = WX, cy = WY, r = R + 4, base = WY + 14 * S }
  WHEEL.own = curOwner
  -- sombra de la rueda sobre la pared: solo la media luna que asoma abajo a la derecha
  for y = WY - R, WY + R + 8 do for x = WX - R, WX + R + 10 do
    local d0 = sqrt((x + 0.5 - WX) ^ 2 + (y + 0.5 - WY) ^ 2)
    local d = sqrt((x + 0.5 - WX - 6) ^ 2 + (y + 0.5 - WY - 4) ^ 2)
    if d <= R + 5 and d0 > R + 1.2 and y <= houses[1].wallBot and not sub(x, y) then setc(props, x, y, {30,24,30}, 110) end
  end end
  addBlock(WX - R, WY + 10 * S, WX + R, WY + 14 * S, 26 * S, curOwner)
  curOwner = nil

  -- Rueda y agua, sin alfa y solo con la rampa de la madera (WOOD) y del agua
  -- (WATER). Dos opciones de diseño (parámetro rayos=6|12, por defecto 12: elegido por el usuario):
  --   6 rayos dobles, como la rueda aprobada; gira 1/6 de vuelta por loop
  --     (~2 px por frame en el aro: movimiento de píxel completo de una pieza grande).
  --   12 rayos; gira 1/12 de vuelta por loop (~1 px por frame en el aro).
  -- Rayos: cada uno se rasteriza por su eje mayor con exactamente 2 px por
  -- línea de barrido (más 1 px de contorno a cada lado), así nunca engorda; la
  -- parte fraccionaria del centro real decide el tono del par (luz / medio /
  -- sombra de la rampa), de modo que entre frames solo se desliza el límite de luz.
  -- Paletas: piezas rígidas pre-dibujadas por rango de ángulo (cada 15°), que se
  -- trasladan a la posición entera sobre el círculo; cambian de pose escalonadas
  -- (no todas en el mismo frame) y el borde que avanza lleva un tono de la rampa
  -- cuando la posición real va adelantada (antialias animado).
  local TAU = math.pi * 2
  local NSP = tonumber(app.params["rayos"] or "12") or 12
  local TURN = TAU / NSP                       -- giro por loop: cierra sin salto
  local LX, LY = -0.7071, -0.7071              -- hacia la luz (arriba a la izquierda)
  -- aro y cubo: fijos (dependen solo de la posición)
  local RIM = {}
  for y = WY - R - 1, WY + R + 1 do for x = WX - R - 1, WX + R + 1 do
    local dx, dy = x + 0.5 - WX, y + 0.5 - WY
    local d = sqrt(dx * dx + dy * dy)
    if d >= R - 5.5 and d <= R + 0.6 then
      local c = ((dx + dy) < -R * 0.4) and WOOD.hi or ((dx + dy) > R * 0.5 and WOOD.lo or WOOD.base)
      if d > R - 0.4 or d < R - 4.6 then c = WOOD.out
      elseif d > R - 1.5 and (dx + dy) < 0 then c = WOOD.hi
      elseif abs(d - (R - 3)) < 0.5 then c = WOOD.line end
      RIM[y * W + x] = c
    end
  end end
  -- antialias fijo del aro (opaco, tono WOOD.line): en cada rincón del escalón,
  -- el píxel de afuera que toca el contorno por dos lados
  local RIMAA = {}
  for y = WY - R - 3, WY + R + 3 do for x = WX - R - 3, WX + R + 3 do
    if not RIM[y * W + x] then
      local n = 0
      for _, d in ipairs({ {1,0}, {-1,0}, {0,1}, {0,-1} }) do
        if RIM[(y + d[2]) * W + x + d[1]] then n = n + 1 end
      end
      if n >= 2 then RIMAA[y * W + x] = WOOD.line end
    end
  end end
  -- un rayo: 2 px por línea de barrido del eje mayor + contorno a los lados
  local function spoke(core, edge, a, t0, t1)
    local ca, sa = math.cos(a), math.sin(a)
    local xmaj = abs(ca) >= abs(sa)
    -- normal del lado "primero" del par (arriba si eje mayor x, izquierda si y)
    local nx, ny
    if xmaj then nx, ny = sa, -ca; if ny > 0 then nx, ny = -nx, -ny end
    else nx, ny = -sa, ca; if nx > 0 then nx, ny = -nx, -ny end end
    local lit = nx * LX + ny * LY
    local strong = abs(lit) > 0.3
    local L, M, D = WOOD.hi, WOOD.base, WOOD.lo
    if not strong then L, M, D = WOOD.base, WOOD.base, WOOD.lo end
    local T1, T2 = L, D                         -- tono del primero y del segundo
    if lit < 0 then T1, T2 = D, L end
    local lo, hi
    if xmaj then lo, hi = WX + min(ca * t0, ca * t1), WX + max(ca * t0, ca * t1)
    else lo, hi = WY + min(sa * t0, sa * t1), WY + max(sa * t0, sa * t1) end
    for m = floor(lo), floor(hi) do
      local t = ((m + 0.5) - (xmaj and WX or WY)) / (xmaj and ca or sa)
      if t >= t0 and t <= t1 then
        local c = (xmaj and WY or WX) + t * (xmaj and sa or ca)   -- centro real
        local e = c - 1
        local k = floor(e + 0.5)
        local g = e - k + 0.5
        local c1, c2 = T1, T2
        if g < 1 / 3 then c1 = M elseif g >= 2 / 3 then c2 = M end
        local function P(q) if xmaj then return q * W + m else return m * W + q end end
        core[P(k)] = c1; core[P(k + 1)] = c2
        edge[P(k - 1)] = true; edge[P(k + 2)] = true
      end
    end
  end
  -- poses de paleta pre-dibujadas: tabla de 5 px de ancho por 6 de largo,
  -- rasterizada una sola vez por ángulo cuantizado (cada 15°)
  local QA = TAU / 24
  local POSES = {}
  local function pose(qi)
    qi = qi % 24
    if POSES[qi] then return POSES[qi] end
    local th = qi * QA
    local ca, sa = math.cos(th), math.sin(th)
    local tx, ty = -sa, ca                      -- tangente
    local litSide = ((tx * LX + ty * LY) > 0) and 1 or -1
    local px = {}
    for j = -6, 6 do for i = -6, 6 do
      local u = i * ca + j * sa                 -- radial
      local v = i * tx + j * ty                 -- tangencial
      if u >= -3.5 and u <= 3.0 and abs(v) <= 2.5 then
        local c
        if abs(v) > 1.5 or u > 2.0 then c = WOOD.out
        elseif v * litSide > 0.5 then c = WOOD.hi
        elseif v * litSide < -0.5 then c = WOOD.lo
        else c = WOOD.base end
        px[#px + 1] = { i, j, c }
      end
    end end
    -- borde de avance (giro con ángulo decreciente: hacia +(sin, -cos)):
    -- píxeles vacíos pegados al contorno de ese lado
    local occ = {}
    for _, p in ipairs(px) do occ[p[2] * 64 + p[1]] = true end
    local mx, my = sa, -ca
    local sx = (abs(mx) >= abs(my)) and ((mx > 0) and 1 or -1) or 0
    local sy = (sx == 0) and ((my > 0) and 1 or -1) or 0
    local lead = {}
    for _, p in ipairs(px) do
      local q = (p[2] + sy) * 64 + p[1] + sx
      if not occ[q] then local u = (p[1] + sx) * ca + (p[2] + sy) * sa; if u > -2.5 then lead[q] = { p[1] + sx, p[2] + sy } end end
    end
    local ll = {}
    for _, v in pairs(lead) do ll[#ll + 1] = v end
    POSES[qi] = { px = px, lead = ll, mx = mx, my = my }
    return POSES[qi]
  end
  local function outline(img, core, edge, put)
    for idx, _ in pairs(edge) do if not core[idx] then put(idx % W, idx // W, WOOD.out) end end
  end
  table.insert(ANIM_LAYERS, { "Rueda y agua", function(f)
    local img = newImg()
    local a0 = -TURN * (f / 16)
    local function put(x, y, c) if not sub(x, y) then set(img, x, y, C(c)) end end
    -- antialias fijo del aro (debajo de rayos y paletas)
    for idx, c in pairs(RIMAA) do put(idx % W, idx // W, c) end
    -- rayos
    local SP, ED = {}, {}
    for i = 0, NSP - 1 do spoke(SP, ED, a0 + i * TAU / NSP, 4, R - 4.5) end
    outline(img, SP, ED, put)
    for idx, c in pairs(SP) do put(idx % W, idx // W, c) end
    -- aro (fijo) encima de las puntas de los rayos
    for idx, c in pairs(RIM) do put(idx % W, idx // W, c) end
    -- paletas rígidas: pose por rango de ángulo (desfasado 5° entre vecinas para
    -- que no cambien todas en el mismo frame) y traslación entera sobre el círculo
    -- Camino en píxeles: cada paleta va de un puesto (cada 30°, posición
    -- redondeada) al siguiente en 16 frames; entre puestos, el recorrido real en
    -- x y en y se reescala al total entero de píxeles de ese tramo, así el
    -- píxel que sobra (17 px de arco en 16 frames) se reparte y la paleta avanza
    -- siempre de a 1 px por frame, sin el tirón de 2 px una vez por loop.
    local RC = R + 2.5
    local SL = TAU / 12
    local function rnd(v) return floor(v + 0.5) end
    local function spos(s) return WX + RC * math.cos(s * SL), WY + RC * math.sin(s * SL) end
    local function padPix(s)
      local kh = math.ceil(s - 1e-9)
      local hx, hy = spos(kh)
      if kh - s < 1e-9 then return rnd(hx), rnd(hy) end
      local lx, ly = spos(kh - 1)
      local fx, fy = spos(s)
      local v = kh - s
      local function ax1(f_, h_, l_)
        local u = (abs(l_ - h_) >= 0.5) and (f_ - h_) / (l_ - h_) or v
        return rnd(h_) + rnd((rnd(l_) - rnd(h_)) * u)
      end
      return ax1(fx, hx, lx), ax1(fy, hy, ly)
    end
    for i = 0, 11 do
      local th = a0 + i * TAU / 12
      local qi = floor((th + (i % 3) * QA / 3) / QA + 0.5)
      local P = pose(qi)
      local ax, ay = padPix(th / SL)
      -- (sin antialias de avance: a la altura del aro la paleta se mueve 1-2 px por
      -- frame, así que ese píxel solo prendería y apagaría según el redondeo)
      for _, p in ipairs(P.px) do put(ax + p[1], ay + p[2], p[3]) end
    end
    -- cubo con su perno
    for y = -5, 5 do for x = -5, 5 do
      local r2 = x * x + y * y
      if r2 <= 26 then
        local c = (r2 >= 18) and {40,34,36} or ((x + y < -1) and {170,164,168} or {96,90,96})
        if r2 <= 2 then c = {60,54,60} end
        put(WX + x, WY + y, c)
      end
    end end
    -- espuma donde las paletas salen del agua: trozos de una fila que bajan con
    -- la corriente (1 px cada 4 frames, 4 px por loop = la separación) y crecen o
    -- se achican de a un píxel; en las puntas de la zona se apagan a tono claro
    local xa, xb = WX - 16, WX + 20
    for row = 0, 1 do
      local yy = WY + 9 * S + row * 2
      for j = -2, 11 do
        local x = xa + 4 * j + row * 2 + floor(f / 4)
        local u = j + f / 16
        local L = 1 + floor(1.5 + 1.5 * math.sin(TAU * u / 3 + row * 2) + 0.5) - row
        L = min(L, floor(min(x - xa, xb - x) / 3))
        for q = 0, L - 1 do
          if inWater(x + q, yy) then setc(img, x + q, yy, (L >= 2) and WATER.dash or WATER.light) end
        end
      end
    end
    -- corriente del río: rayas de 4 px que bajan 1 px por frame (cada 16 px),
    -- cuerpo en tono claro del agua y la punta en espuma
    for li, lane in ipairs({ -0.4, 0.3 }) do
      for y0 = (f + li * 7) % 16 - 16, H, 16 do
        for k = 0, 3 do
          local y = y0 + k
          if y >= 0 and y < H and not (y >= BRIDGE.y0 - 2 and y <= BRIDGE.y1 + 4) then
            local x = floor(riverX(y) + lane * riverHW(y) + 0.5)
            if inRiver(x, y) and inRiver(x - 3, y) and inRiver(x + 3, y) then
              setc(img, x, y, (k == 3) and WATER.dash or WATER.light)
            end
          end
        end
      end
    end
    -- corriente del canal: rayas de 3 px que avanzan 1 px por frame por el trazado
    local acc = 0
    for i = 1, #CANAL - 1 do
      local a, b = CANAL[i], CANAL[i + 1]
      local L = sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
      for sdist = 0, L - 1 do
        local m = (floor(acc + sdist) - f) % 16
        if m < 3 then
          local t = sdist / L
          local x, y = floor(a[1] + (b[1] - a[1]) * t + 0.5), floor(a[2] + (b[2] - a[2]) * t + 0.5)
          if inCanal(x, y) and not (y >= 104 * S and y <= 126 * S and x > 240 * S) and not (x > WX - R - 4 and x < WX + R + 4 and y < WY + 12 * S) then
            setc(img, x, y, (m == 2) and WATER.dash or WATER.light)
          end
        end
      end
      acc = acc + L
    end
    return img
  end })
end

-- Puente de tablas sobre el río: tablas atravesadas de 4 px con las puntas
-- desparejas, estribos de piedra en las orillas y una baranda a cada lado (la
-- de atrás detrás de las tablas, la de adelante por delante).
do
  local x0, x1, y0, y1 = BRIDGE.x0, BRIDGE.x1, BRIDGE.y0, BRIDGE.y1
  curOwner = { shape = "flat", base = y1 }
  -- estribos de bloques de piedra
  for _, ex in ipairs({ x0, x1 - 12 }) do
    for y = y0 - 2, y1 + 6 do for x = ex, ex + 12 do
      local row = (y - y0) // 5
      local bx = (x - ex + (row % 2) * 3) // 6
      local c = STONE[floor(hash(bx, row, 150) * 3) + 1]
      if (y - y0) % 5 == 0 or (x - ex + (row % 2) * 3) % 6 == 0 then c = MORTAR
      elseif (y - y0) % 5 == 1 then c = shade(c, 1.08) end
      if x == ex or x == ex + 12 or y == y1 + 6 then c = {88,84,86} end
      setc(props, x, y, c)
    end end
  end
  -- baranda de atrás
  for x = x0 + 4, x1 - 4 do setc(props, x, y0 - 14, WOOD.out); setc(props, x, y0 - 13, WOOD.hi); setc(props, x, y0 - 12, WOOD.base); setc(props, x, y0 - 11, WOOD.out) end
  for x = x0 + 4, x1 - 4, 16 do
    for y = y0 - 14, y0 do setc(props, x, y, WOOD.out); setc(props, x + 1, y, WOOD.hi); setc(props, x + 2, y, WOOD.lo); setc(props, x + 3, y, WOOD.out) end
  end
  -- tablas
  for x = x0 + 2, x1 - 2 do
    local p = (x - x0) // 4
    local top = y0 + ((hash(p, 0, 151) < 0.3) and 1 or 0)
    local bot = y1 - ((hash(p, 1, 151) < 0.3) and 1 or 0)
    for y = top, bot do
      local c = (p % 2 == 0) and WOOD.base or shade(WOOD.base, 0.92)
      if (x - x0) % 4 == 0 then c = WOOD.out elseif (x - x0) % 4 == 1 then c = shade(c, 1.1) end
      if hash(p, y // 6, 154) < 0.12 and (x - x0) % 4 == 2 then c = WOOD.line end
      if y == top then c = WOOD.hi end
      if y >= bot - 1 then c = WOOD.out end
      setc(props, x, y, c)
    end
    -- clavos en los extremos
    if (x - x0) % 4 == 2 then setc(props, x, top + 2, {80,76,84}); setc(props, x, bot - 3, {80,76,84}) end
  end
  -- baranda de adelante
  for x = x0 + 4, x1 - 4 do
    setc(props, x, y1 - 13, WOOD.out); setc(props, x, y1 - 12, WOOD.hi); setc(props, x, y1 - 11, WOOD.base)
    setc(props, x, y1 - 10, WOOD.lo); setc(props, x, y1 - 9, WOOD.out)
  end
  for x = x0 + 4, x1 - 4, 16 do
    for y = y1 - 13, y1 + 3 do setc(props, x, y, WOOD.out); setc(props, x + 1, y, WOOD.hi); setc(props, x + 2, y, WOOD.lo); setc(props, x + 3, y, WOOD.out) end
    for q = 0, 3 do setc(props, x + q, y1 + 4, WOOD.out) end
  end
  addBlock(x0, y1 - 4, x1, y1, 8 * S, curOwner)
  BLOCK[#BLOCK].leak = 0.6
  curOwner = nil
end

-- Pasarela de tablas sobre el canal, frente a la puerta del molino
do
  local h = houses[1]
  local cx = h.doorX + 10
  local ys, ye = nil, nil
  for y = h.wallBot + 4, h.wallBot + 60 do
    for x = cx - 10, cx + 10 do if inCanal(x, y) then ys = ys or y; ye = y end end
  end
  if ys then
    curOwner = { shape = "flat", base = ye + 4 }
    for y = ys - 4, ye + 4 do
      local row = (y - ys + 4) // 4
      local l = cx - 11 - ((hash(row, 0, 152) < 0.4) and 1 or 0)
      local r = cx + 11 + ((hash(row, 1, 152) < 0.4) and 1 or 0)
      for x = l, r do
        local ly = (y - ys + 4) % 4
        local c = (ly == 0) and WOOD.hi or ((ly == 3) and WOOD.out or WOOD.base)
        if x == l or x == r then c = WOOD.out end
        if y >= ye + 3 then c = WOOD.out end
        setc(props, x, y, c)
      end
    end
    curOwner = nil
  end
end

-- Alcantarilla: el camino pasa sobre el canal en una losa de piedra, con la
-- boca oscura a cada lado
do
  curOwner = { shape = "flat", base = 124 * S }
  for y = 100 * S, 130 * S do for x = 240 * S, 275 * S do
    if inCanal(x, y) then
      if inRoadRaw(x, y) then
        local row = y // 5
        local c = (((x + (row % 2) * 4) // 8) % 2 == 0) and {166,160,150} or {150,144,136}
        if y % 5 == 0 or (x + (row % 2) * 4) % 8 == 0 then c = MORTAR end
        setc(props, x, y, c)
      elseif inRoadRaw(x, y + 1) or inRoadRaw(x, y + 2) or inRoadRaw(x, y + 3) or inRoadRaw(x, y + 4) then
        setc(props, x, y, {30,34,44})
      elseif inRoadRaw(x, y - 1) or inRoadRaw(x, y - 2) then
        setc(props, x, y, {40,48,60})
      end
    end
  end end
  curOwner = nil
end

-- Juncos en las orillas del río: matas de tallos con espigas marrones
do
  local reed = {
    "..h.....h..",
    "..h..h..h..",
    "..g..h..g..",
    ".gg..g.gg..",
    ".g..gg.g..g",
    "gg..g..gg.g",
    "g..gGg..gGg",
    ".g.gGg.gGg.",
    ".gGgGgGgGg.",
    "..gGgGgGg..",
    ".gGgGgGgGg.",
    "..ggggggg..",
  }
  for i = 1, 14 do
    local y = (10 + floor(hash(i, 3, 153) * 160)) * S
    if not (y > 96 * S and y < 132 * S) then
      local side = (i % 2 == 0) and 1 or -1
      local x = floor(riverX(y) + side * (riverHW(y) + 3) - 5)
      curOwner = { shape = "round", cx = x + 5, cy = y + 6, r = 6, base = y + 11 }
      sprite(props, x, y, reed, { h = {124,80,46}, g = {84,128,56}, G = {126,164,74} })
      curOwner = nil
    end
  end
end

-- Poste indicador junto a la salida oeste: dos tablas que apuntan a lugares
do
  local px, py = 22 * S, 104 * S
  curOwner = { shape = "flat", base = py }
  for y = py - 36, py do setc(props, px - 1, y, WOOD.out); setc(props, px, y, WOOD.hi); setc(props, px + 1, y, WOOD.base); setc(props, px + 2, y, WOOD.lo); setc(props, px + 3, y, WOOD.out) end
  rect(props, px - 2, py + 1, px + 4, py + 1, C({60,44,32}, 160))
  -- tabla de arriba apunta al oeste, la de abajo al este
  sprite(props, px - 16, py - 33, { "..oooooooooooooo..", ".oHHHHHHHHHHHHHHo.", "oHHlHlHHlllHlHHHHo", ".oBBBBBBBBBBBBBBo.", "..oooooooooooooo.." },
    { o = WOOD.out, H = WOOD.hi, B = WOOD.base, l = WOOD.line })
  sprite(props, px + 1, py - 24, { "..oooooooooooooo..", ".oHHHHHHHHHHHHHHo.", "oHHHHllHlHllHlHHHo", ".oBBBBBBBBBBBBBBo.", "..oooooooooooooo.." },
    { o = WOOD.out, H = WOOD.base, B = WOOD.lo, l = WOOD.line })
  addBlock(px, py - 4, px + 3, py, 18 * S, curOwner)
  curOwner = nil
end

-- Bolsas de harina junto a la puerta del molino: arpillera atada arriba,
-- panza que se apoya en el suelo, un poco de harina derramada
do
  local function sack(x, y)
    curOwner = { shape = "round", cx = x + 6, cy = y + 7, r = 8, base = y + 13 }
    sprite(props, x, y, {
      "....oooo....", "...oTttTo...", "....oTTo....", "..oosSSsoo..", ".osSSSSSSdo.", "osSSSSSSSSdo",
      "osSSSSSSSddo", "osSSSSSSSSdo", "oSSSSSSSSddo", "oSSSSSSSdddo", ".oSSSSSSddo.", "..oooooooo..",
    }, { o = {120,108,90}, T = {150,128,96}, t = {120,100,70}, s = {250,246,236}, S = {226,220,206}, d = {184,176,162} })
    addBlock(x + 2, y + 9, x + 9, y + 12, 12, curOwner)
    curOwner = nil
  end
  local h = houses[1]
  sack(h.doorX - 22, h.wallBot - 12)
  sack(h.doorX - 34, h.wallBot - 10)
  for k = 0, 5 do setc(props, h.doorX - 22 + k * 2, h.wallBot + 2, {236,232,222}, 200) end
end
-- Faroles de calle (poste de hierro con base de piedra). Hechos a mano: base
-- de piedra redondeada con alguna mella, pie ensanchado, un anillo a media
-- altura (el usuario los quiere rectos: nada de tramos vencidos; el
-- contorno sigue continuo). La cabeza varía: con o sin remate en punta.
local lampOwn, lampLean = {}, {}
local LEANS = { 0 }
for i, l in ipairs(lamps) do
  local x, y = l[1], l[2]
  local lean = LEANS[(i - 1) % #LEANS + 1]
  lampLean[i] = lean
  curOwner = { shape = "flat", base = y }
  lampOwn[i] = curOwner
  -- base de piedra de 11x6, redondeada, con una mella en algunos
  local chip = (i % 2 == 0) and "oHHHHHHhhho" or "o..HHHHhhho"
  sprite(props, x - 5, y - 5, { ".ooooooooo.", chip, "oHhhhhhhhdo", "oSSSSSSSSdo", "oSSSSSSSddo", ".ooooooooo." },
    { o = {82,78,78}, H = {196,190,178}, h = {168,162,152}, S = {148,142,134}, d = {116,110,104} })
  if i % 2 == 1 then setc(props, x - 4, y - 4, {148,142,134}); setc(props, x - 3, y - 4, {168,162,152}) end
  -- pie ensanchado de hierro
  sprite(props, x - 3, y - 8, { ".ooooo.", "oMhMMMo", "ooooooo" }, { o = {36,34,44}, M = {60,58,72}, h = {104,102,116} })
  -- poste de 4 px: tramo de abajo recto, tramo de arriba (sobre el anillo) vencido
  local ring = y - 20
  for yy = y - 37, y - 9 do
    local ox = (yy < ring) and lean or 0
    setc(props, x - 2 + ox, yy, {36,34,44}); setc(props, x - 1 + ox, yy, {104,102,116})
    setc(props, x + ox, yy, {72,70,84}); setc(props, x + 1 + ox, yy, {36,34,44})
  end
  -- anillo
  sprite(props, x - 3, ring - 1, { ".oooo.", "oMhMMo", ".oooo." }, { o = {36,34,44}, M = {92,90,104}, h = {140,138,152} })
  -- cabeza: techito, cuatro vidrios con su marco y el fondo con remate
  local hx = x + lean
  local rows = {
    ".....ooo.....", "....oMMMo....", "..ooooooooo..", ".oMhhMMMMMMo.", "ooooooooooooo",
    ".oLWoWWWoWLo.", ".oWWoWWWoWWo.", ".oLWoWWWoWLo.", ".oWWoWWWoWWo.", ".ooooooooooo.", "...ohMMMMo...", "....ohMo....." }
  if i % 2 == 1 then rows[1] = "......o......"; table.insert(rows, 1, "......o......"); rows[2] = ".....ooo....." end
  sprite(props, hx - 6, y - 37 - #rows, rows,
    { o = {34,32,44}, M = {74,72,86}, h = {110,108,124}, W = {240,246,255}, L = {196,212,238} })
  emit(hx - 4, y - 37 - #rows + (#rows - 7), hx + 4, y - 37 - 4)
  addBlock(x - 2, y - 2, x + 1, y, 17 * S, curOwner)
  curOwner = nil
end

---------------------------------------------------------------------------
-- Capa: Árboles y arbustos (follaje en racimos)
---------------------------------------------------------------------------
local arboles = newImg()
OWNIMG[arboles] = true

local function clumpFoliage(img, clumps, P)
  -- Cada racimo se sombrea como una esfera (luz arriba a la izquierda). El
  -- contorno oscuro va solo contra el exterior de la copa; donde un racimo se
  -- apoya sobre otro, el borde es la sombra del de arriba (tono oscuro), no una
  -- línea: así no se apilan anillos. Adentro, hojas: cada celda de 4x3 lleva
  -- una pincelada clara arriba o una oscura abajo.
  table.sort(clumps, function(a, b) return a[2] < b[2] end)
  local owner, x0, y0, x1, y1 = {}, 1e9, 1e9, -1e9, -1e9
  for ci, cl in ipairs(clumps) do
    local ccx, ccy, cr = cl[1], cl[2], cl[3]
    for y = floor(ccy - cr) - 1, floor(ccy + cr) + 1 do
      for x = floor(ccx - cr) - 1, floor(ccx + cr) + 1 do
        local ex, ey = x + 0.5 - ccx, y + 0.5 - ccy
        if ex * ex + ey * ey <= cr * cr then
          owner[y * 100000 + x] = ci
          x0, y0, x1, y1 = min(x0, x), min(y0, y), max(x1, x), max(y1, y)
        end
      end
    end
  end
  local STEP = { P.top, P.hi, P.base, P.dark }
  local seed = floor(clumps[1][1] * 7 + clumps[1][2] * 13) % 997
  for y = y0, y1 do
    for x = x0, x1 do
      local ci = owner[y * 100000 + x]
      if ci then
        local cl = clumps[ci]
        local s = (x + 0.5 - cl[1] + (y + 0.5 - cl[2]) * 1.2) / cl[3]
        local lv = (s < -0.8) and 1 or ((s < -0.25) and 2 or ((s < 0.5) and 3 or 4))
        -- hojas
        local row = floor(y / 3)
        local lx, ly = (x + (row % 2) * 2) % 4, y % 3
        local hc = hash(floor((x + (row % 2) * 2) / 4), row, seed)
        if ly == 0 and lx >= 1 and lx <= 2 and hc < 0.45 and lv > 1 then lv = lv - 1
        elseif ly == 2 and lx >= 1 and hc > 0.62 and lv < 4 then lv = lv + 1 end
        local c = STEP[lv]
        local r, d = owner[y * 100000 + x + 1], owner[(y + 1) * 100000 + x]
        local l, u = owner[y * 100000 + x - 1], owner[(y - 1) * 100000 + x]
        if (not r or not d) and s > -0.3 then c = P.out
        elseif not l or not u then c = (lv >= 3) and STEP[3] or c
        elseif (r and r > ci) or (d and d > ci) then
          -- borde contra un racimo que tapa a este: sombra de 2 px
          c = P.dark
        elseif s > -0.3 and ((owner[y * 100000 + x + 2] or 0) > ci or (owner[(y + 2) * 100000 + x] or 0) > ci) then
          c = (lv <= 2) and P.base or P.dark
        end
        setc(img, x, y, c)
      end
    end
  end
  -- antialiasing del contorno de la copa contra lo que haya detrás
  aaShape(img, x0 - 1, y0 - 1, x1 + 1, y1 + 1, function(fx, fy)
    for _, cl in ipairs(clumps) do
      local ex, ey = fx - cl[1], fy - cl[2]
      if ex * ex + ey * ey <= cl[3] * cl[3] then return true end
    end
    return false
  end, function(fx, fy)
    local bd, bx, by = 1e9, 0, 1
    for _, cl in ipairs(clumps) do
      local ex, ey = fx - cl[1], fy - cl[2]
      local d = sqrt(ex * ex + ey * ey) - cl[3]
      if d < bd then bd, bx, by = d, ex, ey end
    end
    return bx, by
  end)
end

-- Forma de cada árbol: centro de la copa (con la inclinación), estiramiento y
-- una paleta propia apenas corrida, para que no haya dos iguales.
local function treeShape(t, ti)
  local r = t[3] * 1.25
  local form = t[5] or "ancho"
  local lean = (form == "der") and 1 or ((form == "izq") and -1 or 0)
  local sx = (form == "ancho") and 1.18 or ((form == "alto") and 0.78 or 1.0)
  local sy = (form == "alto") and 1.22 or ((form == "ancho") and 0.82 or 1.0)
  local ccx = t[1] + lean * r * 0.28
  local ccy = t[2] - r * 0.25 - ((form == "alto") and r * 0.2 or 0)
  return r, lean, sx, sy, ccx, ccy
end
local function treePalette(P, ti)
  local kv = 0.94 + 0.12 * hash(ti, 3, 95)          -- valor
  local kw = 0.97 + 0.06 * hash(ti, 4, 95)          -- temperatura (rojo contra azul)
  local Q = {}
  for k, c in pairs(P) do Q[k] = { c[1] * kv * kw, c[2] * kv, c[3] * kv / kw } end
  return Q
end

-- Árbol orgánico: tronco que se ensancha abajo y se curva hacia la copa, con
-- raíces que asoman; copa de racimos de tamaños desparejos con lóbulos que
-- rompen la silueta. Los pinos son pisos de racimos que se angostan hacia arriba.
local function drawTree(img, t, ti)
  local kind = t[4]
  local r, lean, sx, sy, ccx, ccy = treeShape(t, ti)
  local cx, cy = t[1], t[2]
  local P = treePalette(FOL[kind], ti)
  local birch, pine = kind == "autumn", kind == "pine"
  local ty0, ty1 = floor(cy - (pine and r * 0.2 or 0)), floor(cy + r + 2)
  -- el tronco es una pared vertical bajo la copa: dueño propio, plano
  local canopy = curOwner
  curOwner = canopy and { shape = "flat", trunk = true, base = canopy.base } or nil
  if canopy then canopy.trunkOwner = curOwner end
  local TL, TM, TD
  if birch then TL, TM, TD = {128,120,110}, {102,96,88}, {74,68,64}
  elseif pine then TL, TM, TD = {120,84,58}, {92,62,44}, {62,42,32}
  else TL, TM, TD = {140,100,64}, {110,78,50}, {80,56,38} end
  local tw = t.viejo and 11 or ((t[3] >= 12 * S) and 7 or 5)
  for y = ty0, ty1 do
    local u = (ty1 - y) / max(1, ty1 - ty0)            -- 0 abajo, 1 arriba
    local ox = floor(lean * 2.2 * S * u ^ 1.6 + 0.5)   -- se curva hacia la copa
    local fl = (y >= ty1 - 1) and 2 or ((y >= ty1 - 3) and 1 or 0)   -- se ensancha al pie
    local w = tw + 2 * fl
    local xl = cx - floor(tw / 2) + ox - fl
    for x = xl, xl + w - 1 do
      local lx = x - xl
      local c = (lx == 0) and TD or ((lx == 1) and TL or ((lx == w - 1) and TD or ((lx == w - 2) and shade(TM, 0.82) or TM)))
      -- corteza: surcos verticales cortados
      if lx >= 2 and lx <= w - 3 and hash(x - ox, (y + lx * 3) // 5, 97 + ti) < 0.18 then c = shade(TM, 0.78) end
      setc(img, x, y, c)
    end
    -- árbol viejo: corteza con surcos verticales cortados y un hueco
    if t.viejo then
      if hash(y // 4, ti, 98) < 0.6 then setc(img, xl + 3, y, TD) end
      if hash(y // 5, ti, 99) < 0.5 then setc(img, xl + 7, y, shade(TM, 0.8)) end
      if y >= ty1 - 15 and y <= ty1 - 11 then
        setc(img, xl + 5, y, {44,30,24}); setc(img, xl + 6, y, {52,36,28})
        if y > ty1 - 15 and y < ty1 - 11 then setc(img, xl + 4, y, {64,44,32}) end
      end
    end
    -- abedul: marcas oscuras horizontales cortas, a alturas desparejas
    if birch and hash(y // 2, ti, 96) < 0.22 and y < ty1 - 2 and y % 2 == 0 then
      for q = 1, 3 do setc(img, xl + q + floor(hash(y, ti, 97) * 2), y, {52,46,44}) end
    end
  end
  -- raíces: una a cada lado, de largo distinto
  -- raíces: una a cada lado, de largo distinto, de 2 px de alto que se afinan
  local rl, rr = 2 + floor(hash(ti, 1, 97) * 3), 2 + floor(hash(ti, 2, 97) * 3)
  if t.viejo then rl, rr = rl + 3, rr + 3 end
  local xL, xR = cx - floor(tw / 2) - 2, cx - floor(tw / 2) + tw + 1
  for k = 1, rl do
    setc(img, xL - k, ty1, (k == rl) and TD or TM)
    if k < rl * 0.6 then setc(img, xL - k, ty1 - 1, TL) end
  end
  for k = 1, rr do
    setc(img, xR + k, ty1, TD)
    if k < rr * 0.6 then setc(img, xR + k, ty1 - 1, TM) end
  end
  curOwner = canopy

  local clumps = {}
  if pine then
    -- pisos triangulares de abajo hacia arriba: cada piso cuelga sobre el de
    -- abajo con el borde inferior en festón. Luz arriba a la izquierda.
    local tiers = 3
    local apex = cy - r * 1.15
    local bottom = cy + r * 0.55
    for k = tiers - 1, 0, -1 do
      local yA = apex + k * (bottom - apex) * 0.24
      local yB = apex + (bottom - apex) * (0.3 + 0.7 * (k + 1) / tiers)
      local wB = r * (0.5 + 0.5 * (k + 1) / tiers)
      -- cada piso es asimétrico: un lado más largo que el otro, corrido 0-1 px
      local wl = wB * (0.86 + 0.28 * hash(k, ti, 102))
      local wr = wB * (0.86 + 0.28 * hash(k, ti, 103))
      local tx = cx + floor((hash(k, ti, 104) - 0.5) * 2.4 + 0.5) * ((k == 0) and 0 or 1)
      local function inside(x, y)
        local xr = x + 0.5 - tx
        if y + 0.5 < yA then return false end
        local fy = (y + 0.5 - yA) / (yB - yA)
        local hw = ((xr < 0) and wl or wr) * min(fy, 1) ^ 0.85
        if math.abs(xr) > hw then return false end
        -- festón: el borde de abajo baja en dientes de 3 a 4 px, de alto desparejo
        local tooth = (1.0 + 0.8 * hash(floor(xr / (3 * S)), k, ti + 105)) * S * math.abs(math.sin((xr / S + hash(k, ti, 101) * 3) * 0.95))
        return y + 0.5 <= yB + tooth
      end
      for y = floor(yA) - 1, floor(yB) + 3 * S do
        for x = floor(cx - wB * 1.2) - 2, floor(cx + wB * 1.2) + 2 do
          if inside(x, y) then
            local fy = clamp((y + 0.5 - yA) / (yB - yA), 0.05, 1)
            local rel = (x + 0.5 - tx) / (wB * fy ^ 0.85 + 0.5)
            local c
            if not inside(x, y + 1) or not inside(x + 1, y) and rel > 0 then c = P.out
            elseif not inside(x - 1, y) and rel < 0 then c = P.dark                 -- canto izquierdo
            elseif rel < -0.35 and fy < 0.6 then c = P.top
            elseif rel < -0.1 then c = P.hi
            elseif rel < 0.45 then c = P.base
            else c = P.dark end
            setc(img, x, y, c)
          end
        end
      end
      -- para la sombra: círculos que siguen el piso
      table.insert(clumps, { tx + (wr - wl) / 2, (yA + yB) / 2 + (yB - yA) * 0.15, wB * 0.8 })
    end
  else
    local n = floor(r / S * 0.9) + 4
    for i = 1, n do
      local a = hash(i, ti, 90) * math.pi * 2
      local d = sqrt(hash(i, ti, 91)) * r * 0.62
      local size = r * (0.26 + hash(i, ti, 92) * 0.3)          -- más desparejos
      table.insert(clumps, { ccx + math.cos(a) * d * sx, ccy + math.sin(a) * d * 0.8 * sy, size })
    end
    -- lóbulos que rompen la silueta (2 a 3), en el borde
    local nb = 2 + floor(hash(ti, 5, 93) * 2)
    for i = 1, nb do
      local a = hash(i, ti, 94) * math.pi * 2
      table.insert(clumps, { ccx + math.cos(a) * r * 0.78 * sx, ccy + math.sin(a) * r * 0.62 * sy, r * (0.24 + 0.08 * hash(i, ti, 95)) })
    end
    table.insert(clumps, { ccx, ccy - r * 0.05, r * 0.52 })
    local branch = C(birch and {120,112,106} or {86,60,40})
    for i = 1, min(4, #clumps) do
      line(img, cx - 1 + lean * 2 * S, cy + r * 0.2, clumps[i][1], clumps[i][2] + 1, branch)
      line(img, cx + lean * 2 * S, cy + r * 0.2, clumps[i][1] + 1, clumps[i][2] + 1, branch)
    end
  end
  if not pine then clumpFoliage(img, clumps, P) end
  t.clumps = clumps
end

local items = {}
for i, t in ipairs(trees) do table.insert(items, { y = t[2] + t[3], f = function()
  local r, lean, sx, sy, ccx, ccy = treeShape(t, i)
  if t[4] == "pine" then ccx, ccy = t[1], t[2] - r * 0.35 end
  curOwner = { shape = "round", tree = true, autumn = (t[4] == "autumn"), cx = ccx, cy = ccy, r = r, base = floor(t[2] + r + 2) }
  drawTree(arboles, t, i)
  addBlock(t[1] - 2 * S, curOwner.base - 2 * S, t[1] + S, curOwner.base, 14 * S, curOwner.trunkOwner)
  -- copa: tapa los rayos que la cruzan entre su altura baja y alta
  local cr = floor(r * 0.7)
  local cb = { t[1] - cr, curOwner.base - floor(r * 0.6), t[1] + cr, curOwner.base, hb = 26 * S, lo = 8 * S, o = curOwner }
  table.insert(BLOCK, cb)
  curOwner = nil
end }) end
for bi, b in ipairs(bushes) do
  table.insert(items, { y = b[2] + b[3], f = function()
    local cx, cy, r = b[1], b[2], b[3]
    curOwner = { shape = "round", cx = cx, cy = cy, r = r, base = cy + r }
    -- cada arbusto distinto: forma (bajo y ancho, redondo, alto), cantidad y
    -- tamaño de racimos, lóbulos sueltos en el borde, y su propia paleta
    -- (verde, verde oscuro o rojizo) con algunas flores o bayas
    local forms = { { 1.35, 0.7 }, { 1.0, 1.0 }, { 0.8, 1.2 } }
    local fm = forms[floor(hash(bi, 1, 110) * 3) + 1]
    local n = 4 + floor(hash(bi, 2, 110) * 4)
    local cl = {}
    for i = 1, n do
      local a = hash(i, bi, 111) * math.pi * 2
      local d = sqrt(hash(i, bi, 112)) * r * 0.5
      table.insert(cl, { cx + math.cos(a) * d * fm[1], cy + math.sin(a) * d * 0.75 * fm[2],
        r * (0.5 + 0.28 * hash(i, bi, 113)) })
    end
    -- un lóbulo que sobresale y el racimo central
    local la = hash(bi, 3, 110) * math.pi * 2
    table.insert(cl, { cx + math.cos(la) * r * 0.62 * fm[1], cy + math.sin(la) * r * 0.42 * fm[2], r * 0.48 })
    table.insert(cl, { cx, cy - r * 0.15 * fm[2], r * 0.78 })
    b.clumps = cl
    local kinds = { "green", "green", "dark", "berries" }
    local kd = kinds[floor(hash(bi, 4, 110) * #kinds) + 1]
    local P = (kd == "dark") and FOL.pine or FOL.green
    clumpFoliage(arboles, b.clumps, treePalette(P, 40 + bi))
    -- flores o bayas: 2 a 4, sobre el lado iluminado, de 1 px con un brillo
    if kd == "berries" or hash(bi, 5, 110) < 0.5 then
      local fc = (kd == "berries") and {214,72,64} or ((hash(bi, 6, 110) < 0.5) and {236,226,170} or {222,140,188})
      local nf = 3 + floor(hash(bi, 7, 110) * 3)
      for k = 1, nf do
        local fx = floor(cx - r * 0.5 * fm[1] + hash(k, bi, 114) * r * 0.9 * fm[1] + 0.5)
        local fy = floor(cy - r * 0.4 * fm[2] + hash(k, bi, 115) * r * 0.6 * fm[2] + 0.5)
        if OWN[fy * W + fx] == curOwner and OWN[fy * W + fx + 1] == curOwner and OWN[(fy + 1) * W + fx] == curOwner then
          setc(arboles, fx, fy, shade(fc, 1.12)); setc(arboles, fx + 1, fy, fc)
          setc(arboles, fx, fy + 1, fc); setc(arboles, fx + 1, fy + 1, shade(fc, 0.7))
        end
      end
    end
    addBlock(floor(cx - r * 0.8), cy + r - 3 * S, floor(cx + r * 0.8), cy + r, r * 2, curOwner)
    curOwner = nil
  end })
end
for _, rk in ipairs(rocks) do table.insert(items, { y = rk[2] + rk[4], f = function()
  curOwner = { shape = "round", cx = rk[1] + rk[3] / 2, cy = rk[2] + rk[4] / 2, r = max(rk[3], rk[4]) / 2 + 1, base = rk[2] + rk[4] }
  drawRock(arboles, rk[1], rk[2], rk[3], rk[4])
  addBlock(rk[1], rk[2] + rk[4] - 2 * S, rk[1] + rk[3], rk[2] + rk[4], 5 * S, curOwner)
  curOwner = nil
end }) end
table.sort(items, function(a, b) return a.y < b.y end)
for _, it in ipairs(items) do it.f() end

---------------------------------------------------------------------------
-- Capa: Personaje (viajero con farol)
---------------------------------------------------------------------------
local pj = newImg()
OWNIMG[pj] = true
-- Protagonista: el primer cuadro (de frente) de la hoja personaje.png. Se
-- busca la primera figura de la hoja: columnas con píxeles en la primera fila.
local HERO_W, HERO_H = 9 * S, 13 * S
do
  local ok, sheet = pcall(function() return Image{ fromFile = out .. "/personaje.png" } end)
  if ok and sheet then
    local function opaque(x, y) return pc.rgbaA(sheet:getPixel(x, y)) > 40 end
    local x0, x1, y0, y1 = nil, nil, 1e9, -1
    local x = 0
    while x < sheet.width do
      local any = false
      for y = 0, math.min(sheet.height - 1, 50) do if opaque(x, y) then any = true; y0 = min(y0, y); y1 = max(y1, y) end end
      if any and not x0 then x0 = x end
      if not any and x0 then x1 = x - 1; break end
      x = x + 1
    end
    if x0 and x1 then
      HERO_W, HERO_H = x1 - x0 + 1, y1 - y0 + 1
      -- los pies quedan donde estaban los del viajero
      hero[2] = hero[2] + 13 * S - HERO_H
      curOwner = { shape = "round", cx = hero[1] + HERO_W / 2, cy = hero[2] + HERO_H / 2, r = HERO_H / 2, base = hero[2] + HERO_H }
      for yy = y0, y1 do for xx = x0, x1 do
        local p = sheet:getPixel(xx, yy)
        if pc.rgbaA(p) > 40 then set(pj, hero[1] + xx - x0, hero[2] + yy - y0, p) end
      end end
      addBlock(hero[1] + 4, hero[2] + HERO_H - 4, hero[1] + HERO_W - 4, hero[2] + HERO_H, 24, curOwner)
    end
  end
end
local heroOwn = curOwner
curOwner = nil

-- NPC_DRAW: la gente del pueblo. Cada uno tiene un oficio y está donde ese
-- oficio lo pone (ver el plano); aparece en una sola escena. Figura de 14x24
-- (la escala del protagonista): cambian pelo o sombrero de ala, ropa, delantal
-- y farol. n = { x, y (arriba a la izquierda; los pies en y + 23), H pelo,
-- C ropa, A delantal, hat, lantern, flip (mira al otro lado), rod (caña) }
do
  local BASE = {
    "....oooooo....",
    "...oHHhhHHo...",
    "..oHHhhHHHHo..",
    "..oHHHHHHHHo..",
    "..oHffffffHo..",
    "..oHfeffefHo..",
    "..oHffffffHo..",
    "...osffffso...",
    "....osssso....",
    "..ooCCCCCCoo..",
    ".occCCCCCCdCo.",
    "occCCAAAACCddo",
    "occCCAAAACCddo",
    "ofcCCAAAACCdfo",
    "offCCAAAACCffo",
    ".ooCCAAAACCoo.",
    "..oCCAAAACCo..",
    "..oCCAAAACCo..",
    "..oCCCCCCCCo..",
    "..oddddddddo..",
    "...oCdo.oCdo..",
    "...oCdo.oCdo..",
    "...oBbo.oBbo..",
    "...oooo.oooo..",
  }

  -- Sprites a mano de los NPC: npc_sprites.lua (común a todas las escenas)
  dofile(out .. "/npc_sprites.lua")
  dofile(out .. "/npc_idle.lua")
  local NPC_PAL = NPC_PAL
  for _, n in ipairs(NPCS or {}) do
    local x, y = n[1], n[2]
    local SP = n.spr and NPC_SPRITES[n.spr]
    if SP then
      -- sprite a mano: los pies quedan donde estaban los de la plantilla (y + 23)
      local rows, hh, ww = {}, #SP.rows, #SP.rows[1]
      for i, r in ipairs(SP.rows) do rows[i] = n.flip and r:reverse() or r end
      y = y + 24 - hh
      n[2] = y
      local pal = {}
      for k, v in pairs(NPC_PAL) do pal[k] = v end
      for k, v in pairs(SP.pal) do pal[k] = v end
      -- letras de dos caracteres no caben en la grilla: Z es el bigote canoso
      pal.Z = SP.pal.W2 or pal.W
      curOwner = { shape = "round", cx = x + ww / 2, cy = y + hh / 2, r = hh / 2, base = y + hh - 1 }
      n.own = curOwner
      n.feet = y + hh - 1
      n.fx = x + ww / 2 + (n.flip and -1 or 1) * (SP.fx or 0)
      addBlock(x + 3, y + hh - 4, x + ww - 4, y + hh - 1, 24, curOwner)
      sprite(pj, x, y, rows, pal)
      idleRegister("pj", pj, x, y, rows, n.spr, n.flip)
      -- trazos que no caben en la grilla: la caña y el sedal del pescador
      for _, ln in ipairs(SP.lines or {}) do
        local x0, y0, x1, y1 = ln[1], ln[2], ln[3], ln[4]
        if n.flip then x0, x1 = ww - 1 - x0, ww - 1 - x1 end
        local L = max(abs(x1 - x0), abs(y1 - y0))
        for k = 0, L do
          local t = k / max(L, 1)
          local qx, qy = floor(x + x0 + (x1 - x0) * t + 0.5), floor(y + y0 + (y1 - y0) * t + 0.5)
          local col = pal[ln[5]]
          if ln[6] then setc(pj, qx, qy, col, ln[6]) else setc(pj, qx, qy, col) end
          if ln[7] and t < ln[7] then setc(pj, qx, qy + 1, pal.c) end
        end
      end
      -- antialiasing de los trazos, después de todos (solo en píxeles vacíos):
      -- la caña y, debajo de su tramo grueso, su contorno
      for _, ln in ipairs(SP.lines or {}) do
        local x0, y0, x1, y1 = ln[1], ln[2], ln[3], ln[4]
        if n.flip then x0, x1 = ww - 1 - x0, ww - 1 - x1 end
        aaLine(pj, x + x0, y + y0, x + x1, y + y1, pal[ln[5]], ln[6])
        if ln[7] then aaLine(pj, x + x0, y + y0 + 1, x + x1, y + y1 + 1, pal.c, nil, ln[7]) end
      end
      if SP.lantern then
        local lx = n.flip and (x + ww - 1 - SP.lantern[1]) or (x + SP.lantern[1])
        local ly = y + SP.lantern[2]
        emit(lx - 1, ly - 1, lx + 1, ly + 1)
        n.lx, n.ly, n.lh = lx, ly, hh - SP.lantern[2]
      end
      curOwner = nil
      goto continue
    end
    do
    local rows = {}
    for i, r in ipairs(BASE) do rows[i] = r end
    if n.hat then
      rows[1] = "....oooooo...."; rows[2] = "...oHHhhHHo..."; rows[3] = ".ooHHhHHHHHoo."
      rows[4] = "oHHhHHHHHHHHHo"; rows[5] = ".oossssssssoo."
    end
    if not n.A then for i = 10, 19 do rows[i] = rows[i]:gsub("A", "C") end end
    if n.flip then for i, r in ipairs(rows) do rows[i] = r:reverse() end end
    curOwner = { shape = "round", cx = x + 7, cy = y + 12, r = 12, base = y + 23 }
    n.own = curOwner
    n.feet = y + 23
    addBlock(x + 3, y + 20, x + 10, y + 23, 24, curOwner)
    local F = n.F or {226,172,136}
    sprite(pj, x, y, rows, {
      o = {34,26,34}, H = n.H, h = shade(n.H, 1.3), f = F, s = shade(F, 0.78), e = {40,30,40},
      C = n.C, c = shade(n.C, 1.28), d = shade(n.C, 0.72), A = n.A or {220,214,200}, B = {92,62,46}, b = {132,94,66} })
    -- farol de mano: cuelga de la mano del lado de afuera
    if n.lantern then
      local lx = n.flip and (x - 4) or (x + 13)
      sprite(pj, lx, y + 13, { ".oo.", "o..o", "oooo", "oLWo", "oWLo", "oooo" },
        { o = {44,34,32}, L = {255,206,110}, W = {255,248,214} })
      emit(lx + 1, y + 16, lx + 2, y + 17)
      n.lx = lx + 1
    end
    if n.rod then
      local hx = n.flip and x or x + 13
      local dx, dy = n.rod[1] * S, n.rod[2] * S
      local L = max(abs(dx), abs(dy))
      for k = 1, L do
        local c = (k < L * 0.4) and WOOD.lo or WOOD.line
        setc(pj, hx + dx * k / L, y + 13 + dy * k / L, c)
        if k < L * 0.4 then setc(pj, hx + dx * k / L, y + 14 + dy * k / L, WOOD.out) end
      end
      for k = 1, (n.rod[3] or 6) * S do setc(pj, hx + dx, y + 13 + dy + k, {210,214,214}, 150) end
    end
    curOwner = nil
    end
    ::continue::
  end
end

---------------------------------------------------------------------------
-- Sombras de luna (luna arriba a la izquierda). Esta imagen es la máscara:
-- la capa Noche quita la luz de luna donde hay sombra, y la capa Sombras
-- (más abajo) deja solo un resto suave que se apaga dentro de la luz de un farol.
---------------------------------------------------------------------------
local sombras = newImg()
local SH = {8,14,30}
-- Sombra proyectada hacia abajo a la derecha: para cada píxel del suelo se busca
-- a qué distancia (en pasos diagonales) está lo que la proyecta; cuanto más
-- lejos, más clara. El largo cambia un poco a lo largo del borde (ruido lento),
-- así que el borde sigue la silueta pero no es una regla.
local function castShadow(mask, x0, y0, x1, y1, len, aMax, aStep, sx, sy, seed)
  for y = y0, y1 do for x = x0, x1 do
    if x >= 0 and y >= 0 and x < W and y < H and not mask[y * W + x] then
      local lim = len + (vnoise(x, y, 6 * S, seed) - 0.5) * 2.4 * S
      for s = 1, floor(lim + 0.5) do
        local qx, qy = floor(x - s * sx + 0.5), floor(y - s * sy + 0.5)
        if mask[qy * W + qx] then
          local a = aMax - (s - 1) * aStep
          local cur = pc.rgbaA(sombras:getPixel(x, y))
          if a > cur then setc(sombras, x, y, SH, a) end
          break
        end
      end
    end
  end end
end
-- casas: la silueta entera (techo festoneado, chimenea, pared y cimiento)
for _, h in ipairs(houses) do
  local mask = {}
  for idx in pairs(h.roofPix) do mask[idx] = true end
  for idx in pairs(h.extraWall) do mask[idx] = true end
  for y = h.wallTop, h.wallBot do for x = h.x, h.x + h.w - 1 do mask[y * W + x] = true end end
  if h.chimPix then
    for idx in pairs(h.chimPix) do mask[idx] = true end
  end
  castShadow(mask, h.x - 3 * S, h.y - 11 * S, h.x + h.w + 12 * S, h.wallBot + 9 * S, 6.5 * S, 128, 14 / S, 1, 1, 200 + h.seed)
end
-- copas y arbustos: cada racimo del follaje deja su propia mancha, aplastada
-- en el suelo y corrida a la derecha; juntas siguen el contorno de la copa
local function blobShadow(clumps, gx, gy, cx0, cy0, sq, aOut, aIn, seed)
  local pts = {}
  for _, cl in ipairs(clumps) do
    table.insert(pts, { gx + (cl[1] - cx0) * 0.95, gy + (cl[2] - cy0) * sq, cl[3] })
  end
  local bx0, by0, bx1, by1 = 1e9, 1e9, -1e9, -1e9
  for _, p in ipairs(pts) do
    bx0, bx1 = min(bx0, p[1] - p[3]), max(bx1, p[1] + p[3])
    by0, by1 = min(by0, p[2] - p[3] * sq), max(by1, p[2] + p[3] * sq)
  end
  for y = floor(by0) - 1, floor(by1) + 1 do for x = floor(bx0) - 1, floor(bx1) + 1 do
    local best = 1e9
    for _, p in ipairs(pts) do
      local dx, dy = (x + 0.5 - p[1]) / p[3], (y + 0.5 - p[2]) / (p[3] * sq)
      best = min(best, dx * dx + dy * dy)
    end
    local n = (vnoise(x, y, 4 * S, seed) - 0.5) * 0.25
    local a = (best < 0.5 + n) and aIn or ((best < 1 + n) and aOut or 0)
    if a > 0 and x >= 0 and y >= 0 and x < W and y < H and a > pc.rgbaA(sombras:getPixel(x, y)) then
      setc(sombras, x, y, SH, a)
    end
  end end
end
for ti, t in ipairs(trees) do
  local r = t[3] * 1.25
  local base = floor(t[2] + r + 2)
  -- la copa cae sobre el suelo delante del tronco, corrida a la derecha
  blobShadow(t.clumps, t[1] + 5 * S, base + S, t[1], t[2] - r * 0.25, 0.45, 70, 110, 210 + ti)
  -- el tronco deja una lengua hacia abajo a la derecha
  for k = 0, 4 * S do for q = 0, 1 do setc(sombras, t[1] + S + k, base + floor(k / 2) + q, SH, 110) end end
end
for bi, b in ipairs(bushes) do
  blobShadow(b.clumps, b[1] + 2 * S, b[2] + b[3] * 0.85, b[1], b[2], 0.4, 70, 100, 230 + bi)
end
for _, rk in ipairs(rocks) do
  local cx, by = rk[1] + rk[3] / 2 + 2 * S, rk[2] + rk[4]
  blobShadow({ { cx - rk[3] * 0.15, by, rk[3] * 0.5 }, { cx + rk[3] * 0.3, by + 0.5, rk[3] * 0.32 } },
    cx, by, cx, by, 0.35, 90, 110, 250 + rk[1])
end
for _, l in ipairs(lamps) do for k = 1, 9 * S do for q = 0, 1 do setc(sombras, l[1] + k, l[2] + floor(k / 2) + q - 1, SH, 110) end end end
for x = BRIDGE.x0 + 8, BRIDGE.x1 + 4 do for k = 1, 8 do
  if inWater(x, BRIDGE.y1 + k) then setc(sombras, x, BRIDGE.y1 + k, SH, 150 - k * 12) end
end end

---------------------------------------------------------------------------
-- Animación: 16 frames en loop
---------------------------------------------------------------------------
local NF, FRAME_MS = 16, 100
local TAU = math.pi * 2
-- Parpadeo de llama: vale 1 en promedio y oscila según fl (cuánto) y ph (desfase)
local function flicker(f, fl, ph)
  local t = f / NF
  return 1 + fl * (0.6 * math.sin(TAU * 2 * t + ph) + 0.4 * math.sin(TAU * 5 * t + ph * 2.3))
end

---------------------------------------------------------------------------
-- Fuentes de luz. Por posición: x, y (centro del charco, en el suelo), radio,
-- intensidad, color, parpadeo, fase, casa si va montada en una pared, altura,
-- y en el suelo de donde sale el rayo. Con nombre: own (objeto propio, que no
-- tapa su propia luz), ground (ilumina suelo y objetos, no la pared), ys
-- (aplastamiento vertical del charco), p (caída de la cola), core (radio y
-- peso del núcleo claro al pie), spill (aporte aditivo del color de la luz,
-- para que sobre el pasto se lea el mismo tono que en el vidrio).
-- Halos: { x, y, radio, intensidad, parpadeo, fase, y en el suelo, color }
---------------------------------------------------------------------------
local LAMPC = {172, 202, 244}     -- blanco frío del vidrio, corrido al cian para el suelo
local LSPILL = {12, 24, 56}       -- aporte frío aditivo dentro del charco
local WINC  = {255, 150, 112}     -- velas: ámbar apagado sobre el pasto
local WSPILL = {22, 8, 0}
local lights, glows = {}, {}
for i, l in ipairs(lamps) do
  local ph = i * 1.37
  -- el charco se centra en el pie del poste: la luz cae desde la cabeza
  table.insert(lights, { l[1], l[2], 40 * S, 1.5, LAMPC, 0.12, ph, nil, 17 * S, l[2], own = lampOwn[i],
    p = 2.0, core = { 9 * S, 0.6 }, spill = LSPILL, cast = true, ws = 11 * S })
  table.insert(glows, { l[1] + (lampLean[i] or 0), l[2] - 43, 26, 1.0, 0.22, ph, l[2], {46, 54, 76} })
end
for hi, h in ipairs(houses) do
  for wi, w in ipairs(h.lights or {}) do
    local ph = hi * 2.1 + wi * 0.9
    -- la pared alrededor de la ventana
    table.insert(lights, { w[1], w[2], 7 * S, 0.9, {255,220,160}, 0.0, ph, hi, 10 * S, h.wallBot + 1, ws = 11 * S })
    -- el suelo de enfrente
    -- un lóbulo por ventana, más claro frente al vidrio que en la línea de la pared
    -- abanico: angosto (del ancho del vidrio) contra la pared y más abierto
    -- lejos de ella; el borde ondula para que no se lea como una caja
    table.insert(lights, { w[1], h.wallBot + 6 * S, 15 * S, 0.7, WINC, 0.05, ph, hi, 10 * S, h.wallBot + 1, ground = true,
      xs = 1.3, ys = 1.2, p = 1.6, spill = WSPILL, fan = { 0.6, h.wallBot + 1, 10 * S }, wa = 0.4, ws = 6 * S })
    table.insert(glows, { w[1], w[2], 9 * S, 0.6, 0.08, ph, h.wallBot, {62, 42, 18} })
  end
  if h.lanternPos then
    local ph = hi * 3.3
    table.insert(lights, { h.lanternPos[1], h.wallBot + 2 * S, 20 * S, 0.8, {255,172,124}, 0.16, ph, hi, 12 * S, h.wallBot + 1,
      p = 1.6, spill = WSPILL, ws = 11 * S })
    table.insert(glows, { h.lanternPos[1], h.lanternPos[2], 7 * S, 0.8, 0.25, ph, h.wallBot, {70, 50, 24} })
  end
end
-- farol de mano: charco redondo y cálido que también tiñe la piedra gris y el
-- pasto; el viajero no tapa su propia luz (su sombra se dibuja aparte, abajo)
-- charco casi redondo (el farol cuelga bajo: poca perspectiva) y de borde
-- ondulado, para que sobre los adoquines no deje una franja recta
for ni, n in ipairs(NPCS or {}) do if n.lantern then
  table.insert(lights, { n.lx, n.feet - 1, 24 * S, 1.0, {255,196,132}, 0.12, 1.3 + ni, nil, n.lh or 12, n.feet,
    own = n.own, p = 1.75, core = { 6 * S, 0.25 }, spill = {26, 12, 0}, cast = true, ys = 1.08, wa = 0.36, ws = 6 * S })
  table.insert(glows, { n.lx, n.ly or (n[2] + 16), 6 * S, 0.8, 0.2, 1.3 + ni, n.feet, {70, 48, 22} })
end end

---------------------------------------------------------------------------
-- Profundidad de la luz
-- Cada píxel es suelo, pared frontal (mira al sur), vertiente delantera del
-- techo (sur) o vertiente trasera (norte). Cada casa ocupa en el suelo el
-- rectángulo que queda bajo su techo; la luz que lo cruza se corta.
---------------------------------------------------------------------------
local WALL, ROOF_FRONT, ROOF_BACK = 1, 2, 3
local SURF = {}
local FOOT = {}
for hi, h in ipairs(houses) do
  local ridge = h.y + floor(h.roofH * 0.26) + 1
  -- pared (con la viga y las piedras del cimiento que asoman)
  for y = h.wallTop, h.wallBot do
    for x = h.x, h.x + h.w - 1 do
      if x >= 0 and x < W and y >= 0 and y < H then SURF[y * W + x] = hi * 10 + WALL end
    end
  end
  for idx in pairs(h.extraWall) do SURF[idx] = hi * 10 + WALL end
  -- techo: su silueta real (bordes mordidos y tejas que cuelgan sobre la pared)
  for idx in pairs(h.roofPix) do
    local y = idx // W
    SURF[idx] = hi * 10 + ((y > ridge) and ROOF_FRONT or ROOF_BACK)
  end
  -- chimenea: el cuerpo mira al sur (como la vertiente delantera), la tapa al cielo
  for idx, kind in pairs(h.chimPix or {}) do
    SURF[idx] = hi * 10 + ((kind == 2) and ROOF_BACK or ROOF_FRONT)
  end
  FOOT[hi] = { h.x, h.y + h.wallH, h.x + h.w - 1, h.wallBot }
end

-- Tramo [t0, t1] en que el segmento cruza el rectángulo r, o nil (Liang-Barsky)
local function segHits(x0, y0, x1, y1, r)
  local dx, dy = x1 - x0, y1 - y0
  local t0, t1 = 0, 1
  local P = { -dx, dx, -dy, dy }
  local Q = { x0 - r[1], r[3] - x0, y0 - r[2], r[4] - y0 }
  for i = 1, 4 do
    if P[i] == 0 then
      if Q[i] < 0 then return nil end
    else
      local t = Q[i] / P[i]
      if P[i] < 0 then
        if t > t1 then return nil elseif t > t0 then t0 = t end
      else
        if t < t0 then return nil elseif t < t1 then t1 = t end
      end
    end
  end
  return t0, t1
end

-- ¿Algo tapa el rayo que va de la luz (lx, ly, altura hl) al punto (px, py, altura ht)?
-- Las casas son más altas que cualquier luz; los objetos tapan si el rayo pasa
-- entre su altura baja (lo, 0 si no tiene: copas de árbol) y su altura alta.
-- Devuelve true si lo tapa del todo, o la fracción que pasa si solo lo cruza
-- algo que deja pasar luz (cercas), o false.
local function blocked(lx, ly, hl, px, py, ht, skipHouse, skipObj, skipObj2)
  local pass = 1
  for hi, r in ipairs(FOOT) do
    if hi ~= skipHouse and segHits(lx, ly, px, py, r) then return true end
  end
  for _, bk in ipairs(BLOCK) do
    if bk.o ~= skipObj and (skipObj2 == nil or bk.o ~= skipObj2) then
      local t0, t1 = segHits(lx, ly, px, py, bk)
      if t0 then
        if ht == 0 and not bk.lo then
          -- Sombra en el suelo de un objeto apoyado: su largo sale de la
          -- altura del objeto y de la luz, con un mínimo para que se lea por
          -- detrás del propio sprite (la vista 3/4 tapa la parte más corta).
          local len = sqrt((px - lx) ^ 2 + (py - ly) ^ 2)
          local ls = min(22 * S, max(bk.hb * 1.3, t0 * len * bk.hb / max(hl - bk.hb, 2)))
          if (1 - t1) * len <= ls then
            if not bk.leak then return true end
            pass = min(pass, bk.leak)
          end
        else
          local ha, hb = hl + (ht - hl) * t0, hl + (ht - hl) * t1
          if min(ha, hb) < bk.hb and max(ha, hb) > (bk.lo or -1) then
            if not bk.leak then return true end
            pass = min(pass, bk.leak)
          end
        end
      end
    end
  end
  return pass < 1 and pass or false
end

-- Punto del suelo que representa al píxel (techos y objetos se miden desde su base)
local function groundPos(x, y)
  local o = OWN[y * W + x]
  if o then return x, o.base end
  local s = SURF[y * W + x]
  if s and s % 10 ~= WALL then return x, y + houses[s // 10].wallH end
  return x, y
end

-- Profundidad (y en el suelo) de lo que se ve en el píxel; nil si es suelo
local function depthAt(x, y)
  if x < 0 or y < 0 or x >= W or y >= H then return nil end
  local o = OWN[y * W + x]
  if o then return o.base end
  local s = SURF[y * W + x]
  if s then return houses[s // 10].wallBot end
  return nil
end

-- Sombra del viajero por su propio farol (lo lleva en la mano derecha): una
-- cuña que sale de los pies hacia la izquierda, se abre y se desvanece. El
-- valor es la fracción de luz que pasa: oscura y angosta junto a los pies,
-- más ancha y clara hacia la punta, con contornos redondeados.
local HSHD = {}

-- Cuánto de la luz L llega al píxel: 0 si está tapado o si la superficie mira
-- hacia el otro lado.
local function reach(L, x, y)
  local mount, hl, gy, own = L[8], L[9], L[10], L.own
  local idx = y * W + x
  if own == heroOwn and HSHD[idx] then return HSHD[idx] end
  local o = OWN[idx]
  if o then
    if o == own then return 0.5 end
    if mount and o.base <= houses[mount].wallBot then return 0 end
    local ht = clamp(o.base - y, 0, 60 * S)
    if blocked(L[1], gy, hl, x, o.base, ht, nil, o, own) then return 0 end
    local lx, ly = L[1] - (o.cx or x), (gy - o.base) * 1.25
    local ln = sqrt(lx * lx + ly * ly)
    if ln < 1 then return 1 end
    -- Cara superior: la ilumina una luz más alta que el objeto
    local top = (hl > ht + 4 * S) and 0.35 or 0
    if o.shape == "flat" then
      return max(clamp(0.1 + 0.9 * ly / ln, 0, 1), top)
    end
    local nx, ny = clamp((x - o.cx) / o.r, -1, 1), clamp((y - o.cy) / o.r, -1, 1)
    local k = clamp(0.15 + 0.85 * (nx * lx + ny * ly) / ln, 0, 1)
    if ny < 0 then k = max(k, top) end
    return k
  end
  local s = SURF[idx]
  if not s then
    if mount and y <= houses[mount].wallBot then return 0 end
    local b = blocked(L[1], gy, hl, x, y, 0, mount, nil, own)
    return (b == true and 0) or b or 1
  end
  if L.ground then return 0 end
  local hi, kind = s // 10, s % 10
  local h = houses[hi]
  if kind == WALL then
    if mount then return (mount == hi) and 1 or 0 end
    if gy <= h.wallBot then return 0 end
    return blocked(L[1], gy, hl, x, h.wallBot + 1, h.wallBot - y, hi, nil, own) and 0 or 1
  end
  if mount then return 0 end
  if kind == ROOF_FRONT then
    if gy <= h.wallBot then return 0 end
    return blocked(L[1], gy, hl, x, h.wallBot + 1, h.wallH, hi, nil, own) and 0 or 0.45
  end
  if gy >= h.y + h.wallH then return 0 end
  return blocked(L[1], gy, hl, x, h.y + h.wallH - 1, h.wallH, hi, nil, own) and 0 or 0.45
end

-- La oclusión no cambia entre frames: se calcula una vez por luz y píxel.
-- Lo mismo el borde ondulado de cada charco (para que no sea un círculo perfecto).
local REACH, WOB = {}, {}
for li = 1, #lights do REACH[li] = {}; WOB[li] = {} end
local function reachCached(li, x, y)
  local idx = y * W + x
  local v = REACH[li][idx]
  if v == nil then v = reach(lights[li], x, y); REACH[li][idx] = v end
  return v
end
-- wa: cuánto ondula el borde (0.2 por defecto); ws: escala de la onda
local function wobble(li, x, y)
  local idx = y * W + x
  local v = WOB[li][idx]
  if v == nil then
    local L = lights[li]
    local wa = L.wa or 0.2
    v = 1 - wa / 2 + wa * vnoise(x, y * 1.25, L.ws or 11 * S, 40 + li)
    WOB[li][idx] = v
  end
  return v
end

-- Luz de los faroles y ventanas que llega al píxel, sin bandas: devuelve la
-- intensidad total y el color promedio (ponderado) de las luces que lo tocan.
local function lightField(live, x, y)
  local gx, gy = groundPos(x, y)
  local A, ar, ag, ab = 0, 0, 0, 0
  local sr, sg, sb = 0, 0, 0
  local idx = y * W + x
  local isGround = not OWN[idx] and not SURF[idx]
  local shadow = 0   -- luz de farol que un objeto le quita a este punto del suelo
  for li, L in ipairs(live) do
    local xs = L.xs
    if L.fan then xs = xs * (1 + L.fan[1] * clamp(1 - (gy - L.fan[2]) / L.fan[3], 0, 1)) end
    local dx, dy = (gx - L[1]) * xs, (gy - L[2]) * L.ys
    local d2 = dx * dx + dy * dy
    local R = L[3] * (1 + L.wa / 2)
    if d2 < R * R then
      local Rw = L[3] * wobble(li, x, y)
      if d2 < Rw * Rw then
        local r0 = reachCached(li, x, y)
        if r0 < 1 and L.cast and isGround then
          local d = sqrt(d2)
          local kr = L[4] * (1 - d / Rw) ^ L.p
          if L.core then
            local fc = 1 - d / (L.core[1] * wobble(li, x, y))
            if fc > 0 then kr = kr + L.core[2] * L.k * fc end
          end
          shadow = shadow + kr * (1 - r0)
        end
        if r0 > 0 then
          local d = sqrt(d2)
          local f = 1 - d / Rw
          local k = L[4] * f ^ L.p
          if L.core then
            local fc = 1 - d / (L.core[1] * wobble(li, x, y))
            if fc > 0 then k = k + L.core[2] * L.k * fc end
          end
          k = k * r0
          A = A + k
          ar, ag, ab = ar + L[5][1] * k, ag + L[5][2] * k, ab + L[5][3] * k
          if L.spill then sr, sg, sb = sr + L.spill[1] * k, sg + L.spill[2] * k, sb + L.spill[3] * k end
        end
      end
    end
  end
  return A, ar, ag, ab, sr, sg, sb, shadow
end
local function liveLights(f)
  local live = {}
  for _, L in ipairs(lights) do
    local k = (f and flicker(f, L[6], L[7])) or 1
    table.insert(live, { L[1], L[2], L[3] * (1 + (k - 1) * 0.5), L[4] * k, L[5], ys = L.ys or 1.25,
      p = L.p or 1.4, xs = L.xs or 1, core = L.core, cast = L.cast, k = k, spill = L.spill,
      fan = L.fan, wa = L.wa or 0.2 })
  end
  return live
end

-- Bandas: se cuantiza la suma de todas las luces, no cada una. Los primeros
-- escalones son chicos para que el borde del charco se desvanezca.
local BANDS = { 0.07, 0.14, 0.23, 0.34, 0.47, 0.61, 0.75, 0.88 }
local function band(A)
  local q = 0
  for i = 1, #BANDS do if A >= BANDS[i] then q = BANDS[i] else break end end
  return q
end

-- Luz de farol que llegaría al suelo si ningún objeto la tapara (solo las
-- casas la cortan). Donde es fuerte, la sombra de luna se borra: cerca de un
-- farol la única sombra que queda es la que proyecta el farol mismo.
local function houseBlocked(lx, ly, px, py, skip)
  for hi, r in ipairs(FOOT) do
    if hi ~= skip and segHits(lx, ly, px, py, r) then return true end
  end
  return false
end
local MFADE = {}   -- 1: sombra de luna entera, 0: borrada por un farol
do
  local live = liveLights(nil)
  for y = 0, H - 1 do
    for x = 0, W - 1 do
      local idx = y * W + x
      if pc.rgbaA(sombras:getPixel(x, y)) > 0 and not SURF[idx] then
        local P = 0
        for li, L0 in ipairs(lights) do
          local L = live[li]
          local dx, dy = (x - L[1]) * L.xs, (y - L[2]) * L.ys
          local d = sqrt(dx * dx + dy * dy)
          if d < L[3] then
            local r0
            if L.cast then r0 = houseBlocked(L0[1], L0[10], x, y) and 0 or 1
            else r0 = reachCached(li, x, y) end
            if r0 > 0 then
              local k = L[4] * (1 - d / L[3]) ^ L.p
              if L.core then
                local fc = 1 - d / L.core[1]
                if fc > 0 then k = k + L.core[2] * fc end
              end
              P = P + k * r0
            end
          end
        end
        MFADE[idx] = 1 - clamp((P - 0.14) / 0.36, 0, 1)
      end
    end
  end
end

-- Luz de luna (fría, desde arriba a la izquierda): más en lo que mira al cielo
-- (techos, copas), poca en las paredes que miran al sur, nada en sus sombras.
local MOON = {}
for y = 0, H - 1 do
  for x = 0, W - 1 do
    local idx = y * W + x
    local o, s = OWN[idx], SURF[idx]
    local k
    if o then
      if o.shape == "round" then
        local nx, ny = clamp((x + 0.5 - o.cx) / o.r, -1, 1), clamp((y + 0.5 - o.cy) / o.r, -1, 1)
        -- tres escalones: borde arriba a la izquierda, cuerpo, lado en sombra
        local t = 0.45 - 0.6 * (0.6 * nx + 0.8 * ny)
        -- las copas verdes llevan el borde de luna un poco más ancho y claro;
        -- la copa ocre es clara de por sí: borde angosto y suave, al nivel
        -- del brillo de luna de los techos, sin leerse como luz de farol
        local rim = o.autumn and 0.6 or (o.tree and 0.52 or 0.62)
        local kr = o.autumn and 1.2 or (o.tree and 1.5 or 1.0)
        k = (t > rim) and kr or ((t > 0.2) and (o.autumn and 0.38 or 0.5) or 0.15)
      elseif o.trunk then
        k = 0.1
      else
        k = 0.5
      end
    elseif s then
      local kind = s % 10
      k = (kind == ROOF_BACK) and 1.75 or ((kind == ROOF_FRONT) and 0.65 or 0.1)
    else
      k = 0.22 * (1 - clamp(pc.rgbaA(sombras:getPixel(x, y)) / 110, 0, 1) * (MFADE[idx] or 1))
    end
    MOON[idx] = k
  end
end

---------------------------------------------------------------------------
-- Capa: Sombras (resto suave de la sombra de luna; se apaga bajo los faroles)
---------------------------------------------------------------------------
local sombrasCapa = newImg()
for y = 0, H - 1 do
  for x = 0, W - 1 do
    local a = pc.rgbaA(sombras:getPixel(x, y))
    if a > 0 then
      local k = 0.6 * (MFADE[y * W + x] or 1)
      if a * k >= 8 then setc(sombrasCapa, x, y, SH, a * k) end
    end
  end
end
-- Sombra de contacto de los personajes: una mancha corta y redondeada bajo
-- los pies (no la borra su farol: es el pie apoyado, no una sombra proyectada)
local function contactShadow(cx, fy, hw)
  for _, r in ipairs({ { -1, hw - 2, 100 }, { 0, hw, 150 }, { 1, hw - 1, 130 }, { 2, hw - 3, 80 } }) do
    for x = floor(cx - r[2]), floor(cx + r[2]) do
      local y = fy + r[1]
      local idx = y * W + x
      if not OWN[idx] or r[1] > 0 then
        local a = r[3]
        if x == floor(cx - r[2]) or x == floor(cx + r[2]) then a = a * 0.6 end
        setc(sombrasCapa, x, y, SH, a)
      end
    end
  end
end
contactShadow(hero[1] + HERO_W / 2, hero[2] + HERO_H - 1, 7)
for _, n in ipairs(NPCS or {}) do contactShadow(n.fx or (n[1] + 7), n.feet, 6) end

---------------------------------------------------------------------------
-- Capa animada: NPC en espera (respiración y farol, por cambio de color; ver
-- npc_idle.lua). Va sobre Personaje; en HD, sobre la base escalada.
---------------------------------------------------------------------------
ANIM_LAYERS = ANIM_LAYERS or {}
IDLE_W, IDLE_H = W, H
IDLE_LAYERS.pj = { below = { suelo, agua, sombrasCapa, edif, props, arboles }, above = {} }
IDLE_LAYERS.props = { below = { suelo, agua, sombrasCapa, edif }, above = { arboles, pj } }
table.insert(ANIM_LAYERS, { "NPC espera", idleBuild, true, idleBuildHD })
if app.params["idledump"] then idleDump() end

---------------------------------------------------------------------------
-- Capa: Noche (mapa de luz, Multiplicar) — una por frame
---------------------------------------------------------------------------
local ambient = {62, 77, 112}
local MOONC = {50, 60, 92}
local SPILL = {}   -- aporte aditivo de cada frame, lo suma la capa Brillo
local function buildNoche(f)
  local img = newImg()
  local live = liveLights(f)
  local spill = {}
  SPILL[f] = spill
  for y = 0, H - 1 do
    for x = 0, W - 1 do
      local idx = y * W + x
      local ex, ey = (x - W / 2) / (W / 2), (y - H / 2) / (H / 2)
      local v = 1 - 0.4 * clamp(ex * ex * 0.55 + ey * ey * 0.75, 0, 1)
      local m = MOON[idx]
      local c = { (ambient[1] + MOONC[1] * m) * v, (ambient[2] + MOONC[2] * m) * v, (ambient[3] + MOONC[3] * m) * v }
      local A, ar, ag, ab, sr, sg, sb, shd = lightField(live, x, y)
      -- sombra proyectada por un objeto dentro del charco: un escalón más
      -- oscuro que la noche alrededor, para que se lea contra el pasto
      if shd >= 0.5 then c = shade(c, 0.66) elseif shd >= 0.16 then c = shade(c, 0.8) end
      if A > 0 then
        local a = band(A)
        if a > 0 then
          c = { c[1] * (1 - a) + ar / A * a, c[2] * (1 - a) + ag / A * a, c[3] * (1 - a) + ab / A * a }
          if sr + sg + sb > 0 and not EMIT[idx] then
            local q = a / A
            spill[idx] = { sr * q, sg * q, sb * q }
          end
        end
      end
      if EMIT[idx] then c = {255, 255, 255} end
      set(img, x, y, C(c))
    end
  end
  return img
end

---------------------------------------------------------------------------
-- Capa: Niebla (estática)
---------------------------------------------------------------------------
local niebla = newImg()
for y = 0, H - 1 do
  for x = 0, W - 1 do
    local f = vnoise(x, y * 2.6, 54 * S, 21) * vnoise(x + 300 * S, y, 80 * S, 22)
    local lvl = clamp(floor(f * 4 - 0.4), 0, 2)
    if lvl > 0 then set(niebla, x, y, C({120,150,170}, lvl * 10)) end
  end
end

---------------------------------------------------------------------------
-- Capa: Brillo (halos, Suma) — una por frame
-- Cada halo se desvanece en 4 pasos, con el color de su luz.
---------------------------------------------------------------------------
local GLOWW = { 0.05, 0.16, 0.4, 1.0 }
local function buildBrillo(f)
  local img = newImg()
  local gl = {}
  for _, g in ipairs(glows) do
    local k = flicker(f, g[5], g[6])
    table.insert(gl, { g[1], g[2], g[3] * (1 + (k - 1) * 0.6), g[4] * k, g[7], g[8] })
  end
  local spill = SPILL[f] or {}
  for y = 0, H - 1 do
    for x = 0, W - 1 do
      local sr, sg, sb = 0, 0, 0
      local sp = spill[y * W + x]
      if sp then sr, sg, sb = sp[1], sp[2], sp[3] end
      local dep = depthAt(x, y)
      for _, g in ipairs(gl) do
        if not (dep and dep > g[5]) then
          local dx, dy = x - g[1], y - g[2]
          local d2 = dx * dx + dy * dy
          if d2 < g[3] * g[3] then
            local w = GLOWW[min(4, floor((1 - sqrt(d2) / g[3]) * 4) + 1)] * g[4]
            sr, sg, sb = sr + g[6][1] * w, sg + g[6][2] * w, sb + g[6][3] * w
          end
        end
      end
      if sr + sg + sb > 0 then set(img, x, y, C({ sr, sg, sb })) end
    end
  end
  -- Reflejo del farol en el agua: las rayas ondulan
  for _, rf in ipairs(REFL) do for k = 0, 3 do
    local sway = floor(1.5 * math.sin(TAU * (f / NF) * 2 + k * 1.2) + 0.5)
    rect(img, rf[1] + (sway - k) * S, rf[2] + k * 2 * S, rf[1] + (4 - k + sway) * S, rf[2] + k * 2 * S, C({44, 50, 66}))
  end end
  return img
end

---------------------------------------------------------------------------
-- Capa: Luciérnagas — vuelan en órbitas cortas y titilan
---------------------------------------------------------------------------
math.randomseed(21)
local flies = {}
for i = 1, 22 * S do
  local t = trees[(i % #trees) + 1]
  table.insert(flies, {
    x = t[1] + math.random(-t[3] - 8 * S, t[3] + 8 * S),
    y = t[2] + math.random(-t[3], t[3] + 10 * S),
    ax = math.random(2, 5) * S, ay = math.random(1, 3) * S,
    fx = math.random(1, 2), fy = math.random(1, 3),
    blink = math.random(1, 3), ph = math.random() * TAU,
    base = floor(t[2] + t[3] * 1.25 + 2 * S) + math.random(-4, 6) * S,
  })
end
local function buildLuci(f)
  local img = newImg()
  local t = f / NF
  for _, p in ipairs(flies) do
    local x = p.x + floor(p.ax * math.cos(TAU * p.fx * t + p.ph) + 0.5)
    local y = p.y + floor(p.ay * math.sin(TAU * p.fy * t + p.ph * 1.7) + 0.5)
    local b = 0.5 + 0.5 * math.sin(TAU * p.blink * t + p.ph)
    local function put(px, py, c)
      local dep = depthAt(px, py)
      if not (dep and dep > p.base) then set(img, px, py, c) end
    end
    if b > 0.7 then
      put(x, y, C({236,255,160}))
      local halo = C({150,200,90}, 120)
      put(x - 1, y, halo); put(x + 1, y, halo); put(x, y - 1, halo); put(x, y + 1, halo)
    elseif b > 0.3 then
      put(x, y, C({170,210,110}, 200))
    end
  end
  return img
end

---------------------------------------------------------------------------
-- Armar el sprite: capas y frames
---------------------------------------------------------------------------
local spr = Sprite(W, H, ColorMode.RGB)
local default = spr.layers[1]
for _ = 2, NF do spr:newEmptyFrame() end
for i = 1, NF do spr.frames[i].duration = FRAME_MS / 1000 end

local function newLayer(name, blend)
  local layer = spr:newLayer()
  layer.name = name
  if blend then layer.blendMode = blend end
  return layer
end
local function commitStatic(name, img, blend)
  local layer = newLayer(name, blend)
  for f = 1, NF do spr:newCel(layer, f, img, Point(0, 0)) end
end
local function commitAnim(name, build, blend)
  local layer = newLayer(name, blend)
  for f = 1, NF do spr:newCel(layer, f, build(f - 1), Point(0, 0)) end
end

commitStatic("Suelo", suelo)
commitStatic("Agua", agua)
commitStatic("Sombras", sombrasCapa)
commitStatic("Edificios", edif)
commitStatic("Props", props)
for _, a in ipairs(ANIM_LAYERS) do if not a[3] then commitAnim(a[1], a[2]) end end
commitStatic("Arboles", arboles)
commitStatic("Personaje", pj)
for _, a in ipairs(ANIM_LAYERS) do if a[3] then commitAnim(a[1], a[2]) end end
commitAnim("Noche (luz)", buildNoche, BlendMode.MULTIPLY)
commitStatic("Niebla", niebla)
commitAnim("Brillo", buildBrillo, BlendMode.ADDITION)
commitAnim("Luciernagas", buildLuci)
spr:deleteLayer(default)

spr:saveAs(out .. "/" .. SCENE .. ".aseprite")
