-- NPC espera: animación subpíxel de los NPC quietos (común a las tres escenas).
-- Se mueven colores, no píxeles: en cada frame se recolorean unos pocos píxeles
-- DENTRO del sprite con tonos que ya existen en la rampa de ese material (nada
-- de alfa ni mezclas). La silueta y los pies no se mueven.
--  * Respiración: el borde de una banda de luz o de sombra del torso se
--    corre un píxel, paso a paso a lo largo del mismo borde (ver TL más abajo).
--    Los NPC grandes usan 3 pasos; los chicos, 2. Dos curvas de tiempo (A y B)
--    y desfases distintos, para que no respiren todos igual.
--  * Un gesto chico por NPC, con su propio ritmo: parpadeo (solo la vecina y
--    el tabernero, en escenas distintas), mirada de 3 frames (molinero y
--    panadero), la punta de la trenza con retraso, un brillo que se desliza
--    (pescado, pañuelo, aguja) y la llama del farol en el suelo.
--  * Farol del sereno: péndulo de un cambio por frame (ver LG/LH/LK).
--  * HD: los mismos cambios por celda del arte (bloques de SxS), nunca medio
--    píxel físico.
-- Coordenadas { col, fila, letra } en el sprite SIN espejar (base 0); "." es
-- fondo (se reconstruye con las capas de abajo). La letra es la de la paleta
-- del propio sprite, así el color sale siempre de su rampa.
-- Uso: idleRegister(capa, img, x, y, rows, nombre, flip) justo después de sprite();
-- al final, IDLE_LAYERS[capa] = { below = {...}, above = {...} } y la capa
-- animada { "NPC espera", idleBuild, true, idleBuildHD }.
if IDLE_NPCS then return end
IDLE_NPCS, IDLE_LAYERS = {}, {}

-- Respiración = una CADENA de pasos sobre un borde de luz/sombra. Cada paso
-- es un píxel (o dos vecinos) que pasa al tono de al lado en la rampa; los
-- pasos van en fila a lo largo del mismo borde (cada uno es el primer píxel de
-- su fila después de la banda, así el borde de cada fila se corre de a uno).
-- Se encienden 1, 2, 3 (un paso por frame como máximo), se sostiene, y se
-- apagan en el MISMO orden: el escalón recorre el borde en una sola dirección
-- (punto de quiebre que se desliza, c_sp_char / c_sp_top b).
-- IN[k] / OUT[k]: fase en que el paso k se enciende / se apaga.
local TL = {
  A = { [2] = { IN = { 0, 2 },    OUT = { 7, 9 } },
        [3] = { IN = { 0, 2, 3 }, OUT = { 7, 9, 10 } } },      -- entra rápido, sale parejo
  B = { [2] = { IN = { 0, 3 },    OUT = { 8, 10 } },
        [3] = { IN = { 0, 2, 4 }, OUT = { 8, 9, 10 } } },      -- entra lento, sale rápido
}

