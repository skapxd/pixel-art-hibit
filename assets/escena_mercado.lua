-- Plaza de mercado de noche, al norte del pueblo (empalma con su camino norte).
-- Misma técnica y sistema de luz que pueblo_noche.lua.
-- Técnica: tejas y ladrillos grandes con luz arriba-izquierda, contornos del color
-- del objeto, follaje en racimos, bordes de pasto orgánicos. Luz nocturna animada.
-- Uso: aseprite -b --script-param out=<carpeta> --script mercado_noche.lua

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

-- Esta escena queda al norte del pueblo: su fila y equivale a y - 180 en el
-- pueblo. El ruido se calcula en coordenadas globales, así el pasto y los
-- bordes del camino siguen sin corte al cruzar de una escena a la otra.
local OY = -180 * SCALE
local vnoiseRaw = vnoise
vnoise = function(x, y, sc, s) return vnoiseRaw(x, y + OY, sc, s) end
-- ruido en coordenadas globales de escala 1 (las formas de caminos se calculan ahí)
vn1 = function(x, y, sc, s) return vnoiseRaw(x, y + OY / SCALE, sc, s) end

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
  -- taberna (piedra, pizarra) y almacén (madera, tejas ocre)
  { x = 14, y = 2, w = 86, roofH = 32, wallH = 26, door = 38, windows = {6, 18, 58, 70}, chimney = 62,
    lantern = true, roofC = {128,120,136}, wallType = "stone", awning = true },
  { x = 212, y = 8, w = 76, roofH = 30, wallH = 22, door = 32, windows = {6, 18, 50, 62}, chimney = 16,
    lantern = true, roofC = {184,134,80}, wallType = "wood" },
}
for i, h in ipairs(houses) do
  for _, k in ipairs({ "x", "y", "w", "roofH", "wallH", "door", "chimney" }) do if h[k] then h[k] = h[k] * S end end
  if h.windows then for j = 1, #h.windows do h.windows[j] = h.windows[j] * S end end
  h.seed = 60 + i
  h.wallTop = h.y + h.roofH
  h.wallBot = h.wallTop + h.wallH - 1
  h.doorX = h.x + h.door
end

local lamps = { {40, 132}, {280, 128}, {180, 168}, {130, 126}, {104, 72} }
local trees = {
  -- x, y, tamaño, especie, forma (ancho, alto, inclinado a la izquierda/derecha)
  {16, 80, 10, "green", "izq"}, {304, 74, 10, "autumn", "ancho"}, {306, 14, 9, "pine"},
  {22, 152, 12, "green", "ancho"}, {58, 168, 9, "pine"}, {292, 152, 12, "autumn", "alto"},
  {262, 170, 9, "green", "der"}, {118, 18, 9, "pine"}, {192, 26, 8, "green", "alto"},
}
local bushes = { {40, 100, 5}, {286, 94, 6}, {124, 166, 5}, {208, 172, 6}, {6, 132, 5}, {314, 138, 5}, {204, 60, 5} }
local rocks = { {30, 124, 6, 4}, {134, 172, 5, 4}, {300, 108, 7, 5} }
local well = {160, 84}          -- fuente: centro de la taza (arriba del cuerpo)
local pond = {-200, -200, 1, 1} -- sin estanque en esta escena
local hero = {-60, -60}   -- el personaje es uno solo en todo el mapa: vive en el barrio sur (B3)
-- NPC: el tabernero sale a la puerta de la taberna; una clienta compra
-- fruta en el último puesto abierto
NPCS = {
  { 70, 47, spr = "tabernero", flip = true },   -- tabernero: a la puerta, mirando a la plaza
  { 66, 103, spr = "clienta" },                 -- clienta: de espaldas, mirando la fruta
}
local SCENE = "mercado_noche"
local REFL = {}
dofile(out .. "/npc_sprites.lua")   -- los vendedores de los puestos son sprites a mano
dofile(out .. "/npc_idle.lua")
-- puestos: x, ancho, y del frente (en el suelo), color de la tela, mercadería
local stalls = {
  { x = 56, w = 38, base = 106, colA = {184,62,56}, goods = {"apple", "pumpkin", "apple"}, merchant = "frutera", mdx = -6, lantern = "right", skirt = true },
  { x = 226, w = 38, base = 104, colA = {62,122,90}, goods = {"bread", "cheese", "bread"}, merchant = "panadero", lantern = "left" },
  { x = 82, w = 36, base = 150, colA = {66,98,166}, goods = {"cloth", "pot", "pot"}, merchant = "tejedora", flipM = true, lantern = "right" },
  { x = 202, w = 36, base = 150, colA = {204,152,60}, goods = {"fish", "veg", "fish"}, merchant = "pescadero", lantern = "left", skirt = true },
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
local PCX, PCY, PRX, PRY = well[1], well[2] + 5 * S, 16 * S, 8 * S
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
for y = 46 * S, 136 * S do for x = 100 * S, 220 * S do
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
local function inPlazaRaw(x, y)
  x, y = x / S, y / S
  local vnoise = vn1
  -- explanada del mercado: un óvalo ancho deformado por ondas lentas
  local dx, dy = (x + 0.5 - 160) / 112, (y + 0.5 - 104) / 46
  local a = math.atan(dy, dx)
  local r = 1 + 0.07 * math.sin(3 * a + 0.7) + 0.05 * math.sin(5 * a + 2.1) + (vnoise(x, y, 14, 15) - 0.5) * 0.12
  return dx * dx + dy * dy <= r * r
end
-- Caminos de tierra: el eje serpentea apenas, el ancho cambia en tramos (se
-- angosta donde se pisa menos) y se abre en los cruces y en las entradas.
-- Cerca de la plaza el camino este-oeste queda centrado en y=114 (las lenguas
-- de empedrado entran por su eje).
local function bump(v, c, s) local t = (v - c) / s; return math.exp(-t * t) end
local function inRoadRaw(x, y)
  x, y = x / S, y / S
  local vnoise = vn1
  local OY = OY / S
  -- camino sur: es el camino norte del pueblo (mismas fórmulas, en
  -- coordenadas globales), así el borde empalma sin corte en y = 179
  if y > 108 then
    local yv = y + OY
    local nx = 158 + 2.2 * math.sin(yv / 17 + 0.4) * (1 - bump(yv, 108, 14))
    local nw = 7.2 + (vnoise(0, y, 26, 20) - 0.5) * 3 - 1.6 * bump(yv, 42, 22) + 4.5 * bump(yv, 104, 7)
      + 7 * bump(y, 130, 14)                                   -- se abre al llegar a la plaza
    if x >= nx - nw + (vnoise(0, y, 7, 13) - 0.5) * 3 and x <= nx + nw + (vnoise(0, y, 7, 14) - 0.5) * 3 then return true end
  end
  -- camino norte, entre la taberna y el almacén
  if y < 76 then
    local nx = 157 + 2 * math.sin(y / 15 + 1.1)
    local nw = 6.8 + (vnoise(0, y, 24, 21) - 0.5) * 3 + 6 * bump(y, 72, 9)
    if x >= nx - nw + (vnoise(0, y, 7, 22) - 0.5) * 3 and x <= nx + nw + (vnoise(0, y, 7, 23) - 0.5) * 3 then return true end
  end
  -- camino oeste
  if x < 84 then
    local cy = 116 + 2.4 * math.sin(x / 23 + 0.3)
    local hw = 7.6 + (vnoise(x, 0, 30, 24) - 0.5) * 3.5 + 5 * bump(x, 76, 10)
    if y >= cy - hw + (vnoise(x, 0, 7, 25) - 0.5) * 3 and y <= cy + hw + (vnoise(x, 0, 7, 26) - 0.5) * 3 then return true end
  end
  -- camino este
  if x > 236 then
    local cy = 114 + 2.6 * math.sin(x / 27 + 2.0)
    local hw = 7.4 + (vnoise(x, 0, 30, 27) - 0.5) * 3.5 + 5 * bump(x, 246, 10)
    if y >= cy - hw + (vnoise(x, 0, 7, 28) - 0.5) * 3 and y <= cy + hw + (vnoise(x, 0, 7, 29) - 0.5) * 3 then return true end
  end
  -- entradas: de la puerta hasta la plaza, más anchas al llegar
  for _, h in ipairs(houses) do
    if y > (h.wallBot / S) and y < 100 then
      local cx = (h.doorX / S) + 5 + (vnoise(0, y, 9, h.seed) - 0.5) * 2.4
      local half = 6 + 3 * clamp((y - (h.wallBot / S) - 4) / 10, 0, 1) + (vnoise(0, y, 5, h.seed + 3) - 0.5) * 1.6
      if abs(x - cx) <= half then return true end
    end
  end
  return false
end
local function inPathRaw(x, y) return inRoadRaw(x, y) or inPlazaRaw(x, y) end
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
  x, y = (x + 0.5) / S - 0.5, (y + 0.5) / S - 0.5
  if true then return false end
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
local CURB_N, COB_LEN = 16 * S, 9       -- piedras del cordón; largo de un adoquín (px)
local function ringOf(d)
  if d >= 1 and d < 5 then return 0, 1, 4 end
  if d < 6 then return nil end
  local k = floor((d - 6) / 6)
  local d0 = 6 + 6 * k
  if d - d0 < 5 then return k + 1, d0, 5 end
  return nil
end
-- Lo que el pozo y el barril de la plaza tapan del suelo
local function wellCovers(x, y)
  local cx, cy = well[1], well[2]
  for k = 0, 5 * S do
    local dx, dy = (x + 0.5 - cx) / (16 * S), (y + 0.5 - cy - k) / (8 * S)
    if dx * dx + dy * dy <= 1 then return true end
  end
  return false
end
local SID, SRING, STONES = {}, {}, {}
for y = 46 * S, 136 * S do for x = 100 * S, 220 * S do
  local d = footDist(x, y)
  if isPath(x, y) and d >= 1 then
    local ring, d0, rw = ringOf(d)
    if ring and ring <= 7 then
      local k = y * W + x
      local dm = d0 + rw / 2
      local Lk = ESAMP.len + math.pi * 2 * dm
      local n = (ring == 0) and CURB_N or floor(Lk / COB_LEN + 0.5)
      local sa = (PA[k] + dm * PPHI[k]) / Lk * n + hash(ring, 0, 81)
      local s = floor(sa) % n
      local fs = sa - floor(sa)
      local da = min(fs, 1 - fs) * Lk / n
      local dr = min(d - d0, d0 + rw - d)
      if ring == 0 or (da >= 0.5 and not (dr < 1 and da < 1.2)) then
        local id = ring * 100 + s + 1
        local st = STONES[id]
        if not st then st = { ring = ring, px = {} }; STONES[id] = st end
        table.insert(st.px, { x, y })
      end
    end
  end
end end
-- Lajas del resto de la explanada: celdas de Voronoi sobre una grilla trabada
-- (las filas impares corridas media laja), más anchas que altas por la vista
-- 3/4. Junta de 1 px. Lejos de la fuente, así no pisan las hiladas.
do
local FW, FH = 14, 8
local function flagSite(i, j)
  local ox = (j % 2) * 0.5
  return (i + ox + 0.2 + hash(i, j, 120) * 0.6) * FW, (j + 0.2 + hash(i, j, 121) * 0.6) * FH
end
for y = 40 * S, 170 * S do for x = 30 * S, 290 * S do
  local fx, fy = x + 0.5, y + 0.5
  local gi, gj = floor(fx / FW), floor(fy / FH)
  local b1, b2, bid = 1e9, 1e9, nil
  for j = gj - 1, gj + 1 do for i = gi - 2, gi + 1 do
    local sx, sy = flagSite(i, j)
    local ddx, ddy = fx - sx, (fy - sy) * 1.5
    local dd = sqrt(ddx * ddx + ddy * ddy)
    if dd < b1 then b2 = b1; b1, bid = dd, j * 1000 + i elseif dd < b2 then b2 = dd end
  end end
  if b2 - b1 >= 1.1 then
    local id = 100000 + bid
    local st = STONES[id]
    if not st then st = { ring = 10, px = {} }; STONES[id] = st end
    table.insert(st.px, { x, y })
  end
end end
end
local function safeGround(x, y)
  -- el festón de pasto cuelga 2 px sobre la tierra: la piedra tiene que quedar debajo
  return isPath(x, y) and isPath(x, y - 1) and isPath(x, y - 2)
    and isPath(x - 1, y) and isPath(x + 1, y) and isPath(x, y + 1)
end
for id, st in pairs(STONES) do
  local keep = true
  local vx0, vy0, vx1, vy1, vis = 1e9, 1e9, -1e9, -1e9, 0
  for _, p in ipairs(st.px) do
    if not safeGround(p[1], p[2]) then keep = false end
    if st.ring == 10 and (not isPlaza(p[1], p[2]) or footDist(p[1], p[2]) < 25 * S) then keep = false end
    if not wellCovers(p[1], p[2]) then
      vis = vis + 1
      vx0, vy0, vx1, vy1 = min(vx0, p[1]), min(vy0, p[2]), max(vx1, p[1]), max(vy1, p[2])
    end
  end
  if vis > 0 and (vx1 - vx0 < 2 or vy1 - vy0 < 2 or vis < 8) then keep = false end
  if keep then
    for _, p in ipairs(st.px) do SID[p[2] * W + p[1]] = id; SRING[p[2] * W + p[1]] = st.ring end
  end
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
    if false then
      -- la lengua ensancha el camino lo justo para que la piedra no toque el pasto
      PATH[k], PLAZA[k] = true, true
    elseif PLAZA[k] then
      local lim = 2.2 + vnoise(x, y, 5, 16) * 0.9
      local ok = footDist(x, y) < 32 * S or wellCovers(x, y) or (dd and dd <= lim * lim)
      if not ok then
        PLAZA[k] = false
        PATH[k] = inRoadRaw(x, y)
      end
    end
  end end
end
local function stoneAt(x, y)
  if x < 0 or y < 0 or x >= W or y >= H then return nil end
  return SID[y * W + x]
end
local function footGrass(x, y) return footDist(x, y) < (1.5 + (vnoise(x, y, 5 * S, 31) - 0.5) * 7) * S end
local CURB = { base = { {112,106,106}, {104,98,100}, {118,112,110} }, hi = {146,140,136}, lo = {86,80,86} }
local COB = { base = { {206,184,142}, {198,176,134}, {212,192,150} }, hi = {234,216,176}, lo = {182,160,120} }
local FLAG = { base = { {178,168,150}, {168,158,142}, {188,178,158} }, hi = {208,200,182}, lo = {146,136,122} }
local JOINT = {138,114,80}           -- junta y contorno del empedrado: tierra en sombra
local FOOT_SHADOW = {66,66,82}       -- sombra de contacto: tono oscuro de la piedra del brocal

for y = 0, H - 1 do
  for x = 0, W - 1 do
    local c
    local id = stoneAt(x, y)
    if id then
      local rg = SRING[y * W + x]
      local P = (rg == 0) and CURB or ((rg == 10) and FLAG or COB)
      c = P.base[floor(hash(id, 0, 62) * 3) + 1]
      if stoneAt(x + 1, y) ~= id or stoneAt(x, y + 1) ~= id then c = P.lo
      elseif stoneAt(x - 1, y) ~= id or stoneAt(x, y - 1) ~= id then c = P.hi end
    elseif isPath(x, y) and footDist(x, y) >= -0.5 and footDist(x, y) < 1 then
      c = FOOT_SHADOW
    elseif isPath(x, y) then
      local n = vnoise(x, y, 22, 5)
      c = (n > 0.64) and DIRT.light or ((n < 0.34) and DIRT.dark or DIRT.base)
      if not isPath(x, y - 1) then c = DIRT.ao
      elseif not isPath(x, y - 2) then c = DIRT.dark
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

-- Antialiasing del canto exterior del cordón contra la junta del empedrado: la
-- distancia al pie (PD) se interpola entre centros de píxel para muestrear la
-- cobertura; el tono va del gris del cordón hacia la junta que hay detrás.
do
  local function pdAt(fx, fy)
    local x, y = fx - 0.5, fy - 0.5
    local ix, iy = floor(x), floor(y)
    local tx, ty = x - ix, y - iy
    local a, b = PD[iy * W + ix], PD[iy * W + ix + 1]
    local c, d = PD[(iy + 1) * W + ix], PD[(iy + 1) * W + ix + 1]
    if not (a and b and c and d) then return 99 end
    return (a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty
  end
  aaShape(suelo, PCX - PRX - 8, PCY - PRY - 8, PCX + PRX + 8, PCY + PRY + 8,
    function(fx, fy) return pdAt(fx, fy) < 5 end,
    function(fx, fy) return pdAt(fx + 1, fy) - pdAt(fx - 1, fy), pdAt(fx, fy + 1) - pdAt(fx, fy - 1) end,
    function(x, y) return not isPath(x, y) or stoneAt(x, y) or footDist(x, y) < 5 or footDist(x, y) >= 7 end,
    { over = true, runs = true })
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

-- Macetas junto a las puertas: maceta de barro de 9 px con borde y planta
local function placePot(x, y)
  curOwner = { shape = "round", cx = x + 4, cy = y + 5, r = 6, base = y + 11 }
  sprite(props, x, y, {
    "..g.G.g..", ".gGgGgGg.", "gGgGGgGgg", ".gGgggGg.", "ooooooooo", "oRRRRRRro", ".oPPPPpo.", ".oPPPPpo.", ".oPPPppo.", "..ooooo..",
  }, { g = {94,140,60}, G = {150,184,80}, o = {112,60,40}, R = {214,132,88}, r = {176,100,66}, P = {196,112,72}, p = {164,90,58} })
  curOwner = nil
end
placePot(h1.doorX - 18, h1.wallBot - 9)
placePot(h2.doorX + 34, h2.wallBot - 9)

-- Datos de los puestos a la escala del mundo
for _, st in ipairs(stalls) do st.x, st.w, st.base = st.x * S, st.w * S, st.base * S end

-- Fuente: taza redonda de arenisca (pared de sillares curvos y borde de lajas
-- claras), agua con reflejos y, al centro, una columna con un platillo del que
-- caen cuatro chorros. Sillares de 8x4 px y lajas de 5 px: la escala de los
-- adoquines de alrededor.
FOUNTAIN_STREAMS, ANIM_LAYERS, SPLASH_UNDER = {}, {}, {}
do
  local cx, cy = well[1], well[2]
  local WS = { {176,168,154}, {164,156,144}, {188,180,164} }
  local WM, WO = {112,104,100}, {62,56,60}
  local RX, RY, HW = 16 * S, 8 * S, 5 * S
  local function inE(x, y, ex, ey, rx, ry)
    local dx, dy = (x + 0.5 - ex) / rx, (y + 0.5 - ey) / ry
    return dx * dx + dy * dy <= 1
  end
  local function inTop(x, y, rx, ry, oy) return inE(x, y, cx, cy + (oy or 0), rx, ry) end
  local function inBody(x, y)
    for k = 0, HW do if inTop(x, y, RX, RY, k) then return true end end
    return false
  end
  curOwner = { shape = "round", cx = cx, cy = cy + 6, r = 32, base = cy + RY + HW }
  -- pared exterior: sillares de 8 px en hiladas de 4
  for y = cy - RY - 1, cy + RY + HW + 1 do
    for x = cx - RX - 1, cx + RX + 1 do
      if inBody(x, y) and not inTop(x, y, RX, RY) then
        local u = (x + 0.5 - cx) / RX
        local r, ly = floor((y - cy) / 4), (y - cy) % 4
        local col = floor(x - cx + 84 + (r % 2) * 4)
        local lx = col % 8
        local c = WS[floor(hash(floor(col / 8), r, 75) * 3) + 1]
        if ly == 3 or lx == 0 then c = WM elseif ly == 0 then c = shade(c, 1.1) end
        c = shade(c, 1.1 - 0.34 * (u + 1) / 2)              -- luz de la izquierda
        if not inBody(x + 1, y) or not inBody(x - 1, y) or not inBody(x, y + 1) then c = WO end
        setc(props, x, y, c)
      end
    end
  end
  -- borde: lajas claras de 5 px, con junta donde cambia de laja
  local NSEG = 34
  for y = cy - RY - 1, cy + RY + 1 do
    for x = cx - RX - 1, cx + RX + 1 do
      if inTop(x, y, RX, RY) and not inTop(x, y, RX - 5, RY - 3) then
        local a = math.atan(y + 0.5 - cy, (x + 0.5 - cx) * RY / RX)
        local seg = floor((a + math.pi) / (math.pi * 2) * NSEG)
        local c = (y < cy) and {214,208,196} or {194,186,174}
        if hash(seg, 0, 76) < 0.5 then c = shade(c, 0.95) end
        -- arista interior más oscura, canto exterior con luz
        if not inTop(x, y + 1, RX - 5, RY - 3) and inTop(x, y + 2, RX - 5, RY - 3) then c = shade(c, 0.85) end
        local a2 = math.atan(y + 0.5 - cy, (x - 0.5 - cx) * RY / RX)
        if floor((a2 + math.pi) / (math.pi * 2) * NSEG) ~= seg then c = {132,124,120} end
        if not inTop(x - 1, y, RX, RY) or not inTop(x, y - 1, RX, RY) or not inTop(x + 1, y, RX, RY) then c = WO end
        setc(props, x, y, c)
      end
    end
  end
  -- agua: la pared interior asoma atrás; más clara hacia adelante
  for y = cy - RY, cy + RY do
    for x = cx - RX, cx + RX do
      if inTop(x, y, RX - 5, RY - 3) then
        local dy = (y + 0.5 - cy) / (RY - 3)
        local c = {46,118,132}
        if dy > 0.35 then c = {60,138,148} end
        if dy < -0.45 then c = {38,100,116} end
        if not inTop(x, y - 1, RX - 5, RY - 3) or not inTop(x, y - 2, RX - 5, RY - 3) then c = {92,86,92} end
        if not inTop(x, y + 1, RX - 5, RY - 3) then c = {134,126,124} end
        -- ondas alrededor de la columna
        if inE(x, y, cx, cy + 2, 14, 6) and not inE(x, y, cx, cy + 2, 12, 4.6) and hash(x // 2, y, 77) < 0.6 then c = {92,166,170} end
        if inE(x, y, cx, cy + 2, 22, 9) and not inE(x, y, cx, cy + 2, 20.6, 7.8) and hash(x // 3, y, 78) < 0.4 then c = {78,154,162} end
        setc(props, x, y, c)
      end
    end
  end
  for _, d in ipairs({ {-20, 4, 5}, {12, 6, 7}, {-10, 8, 4}, {18, -2, 4} }) do
    rect(props, cx + d[1], cy + d[2], cx + d[1] + d[3] - 1, cy + d[2], C({170,222,222}))
  end
  -- antialiasing del borde interior del labio contra el agua: el píxel del
  -- labio en cada escalón se mezcla con el agua (o la pared en sombra) de al lado
  do
    local ix, iy = RX - 5, RY - 3
    aaShape(props, cx - RX, cy - RY, cx + RX, cy + RY, function(fx, fy)
      local dx, dy = (fx - cx) / ix, (fy - cy) / iy
      return dx * dx + dy * dy <= 1
    end, function(fx, fy) return (fx - cx) / (ix * ix), (fy - cy) / (iy * iy) end,
    nil, { over = true, runs = true })
  end
  -- antialiasing del contorno de la taza (borde de arriba, costados y pie)
  aaShape(props, cx - RX - 2, cy - RY - 2, cx + RX + 2, cy + RY + HW + 2, function(fx, fy)
    local dx = (fx - cx) / RX
    if dx * dx > 1 then return false end
    local h = RY * sqrt(1 - dx * dx)
    return fy >= cy - h and fy <= cy + HW + h
  end, function(fx, fy)
    local oy = (fy < cy) and cy or ((fy > cy + HW) and (cy + HW) or fy)
    return (fx - cx) / (RX * RX), (fy - oy) / (RY * RY)
  end, nil, { runs = true })
  addBlock(cx - 28, cy - 4, cx + 28, cy + RY + HW, HW, curOwner)

  -- columna: cilindro de 7 px con molduras, luz de la izquierda
  local CT = { {226,220,206}, {212,206,192}, {200,194,180}, {190,184,170}, {176,170,158}, {164,158,146}, {124,118,114} }
  for y = cy - 22, cy + 2 do
    setc(props, cx - 4, y, WO); setc(props, cx + 4, y, WO)
    for i = 0, 6 do setc(props, cx - 3 + i, y, CT[i + 1]) end
  end
  for _, my in ipairs({ cy - 2, cy - 21 }) do
    for q = 0, 1 do
      setc(props, cx - 5, my + q, WO)
      for i = -1, 7 do setc(props, cx - 3 + i, my + q, shade(CT[clamp(i + 1, 1, 7)], (q == 0) and 1.12 or 0.9)) end
      setc(props, cx + 5, my + q, WO)
    end
  end
  for i = -6, 5 do setc(props, cx + i, cy + 3, {140,204,206}); if i % 2 == 0 then setc(props, cx + i, cy + 4, {170,222,222}) end end
  addBlock(cx - 4, cy, cx + 3, cy + 2, 40, curOwner)

  -- platillo: borde claro, agua adentro y cuerpo debajo
  local bx, by = cx, cy - 28
  for y = by - 8, by + 12 do
    for x = bx - 16, bx + 16 do
      local inRim = inE(x, y, bx, by, 14, 6)
      local inBod = inRim or inE(x, y, bx, by + 2, 14, 6) or inE(x, y, bx, by + 4, 12, 5.2)
      if inBod then
        local c
        if inRim then
          c = (y < by) and {216,210,198} or {196,190,178}
          if inE(x, y, bx, by, 11, 4) then c = (y <= by - 1) and {84,152,160} or {112,182,186} end
          if not inE(x - 1, y, bx, by, 14, 6) or not inE(x, y - 1, bx, by, 14, 6) then c = WO end
          if inE(x, y, bx, by, 11, 4) and not inE(x, y - 1, bx, by, 11, 4) then c = {132,124,120} end
        else
          local u = (x + 0.5 - bx) / 14
          c = shade({176,168,156}, 1.05 - 0.35 * (u + 1) / 2)
          if not (inE(x, y + 1, bx, by + 2, 14, 6) or inE(x, y + 1, bx, by + 4, 12, 5.2)) or not inE(x + 1, y, bx, by + 2, 14, 6) and x > bx then c = WO end
        end
        setc(props, x, y, c)
      end
    end
  end
  -- remate: un capullo de piedra con el caño arriba
  sprite(props, bx - 3, by - 11, { "..ooo..", ".ohhdo.", "ohhhddo", "ohhdddo", ".ohddo.", "..ooo.." },
    { o = WO, h = {214,208,196}, d = {160,152,142} })
  setc(props, bx, by - 12, {200,238,240}); setc(props, bx, by - 13, {222,248,248})
  -- chorros: dos a los costados (arco hacia afuera) y dos al frente, de 2 px
  local function stream(x0, y0, y1, dir, spread)
    local pts = {}
    for y = y0, y1 do
      local p = (y - y0) / max(1, y1 - y0)
      local x = x0 + dir * floor(spread * sqrt(p) + 0.5)
      table.insert(pts, { x, y })
      setc(props, x, y, {132,196,208}); setc(props, x + dir, y, {104,170,186})
    end
    table.insert(FOUNTAIN_STREAMS, pts)
    -- salpicadura al llegar
    local e = pts[#pts]
    local und = {}
    for q = -3, 3, 2 do
      local qx, qy = e[1] + q, e[2] + 1 + ((q == -1 or q == 1) and 0 or 1)
      und[#und + 1] = { qx, qy, props:getPixel(qx, qy) }
    end
    table.insert(SPLASH_UNDER, und)
    for q = -3, 3, 2 do setc(props, e[1] + q, e[2] + 1 + ((q == -1 or q == 1) and 0 or 1), {170,222,222}) end
  end
  stream(bx - 15, by, cy + 2, -1, 6)
  stream(bx + 14, by, cy + 2, 1, 6)
  stream(bx - 8, by + 6, cy + 8, -1, 2)
  stream(bx + 7, by + 6, cy + 8, 1, 2)
  curOwner = nil

  -- Animación del agua (sin alfa: solo colores que ya usa la fuente).
  -- Capa de arriba del agua: ondas que nacen junto a la columna y se abren de a
  -- un píxel (trozos fijos por sector, se desvanecen al alejarse), brillos que
  -- crecen y se achican un píxel, y en cada chorro un brillo de dos tonos que baja
  -- un píxel por frame. Donde cae cada chorro, una ondita que se abre.
  local WCOL = { {38,100,116}, {46,118,132}, {60,138,148} }
  local RING1, RING2 = {92,166,170}, {78,154,162}
  local HI1, HI2, HI3 = {222,248,248}, {170,222,222}, {140,204,206}
  local function key(c) return pc.rgba(c[1], c[2], c[3], 255) end
  local WATERK = {}
  for _, c in ipairs({ WCOL[1], WCOL[2], WCOL[3], RING1, RING2 }) do WATERK[key(c)] = true end
  local function waterCol(y)
    local dy = (y + 0.5 - cy) / (RY - 3)
    if dy > 0.35 then return WCOL[3] elseif dy < -0.45 then return WCOL[1] end
    return WCOL[2]
  end
  local TAU0 = math.pi * 2
  -- brillos de la luna sobre el agua: {dx, dy, L, núcleo, punta}. Lejos de los
  -- chorros (al menos 2 px de agua entre brillo y chorro) y cortos (3 px de
  -- núcleo + una punta). Los de atrás en tonos de onda, los de adelante algo más
  -- claros, pero nunca el tono de brillo de los chorros.
  local GLINTS = {
    { -17, -7, 4, RING1, RING2 }, { 13, -5, 4, RING1, RING2 },
    { -19, 7, 4, HI3, RING1 }, { 14, 7, 4, HI3, RING1 },
  }
  local OLDGLINTS = { {-20, 4, 5}, {12, 6, 7}, {-10, 8, 4}, {18, -2, 4} }
  local STREAMPX = {}
  for _, pts in ipairs(FOUNTAIN_STREAMS) do
    local dir = (pts[#pts][1] < pts[1][1]) and -1 or 1
    for _, p in ipairs(pts) do STREAMPX[p[2] * W + p[1]] = true; STREAMPX[p[2] * W + p[1] + dir] = true end
  end
  -- zona prohibida para las ondas: chorros, salpicaduras y brillos, con 1 px de
  -- margen, y todo lo que no sea agua de la taza
  local FORB = {}
  local function forbid(x, y) for j = -1, 1 do for i = -1, 1 do FORB[(y + j) * W + x + i] = true end end end
  for idx, _ in pairs(STREAMPX) do forbid(idx % W, idx // W) end
  for _, pts in ipairs(FOUNTAIN_STREAMS) do
    local e = pts[#pts]
    for q = -3, 3 do forbid(e[1] + q, e[2] + 1); forbid(e[1] + q, e[2] + 2) end
  end
  for _, g in ipairs(GLINTS) do for q = -1, g[3] + 1 do forbid(cx + g[1] + q, cy + g[2]) end end
  -- pie de la columna: la fila de espuma (cy+4) es animada, las ondas no la pisan
  for x = cx - 7, cx + 6 do FORB[(cy + 4) * W + x] = true end
  local SPLASHPX = {}
  for _, und in ipairs(SPLASH_UNDER) do for _, u0 in ipairs(und) do SPLASHPX[u0[2] * W + u0[1]] = true end end
  local function isWater(x, y)
    return inTop(x, y, RX - 5, RY - 3) and not FORB[y * W + x] and WATERK[props:getPixel(x, y)]
  end
  -- ONDA: un anillo que nace junto a la columna y se abre una vez por loop
  -- (radio 7 -> 19 px en x, 0,75 px por frame). Se ve solo en trozos de arco por
  -- sector. Cada trozo se rasteriza muestreando el arco denso (sin huecos: es
  -- siempre una tira continua de 1 px) y su largo crece de 1 a 4 px y vuelve a 1
  -- durante su vida, así solo cambia por los extremos. Un sector solo se usa en
  -- los frames en que su trozo cae entero en agua libre (vida = racha continua
  -- más larga de frames válidos); nunca se recorta por la mitad.
  local ECY = cy + 2
  local function ringR(f) local rx = 7 + 12 * ((f / 16) % 1); return rx, rx * 0.43 end
  local function arcPix(ph, rx, ry, len)
    local out, seen = {}, {}
    local ds = sqrt((rx * math.sin(ph)) ^ 2 + (ry * math.cos(ph)) ^ 2)
    local hw = (len / 2) / max(ds, 0.5)
    for k = -20, 20 do
      local t = ph + hw * k / 20
      local x, y = floor(cx + rx * math.cos(t)), floor(ECY + ry * math.sin(t))
      local id = y * W + x
      if not seen[id] then seen[id] = true; out[#out + 1] = { x, y } end
    end
    return out
  end
  -- Dos ondas a medio loop una de otra (k = 0, 1), 9 sectores cada una (la
  -- segunda girada medio sector). Trozos de a lo sumo 4 px y siempre con agua
  -- libre entre trozos (OCC): nunca se pegan en una barra larga.
  local NSEC = 9
  local SECT = {}
  local OCC = {}
  for f = 0, 15 do OCC[f] = {} end
  for k = 0, 1 do
    for sct = 0, NSEC - 1 do
      local ph = (sct + 0.5 + k * 0.5) / NSEC * TAU0 + 0.1 * (hash(sct, 3 + k, 81) - 0.5)
      local born, dies = 7 + 3 * hash(sct, 1 + 4 * k, 81), 13 + 5 * hash(sct, 2 + 4 * k, 81)
      -- racha más larga de frames (en el orden de vida de esta onda) donde el
      -- trozo de largo máximo cabe entero
      local best, bs, run, rs = 0, nil, 0, nil
      for g = 0, 15 do
        local f = (g + 8 * k) % 16
        local rx, ry = ringR(g)
        local ok = rx >= born and rx <= dies
        if ok then for _, q in ipairs(arcPix(ph, rx, ry, 4)) do
          if not isWater(q[1], q[2]) or OCC[f][q[2] * W + q[1]] then ok = false; break end
        end end
        if ok then if run == 0 then rs = g end; run = run + 1; if run > best then best, bs = run, rs end
        else run = 0 end
      end
      -- solo sectores donde el arco es mayormente horizontal (adelante y atrás):
      -- en ningún frame ni largo el trozo puede ser más alto que ancho; si no,
      -- en los costados del anillo sale una barra vertical (un palito, no una ondita)
      if best >= 4 then
        for g = bs, bs + best - 1 do
          local rx, ry = ringR(g)
          for len = 2, 4 do
            local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
            for _, q in ipairs(arcPix(ph, rx, ry, len)) do
              x0, x1 = min(x0, q[1]), max(x1, q[1]); y0, y1 = min(y0, q[2]), max(y1, q[2])
            end
            local hh, ww = y1 - y0 + 1, x1 - x0 + 1
            if hh > ww or (len == 4 and hh >= ww) then best = 0 end
          end
        end
      end
      if best >= 4 then
        local sc = { ph = ph, life = {} }
        for g = bs, bs + best - 1 do
          local f = (g + 8 * k) % 16
          local rx, ry = ringR(g)
          sc.life[f] = { (g - bs + 0.5) / best, rx, ry }
          for _, q in ipairs(arcPix(ph, rx, ry, 4)) do
            for j = -1, 1 do for i = -1, 1 do OCC[f][(q[2] + j) * W + q[1] + i] = true end end
          end
        end
        SECT[#SECT + 1] = sc
      end
    end
  end
  table.insert(ANIM_LAYERS, { "Agua fuente", function(f)
    local img = newImg()
    -- 1) el agua de la taza, repintada (tapa las ondas fijas de Props)
    for y = cy - RY, cy + RY do
      for x = cx - RX, cx + RX do
        if inTop(x, y, RX - 5, RY - 3) and not STREAMPX[y * W + x] and WATERK[props:getPixel(x, y)] then
          setc(img, x, y, waterCol(y))
        end
      end
    end
    -- brillos fijos viejos de Props: se tapan con el agua de su fila
    for _, g in ipairs(OLDGLINTS) do
      local x0, y0, L = cx + g[1], cy + g[2], g[3]
      for q = 0, L - 1 do
        if props:getPixel(x0 + q, y0) == key(HI2) and not STREAMPX[y0 * W + x0 + q] and not SPLASHPX[y0 * W + x0 + q] then setc(img, x0 + q, y0, waterCol(y0)) end
      end
    end
    -- trozos de onda: largo 1 -> 4 -> 1 px a lo largo de su vida; tono de onda
    -- cercana (RING1) y, al alejarse, el más apagado (RING2)
    for _, sc in ipairs(SECT) do
      local lf = sc.life[f]
      if lf then
        local len = 1 + floor(3 * math.sin(math.pi * lf[1]) + 0.5)
        local col = (lf[2] < 12) and RING1 or RING2
        for _, q in ipairs(arcPix(sc.ph, lf[2], lf[3], len)) do setc(img, q[1], q[2], col) end
      end
    end
    -- espuma al pie de la columna: la fila punteada fija de Props (cy+4) se
    -- tapa con agua y en su lugar dos gotas de espuma se alejan de la columna,
    -- una a cada lado, 1 px cada 2 frames; al final del recorrido bajan a un tono
    -- más apagado y desaparecen, y vuelven a nacer junto a la columna
    for i = -6, 5 do
      if props:getPixel(cx + i, cy + 4) == key(HI2) then setc(img, cx + i, cy + 4, waterCol(cy + 4)) end
    end
    do
      local p = floor(f / 2) % 8
      if p <= 5 then
        local c = (p <= 3) and HI2 or HI3
        setc(img, cx - 1 - p, cy + 4, c)
        setc(img, cx + p, cy + 4, c)
      end
    end
    -- 2) brillos: núcleo fijo de L-1 px; las puntas crecen un píxel en el tono
    -- de punta, se asientan, y la cola se apaga y se va; de vuelta. Un solo
    -- píxel por paso, dos frames por paso, cada brillo desfasado.
    for gi, g in ipairs(GLINTS) do
      local x0, y0, L, CO, TI = cx + g[1], cy + g[2], g[3], g[4], g[5]
      local GST = { {CO, nil}, {CO, TI}, {CO, CO}, {TI, CO}, {nil, CO}, {TI, CO}, {CO, CO}, {CO, TI} }
      local st = GST[(floor(f / 2) + gi * 2) % 8 + 1]
      for xx = x0 + 1, x0 + L - 1 do setc(img, xx, y0, CO) end
      if st[1] then setc(img, x0, y0, st[1]) end
      if st[2] then setc(img, x0 + L, y0, st[2]) end
    end
    -- 3) chorros: un brillo de dos tonos cada 8 px que baja 1 px por frame
    for si, pts in ipairs(FOUNTAIN_STREAMS) do
      for k, p in ipairs(pts) do
        local m = (k - f - si * 3) % 8
        if m == 0 then setc(img, p[1], p[2], HI1) elseif m == 7 then setc(img, p[1], p[2], HI2) end
      end
      -- 4) salpicadura al pie, dos frames por fase: punto, trozo de 3, la
      -- salpicadura fija de Props (anillo de 4 gotas) y nada. Fuera de su fase,
      -- las gotas fijas se tapan con lo que había debajo.
      local e = pts[#pts]
      local ex, ey = e[1], e[2] + 1
      local ph = floor((f + si * 2) / 2) % 4
      if ph ~= 2 then
        for _, u0 in ipairs(SPLASH_UNDER[si] or {}) do
          local c = (WATERK[u0[3]] or u0[3] == key(HI2)) and waterCol(u0[2]) or nil
          if c then setc(img, u0[1], u0[2], c) else set(img, u0[1], u0[2], u0[3]) end
        end
      end
      if ph == 0 then setc(img, ex, ey, HI1)
      elseif ph == 1 then for q = -1, 1 do setc(img, ex + q, ey, HI2) end end
    end
    return img
  end })
end

-- Puestos del mercado. De atrás hacia adelante: telón en sombra bajo el toldo,
-- el vendedor, el mostrador con la mercadería, el frente de tablas, los postes
-- y el toldo a rayas con un faldón de picos que cuelga del borde.
do
local CLOTH = {236,226,200}
local GOODS = {}
-- canasta de mimbre: trenzado en diagonal, borde claro arriba
local function basket(x, yb, w, h)
  for xx = x, x + w - 1 do
    for yy = yb - h + 1, yb do
      local c = (((xx + (yy - yb) * 2) % 4) < 2) and {150,104,56} or {186,138,80}
      if yy == yb - h + 1 then c = {206,160,96} end
      if xx == x or xx == x + w - 1 or yy == yb then c = {96,62,34} end
      setc(props, xx, yy, c)
    end
  end
end
function GOODS.apple(x, yb, w, seed)
  local reds = { {{204,56,46},{240,124,100},{140,32,34}}, {{186,44,44},{226,104,92},{124,28,32}}, {{176,184,64},{214,222,120},{120,128,40}} }
  local function apple(px, py, k)
    local P = reds[(hash(k, seed, 132) < 0.18) and 3 or ((hash(k, seed, 133) < 0.5) and 1 or 2)]
    sprite(props, px, py, { "..s..", ".hbbo", "hhbbo", "bbbdo", ".ooo." }, { h = P[2], b = P[1], d = P[3], o = shade(P[3], 0.7), s = {96,70,40} })
  end
  local n = floor((w - 2) / 5)
  for i = 0, n - 1 do apple(x + 1 + i * 5, yb - 9, i) end
  for i = 0, n - 2 do apple(x + 3 + i * 5, yb - 13, 10 + i) end
  if n >= 3 then apple(x + 6 + floor((n - 3) * 2.5), yb - 17, 20) end
  basket(x, yb, w, 5)
end
function GOODS.pumpkin(x, yb, w, seed)
  local pal = { o = {128,62,26}, P = {224,134,48}, p = {184,96,34}, h = {246,182,92}, s = {96,112,48}, S = {132,150,64} }
  sprite(props, x + 1, yb - 10, {
    "......sS.....", "....ooSoo....", "..ohhPpoPPo..", ".ohhPPpPPpPo.", "ohPPPpPPPpPPo",
    "oPPPPpPPPpPpo", "oPPPpPPPpPppo", ".oPPpPPPpPpo.", "..oopppppoo..", "....ooooo....",
  }, pal)
  sprite(props, x + w - 10, yb - 11, {
    "....sS...", "..ooSoo..", ".ohPpoPo.", "ohhPpPPpo", "oPPPpPPpo", "oPPpPPPpo", "oPPpPPppo", ".oppppppo", "..ooooo..", ".........", ".........",
  }, pal)
end
function GOODS.bread(x, yb, w, seed)
  local pal = { t = {236,192,124}, L = {206,150,84}, s = {166,108,58}, c = {124,78,40}, w = {246,226,180} }
  local loaf = { "..twwwtt...", ".tLtLLtLLt.", "tLLsLLsLLsL", "LLLLLLLLLLc", ".cccccccc.." }
  for i = 0, 1 do sprite(props, x + 1 + i * 9, yb - 9 + (i % 2) * 2, loaf, pal) end
  sprite(props, x + 6, yb - 13, { ".twwt.", "tLLLLt", "LsLsLc", ".cccc." }, pal)
  basket(x, yb, w, 4)
end
function GOODS.cheese(x, yb, w, seed)
  local pal = { o = {150,108,40}, Y = {238,200,98}, y = {204,162,66}, w = {252,230,152}, h = {226,186,84} }
  sprite(props, x + 1, yb - 7, { "..oooooooo..", ".oYwwYYYYYo.", "oYYYYYYYYYwo", "ohyyyyyyyywo", "ohyyyyyyyywo", "oyyyyyyyyyyo", ".oooooooooo." }, pal)
  -- una cuña cortada encima
  sprite(props, x + 6, yb - 13, { "..ooo..", ".oYwYo.", "oYYYYwo", "oyyyywo", ".ooooo." }, pal)
end
function GOODS.cloth(x, yb, w, seed)
  local cols = { {176,66,92}, {86,132,170}, {210,176,84}, {110,150,92} }
  local function roll(px, py, c, len)
    for i = 0, len do
      setc(props, px + i, py, shade(c, 1.22)); setc(props, px + i, py + 1, shade(c, 1.08))
      setc(props, px + i, py + 2, c); setc(props, px + i, py + 3, shade(c, 0.82)); setc(props, px + i, py + 4, shade(c, 0.62))
      if i % 6 == 3 then setc(props, px + i, py + 2, shade(c, 0.9)) end
    end
    -- canto enrollado: espiral clara a la izquierda
    sprite(props, px - 2, py, { ".oo", "ohc", "ohd", "odd", ".oo" }, { o = shade(c, 0.45), h = shade(c, 1.35), c = c, d = shade(c, 0.75) })
    setc(props, px + len + 1, py + 1, shade(c, 0.5)); setc(props, px + len + 1, py + 2, shade(c, 0.5)); setc(props, px + len + 1, py + 3, shade(c, 0.5))
  end
  local k = floor(hash(seed, 1, 134) * 4)
  roll(x + 3, yb - 5, cols[k % 4 + 1], w - 6)
  roll(x + 5, yb - 10, cols[(k + 1) % 4 + 1], w - 10)
  roll(x + 4, yb - 15, cols[(k + 2) % 4 + 1], w - 12)
end
function GOODS.pot(x, yb, w, seed)
  local pal = { o = {96,48,32}, T = {190,104,66}, h = {224,146,100}, d = {140,72,46}, m = {58,34,26}, w = {236,200,160} }
  sprite(props, x + 1, yb - 13, {
    "..ooooo..", ".oTmmmTo.", "..oTTTo..", "..oTTTo..", ".ohhTTdo.", "ohhwTTTdo", "ohhTTTTdo", "ohTTTTddo", ".ohTTddo.", ".oTTTddo.", "..oddddo.", "...oooo..",
  }, pal)
  sprite(props, x + 11, yb - 7, { ".ooooo.", "oTmmmTo", "ohhTTdo", "ohTTTdo", ".oTTdo.", "..ooo.." }, pal)
end
function GOODS.fish(x, yb, w, seed)
  local pal = { e = {30,30,40}, d = {98,116,136}, D = {74,90,110}, F = {176,190,200}, f = {216,224,228}, t = {130,146,160}, r = {200,90,80} }
  -- cajón bajo de tablas con hielo
  for xx = x, x + w - 1 do
    for yy = yb - 4, yb do
      local c = (yy == yb - 4) and WOOD.hi or WOOD.base
      if (xx - x) % 6 == 0 then c = WOOD.line end
      if xx == x or xx == x + w - 1 or yy == yb then c = WOOD.out end
      setc(props, xx, yy, c)
    end
  end
  local fish = { "..dddddd...", ".deddddddDt", "rffffFFFtt.", ".ffffFFt...", }
  sprite(props, x + 2, yb - 8, fish, pal)
  sprite(props, x + 8, yb - 11, fish, pal)
  sprite(props, x + 3, yb - 13, fish, pal)
end
function GOODS.veg(x, yb, w, seed)
  for i = 0, 2 do                                                       -- zanahorias con hojas
    local px = x + 2 + i * 3
    setc(props, px, yb - 13, {92,150,60}); setc(props, px + 1, yb - 14, {120,176,70}); setc(props, px - 1, yb - 14, {92,150,60}); setc(props, px, yb - 12, {120,176,70})
    for yy = yb - 11, yb - 3 do
      setc(props, px, yy, (yy <= yb - 10) and {246,150,60} or {222,118,40})
      if yy < yb - 5 then setc(props, px + 1, yy, {182,90,32}) end
      if (yy + i) % 3 == 0 then setc(props, px, yy, {200,100,34}) end
    end
  end
  sprite(props, x + 11, yb - 11, {                                      -- repollo
    "...ooooo..", "..oGgGGGo.", ".oGgGgGgGo", "oGGgGGGgGo", "oGgGGgGGgo", "oggGgGggGo", ".ogggggo..", "..ooooo...",
  }, { o = {52,86,44}, G = {150,196,104}, g = {110,160,74} })
  basket(x, yb, w, 3)
end

local function drawStall(s, si)
  local x0, x1, b = s.x, s.x + s.w - 1, s.base
  local A = s.colA
  local Ao = shade(A, 0.42)
  curOwner = { shape = "flat", base = b }
  s.own, s.pix = curOwner, {}
  local function put(x, y, c) setc(props, x, y, c); s.pix[floor(y) * W + floor(x)] = true end
  -- telón al fondo, en sombra (rayas de 8 px)
  for y = b - 46, b - 25 do for x = x0, x1 do
    local c = (floor((x - x0) / 8) % 2 == 0) and shade(A, 0.36) or shade(CLOTH, 0.4)
    if y >= b - 27 then c = shade(c, 0.75) end
    if (x - x0) % 8 == 0 then c = shade(c, 0.88) end
    put(x, y, c)
  end end
  -- vendedor: un sprite a mano (npc_sprites.lua) que asoma del pecho para arriba
  if s.merchant then
    local SP = NPC_SPRITES[s.merchant]
    local rows, ww = {}, #SP.rows[1]
    for i, r in ipairs(SP.rows) do rows[i] = s.flipM and r:reverse() or r end
    -- el torso sigue detrás de la mercadería: la cabeza asoma por encima
    for k = 1, 3 do rows[#rows + 1] = s.flipM and SP.ext:reverse() or SP.ext end
    local pal = {}
    for k, v in pairs(NPC_PAL) do pal[k] = v end
    for k, v in pairs(SP.pal) do pal[k] = v end
    local mx = x0 + floor(s.w * 0.5) - floor(ww / 2) + (s.mdx or 0)
    sprite(props, mx, b - 24 - #rows, rows, pal)
    idleRegister("props", props, mx, b - 24 - #rows, rows, s.merchant, s.flipM)
  end
  -- mostrador: tapa de tablas de 12 px de fondo
  for y = b - 24, b - 13 do for x = x0, x1 do
    local c = WOOD.base
    local ly = y - (b - 24)
    if ly == 0 then c = WOOD.out
    elseif ly <= 2 then c = WOOD.lo
    elseif ly >= 10 then c = WOOD.hi
    elseif ly % 4 == 2 then c = shade(WOOD.base, 0.9) end
    if x == x0 or x == x1 then c = WOOD.out end
    put(x, y, c)
  end end
  -- mercadería
  local n = #s.goods
  local sw = floor((s.w - 6) / n)
  for k, g in ipairs(s.goods) do
    GOODS[g](x0 + 3 + (k - 1) * sw, b - 15, sw - 2, si * 10 + k)
  end
  -- frente: tablas verticales de ancho desparejo
  local pos, pid = x0, 0
  while pos <= x1 do
    local pw = 5 + floor(hash(pid, si, 131) * 3)
    for x = pos, min(pos + pw - 1, x1) do
      for y = b - 12, b do
        local c = (pid % 2 == 0) and WOOD.base or shade(WOOD.base, 0.92)
        if x == pos then c = WOOD.out elseif x == pos + 1 then c = shade(c, 1.1) end
        if y == b - 12 then c = WOOD.lo end
        if y == b or x == x0 or x == x1 then c = WOOD.out end
        put(x, y, c)
      end
    end
    pos, pid = pos + pw, pid + 1
  end
  local kx = x0 + 9 + floor(hash(si, 2, 131) * (s.w - 18))
  setc(props, kx, b - 6, WOOD.line); setc(props, kx + 1, b - 6, WOOD.line); setc(props, kx, b - 5, WOOD.line)   -- nudo
  -- faldón de tela al frente, con flecos
  if s.skirt then
    local m = floor((x0 + x1) / 2)
    for x = m - 12, m + 11 do
      for y = b - 13, b - 3 do
        local c = shade(A, 1.04 - 0.03 * (y - b + 13))
        if y <= b - 12 then c = shade(A, 1.15) end
        if (x - m) % 6 == 0 then c = shade(c, 0.9) end
        if x == m - 12 or x == m + 11 then c = Ao end
        if y >= b - 4 then c = ((x - m) % 2 == 0) and Ao or nil end
        if c then put(x, y, c) end
      end
    end
  end
  -- postes delanteros de 4 px (uno apenas vencido)
  local ax0, ax1 = x0 - 8, x1 + 8
  local top, frontY = b - 80, b - 56
  for pi, px in ipairs({ x0 - 4, x1 + 1 }) do
    local lean = (hash(si, pi, 135) < 0.35) and ((pi == 1) and -1 or 1) or 0
    for y = frontY, b do
      local ox = (y < b - 26) and lean or 0
      put(px + ox, y, WOOD.out); put(px + 1 + ox, y, WOOD.hi); put(px + 2 + ox, y, WOOD.lo); put(px + 3 + ox, y, WOOD.out)
    end
    for q = -1, 4 do put(px + q, b + 1, WOOD.out) end
  end
  -- toldo: rayas de 8 px, la tela baja hacia el frente y se comba entre postes
  local SW = 8
  local function sag(x) return floor(5 * math.sin(math.pi * clamp((x - ax0) / (ax1 - ax0), 0, 1)) + 0.5) end
  local function backY(x)
    local e = min(x - ax0, ax1 - x)
    return top + ((e == 0) and 4 or ((e == 1) and 2 or ((e == 2) and 1 or 0))) + ((hash(floor((x - ax0) / 16), si, 136) < 0.3) and 1 or 0)
  end
  for x = ax0, ax1 do
    local fy = frontY + sag(x)
    local t0 = backY(x)
    local st = floor((x - ax0) / SW)
    for y = t0, fy do
      local c = (st % 2 == 0) and A or CLOTH
      local v = (y - top) / (fy - top)
      local k = 1.06 - 0.16 * v
      if (x - ax0) % SW == 0 then k = k + 0.05 end
      if (x - ax0) % SW >= SW - 2 and v > 0.4 then k = k - 0.06 end
      if y >= fy - 1 then k = k - 0.12 end
      c = shade(c, k)
      if y == t0 or x == ax0 or x == ax1 then c = Ao end
      put(x, y, c)
    end
  end
  -- faldón de picos: un pico por raya, con la punta redondeada
  for st = 0, floor((ax1 - ax0) / SW) do
    local fx0, fx1 = ax0 + st * SW, min(ax0 + st * SW + SW - 1, ax1)
    local len = 7 + ((hash(st, si, 130) < 0.35) and 2 or 0)
    local base = (st % 2 == 0) and A or CLOTH
    for x = fx0, fx1 do
      local fy = frontY + sag(x)
      local e = min(x - fx0, fx1 - x)
      local l = len - ((e == 0) and 4 or ((e == 1) and 2 or ((e == 2) and 1 or 0)))
      for k = 1, l do
        local c = shade(base, 0.94 - 0.03 * k)
        if k == l or x == ax0 or x == ax1 then c = Ao end
        put(x, fy + k, c)
      end
    end
  end
  -- farolito colgado del borde del toldo
  if s.lantern then
    local lx = (s.lantern == "left") and (x0 + 6) or (x1 - 6)
    local fy = frontY + sag(lx) + 8
    for q = 0, 2 do setc(props, lx, fy + q, {40,32,30}) end
    sprite(props, lx - 2, fy + 3, { ".ooo.", "ooooo", "oLWLo", "oWWWo", "oLWLo", "ooooo", "..o.." }, { o = {44,34,32}, L = {255,206,110}, W = {255,248,214} })
    emit(lx - 1, fy + 5, lx + 1, fy + 7)
    s.lx, s.ly = lx, fy + 6
  end
  addBlock(x0 - 4, b - 6, x1 + 4, b, 48, curOwner)
  BLOCK[#BLOCK].leak = 0.25
  curOwner = nil
end
local order = {}
for si, s in ipairs(stalls) do order[si] = si end
table.sort(order, function(a, b) return stalls[a].base < stalls[b].base end)
for _, si in ipairs(order) do drawStall(stalls[si], si) end
end

-- Guirnalda de farolitos de papel entre dos mástiles, sobre la entrada norte
GARLAND, GARLAND_POLES, GARLAND_Y = {}, { 118 * S, 202 * S }, 66 * S
do
  local A, B, gy = GARLAND_POLES[1], GARLAND_POLES[2], GARLAND_Y
  curOwner = { shape = "flat", base = gy }
  for _, px in ipairs({ A, B }) do
    for y = gy - 54, gy do setc(props, px - 1, y, WOOD.out); setc(props, px, y, WOOD.hi); setc(props, px + 1, y, WOOD.lo); setc(props, px + 2, y, WOOD.out) end
    for q = -1, 2 do setc(props, px + q, gy - 55, WOOD.out) end
    setc(props, px, gy - 56, WOOD.out); setc(props, px + 1, gy - 56, WOOD.out)
    for q = -2, 3 do setc(props, px + q, gy + 1, WOOD.out) end
    addBlock(px, gy - 2, px + 1, gy, 54, curOwner)
  end
  local function ropeY(x) local u = (x - A - 2) / (B - A - 3); return gy - 52 + 18 * 4 * u * (1 - u) end
  local py
  for x = A + 3, B - 1 do
    local y = floor(ropeY(x) + 0.5)
    setc(props, x, y, {62,46,40})
    if py and abs(y - py) > 1 then for yy = min(y, py) + 1, max(y, py) - 1 do setc(props, x, yy, {62,46,40}) end end
    py = y
  end
  -- antialiasing de la cuerda: en cada escalón, un píxel intermedio
  do
    local pts = {}
    for x = A + 3, B - 1 do table.insert(pts, { x, floor(ropeY(x) + 0.5) }) end
    aaPath(props, pts, false, {62,46,40})
  end
  local cols = { {255,170,90}, {250,116,92}, {255,214,120}, {240,140,170} }
  local n = 8
  for k = 1, n do
    local x = floor(A + 2 + (B - A - 3) * k / (n + 1) + (hash(k, 0, 140) - 0.5) * 6)
    local y = floor(ropeY(x) + 0.5)
    local c = cols[(k - 1) % #cols + 1]
    sprite(props, x - 3, y + 1, { "..o..", ".ooo.", "oLlLo", "oLlLo", "oLlLo", ".ooo.", "..o.." },
      { o = shade(c, 0.45), L = c, l = shade(c, 1.15) })
    emit(x - 1, y + 3, x + 1, y + 5)
    table.insert(GARLAND, { x = x, y = y + 4, h = gy - (y + 4) })
  end
  curOwner = nil
end

-- Letrero de la taberna: tabla con una jarra pintada, colgada de un brazo de hierro
do
  local h = houses[1]
  curOwner = { shape = "flat", base = h.wallBot }
  local sx, sy = h.doorX - 22, h.wallTop + 6
  rect(props, sx - 1, sy - 3, sx + 13, sy - 3, C({40,32,30}))
  setc(props, sx + 2, sy - 2, {40,32,30}); setc(props, sx + 10, sy - 2, {40,32,30})
  sprite(props, sx, sy - 1, {
    "ooooooooooooo", "oBBBBBBBBBBBo", "oBBffffBBBBBo", "oBBYYYYmBBBBo", "oBBYyYYmmmBBo", "oBBYyYYmBmBBo",
    "oBBYyYYmmmBBo", "oBBYYYYmBBBBo", "oBBBmmmBBBBBo", "oBBBBBBBBBBBo", "ooooooooooooo" },
    { o = {74,50,34}, B = {160,112,66}, f = {250,246,230}, Y = {232,180,70}, y = {196,140,50}, m = {120,80,50} })
  curOwner = nil
end

do
-- Bolsas de arpillera
local function placeSack(x, y)
  curOwner = { shape = "round", cx = x + 6, cy = y + 7, r = 8, base = y + 13 }
  sprite(props, x, y, {
    "....oooo....", "...oTttTo...", "....oTTo....", "..oosSSsoo..", ".osSSSSSSdo.", "osSSSSSSSSdo",
    "osSSSSSSSddo", "osSSSSSSSSdo", "oSSSSSSSSddo", "oSSSSSSSdddo", ".oSSSSSSddo.", "..oooooooo..",
  }, { o = {104,82,54}, T = {120,92,60}, t = {96,72,46}, s = {222,198,148}, S = {196,170,120}, d = {152,126,86} })
  addBlock(x + 2, y + 9, x + 9, y + 12, 12, curOwner)
  curOwner = nil
end
placeBarrel(4 * S, 59 * S)
placeBarrel(268 * S, 104 * S)
placeBarrel(70 * S, 147 * S)
placeCrate(290 * S, 51 * S)
placeCrate(290 * S + 1, 51 * S - 14, 51 * S + 16)
placeCrate(240 * S, 142 * S)
placeSack(46 * S, 98 * S)
placeSack(122 * S, 144 * S)
placeSack(127 * S + 2, 146 * S)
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
ellipse(sombras, well[1] + 6, well[2] + 18, 36, 11, C(SH, 110))
for si, st in ipairs(stalls) do
  castShadow(st.pix, st.x - 12, st.base - 82, st.x + st.w + 28, st.base + 18, 13, 128, 28, 1, 1, 300 + si)
end
for _, px in ipairs(GARLAND_POLES) do for k = 1, 24 do for q = 0, 1 do setc(sombras, px + 2 + k, GARLAND_Y + floor(k / 2) + q, SH, 100) end end end
for _, l in ipairs(lamps) do for k = 1, 9 * S do for q = 0, 1 do setc(sombras, l[1] + k, l[2] + floor(k / 2) + q - 1, SH, 110) end end end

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
-- puestos: farolito colgado bajo el toldo
for si, st in ipairs(stalls) do
  if st.lx then
    local ph = si * 1.9
    table.insert(lights, { st.lx, st.base + 6, 28 * S, 1.15, {255,176,112}, 0.12, ph, nil, 14 * S, st.base + 1,
      own = st.own, p = 1.7, spill = WSPILL, cast = true, wa = 0.3, ws = 6 * S })
    table.insert(glows, { st.lx, st.ly, 8 * S, 0.9, 0.2, ph, st.base, {84, 54, 22} })
  end
end
-- guirnalda de farolitos de papel
for gi, g in ipairs(GARLAND) do
  local ph = gi * 1.3
  table.insert(lights, { g.x, GARLAND_Y + 8, 22 * S, 0.75, {255,184,124}, 0.1, ph, nil, g.h, GARLAND_Y + 1, p = 1.6, spill = WSPILL })
  table.insert(glows, { g.x, g.y, 5 * S, 0.7, 0.15, ph, GARLAND_Y, {84, 46, 18} })
end
-- farol de mano: charco redondo y cálido que también tiñe la piedra gris y el
-- pasto; el viajero no tapa su propia luz (su sombra se dibuja aparte, abajo)
-- charco casi redondo (el farol cuelga bajo: poca perspectiva) y de borde
-- ondulado, para que sobre los adoquines no deje una franja recta
for ni, n in ipairs(NPCS or {}) do if n.lantern then
  table.insert(lights, { n.lx, n.feet - 1, 24 * S, 1.0, {255,196,132}, 0.12, 1.3 + ni, nil, 12, n.feet,
    own = n.own, p = 1.75, core = { 6 * S, 0.25 }, spill = {26, 12, 0}, cast = true, ys = 1.08, wa = 0.36, ws = 6 * S })
  table.insert(glows, { n.lx, n[2] + 16, 6 * S, 0.8, 0.2, 1.3 + ni, n.feet, {70, 48, 22} })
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
for _, n in ipairs(NPCS or {}) do contactShadow(n[1] + 7, n.feet, 6) end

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
for i = 1, 16 * S do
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