local CFG = {
  -- capote: la sombra del costado (n) se retira por la diagonal de 45°
  sereno = { off = 0, tl = "A",
    breath = { { {17,18,"N"} }, { {16,19,"N"} }, { {15,20,"N"} } },
    lantern = { off = 6 } },
  -- peto: la luz (A) y el tono medio (q) se corren juntos un píxel, fila por fila hacia abajo
  vecina = { off = 5, tl = "B",
    breath = { { {10,16,"A"} }, { {10,17,"A"}, {11,17,"q"} }, { {10,18,"A"}, {11,18,"q"} } },
    blink = { at = 2, set = { {9,8,"g"}, {10,8,"g"}, {13,8,"g"} } } },
  -- chaleco: el filo de luz baja por el borde izquierdo
  molinero = { off = 3, tl = "A",
    breath = { { {7,14,"O"} }, { {7,15,"O"} }, { {7,16,"O"} } },
    gaze = { at = 12, len = 3, set = { {8,8,"i"}, {9,8,"f"} } } },
  pescador = { off = 9, tl = "B",
    breath = { { {9,15,"O"} }, { {11,14,"O"}, {11,15,"V"} } },
    -- llama: el crema sube (primero la columna derecha, después la izquierda) y baja
    flame = { at = 3,
      low  = { {2,21,"L"}, {2,22,"W"} },
      high = { {1,21,"W"}, {1,22,"L"} },
      --         0  1  2  3  4  5  6  7  8  9 10 11 12 13 14 15
      seq = {    1, 1, 1, 1, 1, 1, 0, 0, 2, 2, 2, 2, 2, 0, 0, 1 } } },
  -- chaleco: la luz (X) baja por la columna del borde
  tabernero = { off = 2, tl = "B",
    breath = { { {8,12,"X"} }, { {8,13,"X"} }, { {8,14,"X"} } },
    blink = { at = 9, set = { {8,6,"g"}, {12,6,"g"}, {13,6,"g"} } } },
  clienta = { off = 7, tl = "A",
    breath = { { {8,10,"O"} }, { {7,11,"O"}, {7,12,"S"} } },
    braid = { from = 4, to = 11, set = { {11,16,"S"}, {12,16,"i"} } } }, -- punta de la trenza, con retraso
  frutera = { off = 11, tl = "B",
    breath = { { {7,13,"K"} }, { {7,14,"K"} } },
    -- brillo del pañuelo que baja por la diagonal clara (un paso cada 2 frames)
    sheen = { at = 4, IN = { 0, 2, 4 }, OUT = { 6, 8, 10 },
      steps = { { {14,1,"O"} }, { {12,2,"O"} }, { {10,3,"O"} } } } },
  panadero = { off = 6, tl = "A",
    breath = { { {15,14,"Q"} }, { {14,15,"Q"} } },     -- el pliegue del delantal se estira
    gaze = { at = 1, len = 3, set = { {9,9,"f"}, {10,9,"i"} } } },
  tejedora = { off = 13, tl = "B",
    breath = { { {9,13,"O"} }, { {7,14,"O"} } },
    -- brillo que baja por la aguja (2 frames por paso), se apaga en la mano y vuelve a la punta
    glint = { at = 0, steps = { { {23,6,"u"}, {22,7,"V"} }, { {23,6,"u"}, {21,8,"V"} }, { {23,6,"u"} } } } },
  -- jersey: el borde de la luz (K) se corre por la diagonal de 45°
  pescadero = { off = 4, tl = "A",
    breath = { { {10,14,"K"} }, { {9,15,"K"} }, { {8,16,"K"} } },
    glint = { at = 8, steps = { { {5,5,"o"} }, { {6,6,"o"} }, { {7,7,"o"} } } } },
}

-- farol del sereno: péndulo. Vidrio (2x3): el tono dorado pasa de la columna
-- izquierda a la derecha por la diagonal, siempre 3 px dorados (el farol no
-- cambia de brillo). Estados: 0 = dorado a la izquierda, 3 = a la derecha.
-- Base del sprite: izq L W L, der W W W.
local GLASS = {
  [0] = { {1,5,"L"} },
  [1] = { {1,5,"L"}, {1,6,"W"}, {2,6,"L"} },
  [2] = { {1,6,"W"}, {2,5,"L"}, {2,6,"L"} },
  [3] = { {1,4,"W"}, {1,6,"W"}, {2,4,"L"}, {2,5,"L"}, {2,6,"L"} },
}
-- Colgante y perilla: el contorno solo SUMA un píxel hacia el lado del
-- balanceo (se inclina), nunca borra. Ese píxel cae fuera de la silueta
-- estática, así que de noche recibe la misma luz que su vecino del contorno
-- (5.º y 6.º valor: celda del sprite de la que copia la luz; ver idleLightFix).
local HANG = { [1] = { {2,2,"c",1,2} }, [-1] = { {0,2,"c",1,2} } }   -- colgante
local KNOB = { [1] = { {3,8,"c",2,8} }, [-1] = { {0,8,"c",1,8} } }   -- perilla de abajo
-- Poses intermedias del vidrio de 2 frames, extremos de 4. En el extremo, el
-- colgante se corre con el vidrio y la perilla de abajo un frame después
-- (follow-through); vuelven en el mismo orden. Nunca hay dos cambios del
-- farol en el mismo frame salvo vidrio+colgante al llegar al extremo.
--             0  1  2  3  4  5  6  7  8  9 10 11 12 13 14 15
local LG = {   1, 1, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 3, 3, 2, 2 }
local LH = {   0, 0, 1, 1, 0, 0, 0, 0, 0, 0,-1,-1, 0, 0, 0, 0 }
local LK = {   0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0,-1,-1, 0, 0, 0 }

local pc = app.pixelColor

function idleRegister(key, img, x0, y0, rows, name, flip)
  local cfg = CFG[name]
  if not cfg then return end
  local SP = NPC_SPRITES[name]
  local pal = {}
  for k, v in pairs(NPC_PAL) do pal[k] = v end
  for k, v in pairs(SP.pal) do pal[k] = v end
  pal.Z = SP.pal.W2 or pal.W
  local hh, ww = #rows, #rows[1]
  local n = { key = key, img = img, x = x0, y = y0, ww = ww, flip = flip, name = name, cfg = cfg,
              pal = pal, rows = rows, snap = {} }
  for j = -2, hh + 1 do for i = -2, ww + 1 do
    local X, Y = x0 + i, y0 + j
    if X >= 0 and Y >= 0 and X < img.width and Y < img.height then n.snap[Y * img.width + X] = img:getPixel(X, Y) end
  end end
  table.insert(IDLE_NPCS, n)
end

-- color de fondo (las capas de abajo compuestas) para borrar un píxel del sprite
local function under(key, X, Y)
  local r, g, b = 0, 0, 0
  for _, im in ipairs(IDLE_LAYERS[key] and IDLE_LAYERS[key].below or {}) do
    local p = im:getPixel(X, Y)
    local a = pc.rgbaA(p) / 255
    if a > 0 then
      r = r * (1 - a) + pc.rgbaR(p) * a
      g = g * (1 - a) + pc.rgbaG(p) * a
      b = b * (1 - a) + pc.rgbaB(p) * a
    end
  end
  return pc.rgba(math.floor(r + 0.5), math.floor(g + 0.5), math.floor(b + 0.5), 255)
end

-- píxeles sumados fuera de la silueta en cada frame: { X, Y, Xvecino, Yvecino }
IDLE_EXTRA = {}

local function build(f)
  local img = nil
  local extra = {}
  IDLE_EXTRA[f] = extra
  for _, n in ipairs(IDLE_NPCS) do
    local L = n.img
    if not img then img = Image(L.width, L.height, ColorMode.RGB) end
    local Wd = L.width
    local above = IDLE_LAYERS[n.key] and IDLE_LAYERS[n.key].above or {}
    local function ok(X, Y)
      if X < 0 or Y < 0 or X >= Wd or Y >= L.height then return false end
      local s = n.snap[Y * Wd + X]
      if s == nil or L:getPixel(X, Y) ~= s then return false end
      for _, u in ipairs(above) do if pc.rgbaA(u:getPixel(X, Y)) > 0 then return false end end
      return true
    end
    local function apply(list)
      for _, e in ipairs(list or {}) do
        local i = n.flip and (n.ww - 1 - e[1]) or e[1]
        local X, Y = n.x + i, n.y + e[2]
        if ok(X, Y) then
          if e[3] == "." then
            img:drawPixel(X, Y, under(n.key, X, Y))
          else
            local c = n.pal[e[3]]
            img:drawPixel(X, Y, pc.rgba(c[1], c[2], c[3], 255))
            if e[4] then
              local si = n.flip and (n.ww - 1 - e[4]) or e[4]
              table.insert(extra, { X, Y, n.x + si, n.y + e[5] })
            end
          end
        end
      end
    end
    local cfg = n.cfg
    local ph = (f + cfg.off) % 16
    local function chain(steps, IN, OUT, p)
      for k, s in ipairs(steps) do if p >= IN[k] and p < OUT[k] then apply(s) end end
    end
    local T = TL[cfg.tl][#cfg.breath]
    chain(cfg.breath, T.IN, T.OUT, ph)
    -- gesto propio (ritmo distinto al de la respiración)
    if cfg.blink and f % 16 == cfg.blink.at then apply(cfg.blink.set) end
    if cfg.gaze and (f - cfg.gaze.at) % 16 < cfg.gaze.len then apply(cfg.gaze.set) end
    if cfg.flame then
      local s = cfg.flame.seq[(f - cfg.flame.at) % 16 + 1]
      if s == 1 then apply(cfg.flame.low) elseif s == 2 then apply(cfg.flame.high) end
    end
    if cfg.braid and ph >= cfg.braid.from and ph < cfg.braid.to then apply(cfg.braid.set) end
    if cfg.sheen then local s = cfg.sheen; chain(s.steps, s.IN, s.OUT, (f - s.at) % 16) end
    if cfg.glint then
      local k = (f - cfg.glint.at) % 16
      local s = cfg.glint.steps[k // 2 + 1]
      if s and k < 2 * #cfg.glint.steps then apply(s) end
    end
    if cfg.lantern then
      local p = (f + cfg.lantern.off) % 16 + 1
      apply(GLASS[LG[p]]); apply(HANG[LH[p]]); apply(KNOB[LK[p]])
    end
  end
  return img or Image(IDLE_W, IDLE_H, ColorMode.RGB)
end

function idleBuild(f) return build(f) end
-- HD: el mismo cambio por celda del arte, en bloques de SxS
function idleBuildHD(f, s)
  s = s or 2
  local b = build(f)
  local o = Image(b.width * s, b.height * s, ColorMode.RGB)
  for y = 0, b.height - 1 do for x = 0, b.width - 1 do
    local p = b:getPixel(x, y)
    if pc.rgbaA(p) > 0 then
      for yy = y * s, y * s + s - 1 do for xx = x * s, x * s + s - 1 do o:drawPixel(xx, yy, p) end end
    end
  end end
  return o
end

-- Luz de noche de los píxeles sumados fuera de la silueta: la capa de luz
-- (Multiplicar) y la de brillo (Suma) están modeladas con la silueta estática;
-- en el frame en que el sprite suma un píxel, ese píxel toma la luz de su
-- vecino del contorno (mismo color que el resto del borde iluminado). En los
-- frames en que no está, el fondo conserva su propia luz. s: celda HD.
function idleLightFix(img, f, s)
  s = s or 1
  local list = IDLE_EXTRA[f]
  if not list then build(f); list = IDLE_EXTRA[f] end
  for _, e in ipairs(list) do
    for dy = 0, s - 1 do for dx = 0, s - 1 do
      img:drawPixel(e[1] * s + dx, e[2] * s + dy, img:getPixel(e[3] * s + dx, e[4] * s + dy))
    end end
  end
end

-- depuración: lista cada cambio con la letra de origen y la de destino
-- (las coordenadas están en el sprite SIN espejar; n.rows llega ya espejado
-- cuando hay flip, así que la letra de origen se lee del sprite original)
function idleDump()
  for _, n in ipairs(IDLE_NPCS) do
    print(n.name, n.key, n.x, n.y, n.flip and "flip" or "")
    local function chk(tag, list)
      for _, e in ipairs(list or {}) do
        local SP = NPC_SPRITES[n.name]
        local r = SP.rows[e[2] + 1] or SP.ext
        local from = r:sub(e[1] + 1, e[1] + 1)
        print(string.format("  %s (%d,%d) %s->%s%s", tag, e[1], e[2], from, e[3], from == e[3] and "  !! sin cambio" or ""))
      end
    end
    local c = n.cfg
    for k, s in ipairs(c.breath) do chk("breath" .. k, s) end
    for _, k in ipairs({ "blink", "gaze", "braid" }) do if c[k] then chk(k, c[k].set) end end
    if c.flame then chk("flame-low", c.flame.low); chk("flame-high", c.flame.high) end
    if c.sheen then for _, s in ipairs(c.sheen.steps) do chk("sheen", s) end end
    if c.glint then for _, s in ipairs(c.glint.steps) do chk("glint", s) end end
    if c.lantern then
      for k = 0, 3 do chk("glass" .. k, GLASS[k]) end
      for _, k in ipairs({ 1, -1 }) do chk("hang" .. k, HANG[k]); chk("knob" .. k, KNOB[k]) end
    end
  end
end
