
---------------------------------------------------------------------------
-- VERSIÓN HD: el arte queda en píxel (escalado sin suavizado hasta 1280x720)
-- y la luz se calcula a 1280x720, continua, sin bandas, con bloom. Faroles cálidos
-- como antorchas y ambiente oscuro casi neutro. La geometría de profundidad
-- (OWN, SURF, BLOCK, reach) se consulta en la resolución base.
---------------------------------------------------------------------------
local S = 4 // (SCALE or 1)   -- la salida HD es siempre 1280x720
local W4, H4 = W * S, H * S
local function newImg4() return Image(W4, H4, ColorMode.RGB) end

-- Base de color: las capas de día compuestas y escaladas x4
local base = newImg()
for _, im in ipairs({ suelo, agua, sombrasCapa, edif, props, arboles, pj }) do
  base:drawImage(im, Point(0, 0))
end
local function upscale(img)
  local o = newImg4()
  for y = 0, H - 1 do
    for x = 0, W - 1 do
      local p = img:getPixel(x, y)
      if pc.rgbaA(p) > 0 then
        for yy = y * S, y * S + S - 1 do
          for xx = x * S, x * S + S - 1 do o:drawPixel(xx, yy, p) end
        end
      end
    end
  end
  return o
end
local base4 = upscale(base)

-- Ambiente: oscuro casi neutro (apenas frío) y una luna muy tenue
local ambient = {72, 78, 94}
local MOONC = {30, 36, 52}

-- Ondulación del borde de cada charco, continua y cacheada por píxel HD
local WOB4 = {}
for li = 1, #lights do WOB4[li] = {} end
local function wobble4(li, X, Y, xc, yc)
  local hidx = Y * W4 + X
  local v = WOB4[li][hidx]
  if v == nil then
    local L = lights[li]
    local wa = L.wa or 0.2
    v = 1 - wa / 2 + wa * vnoise(xc, yc * 1.25, L.ws or 11, 40 + li)
    WOB4[li][hidx] = v
  end
  return v
end

-- Acumula la luz de todas las fuentes recorriendo solo la caja de cada una
local function accumulate(live)
  local A, R, G, B, SR, SG, SB, SH = {}, {}, {}, {}, {}, {}, {}, {}
  for li, L in ipairs(live) do
    local L0 = lights[li]
    local Rmax = L[3] * (1 + L.wa / 2) * 1.7   -- margen por xs/fan
    local x0 = max(0, floor((L[1] - Rmax) * S)); local x1 = min(W4 - 1, floor((L[1] + Rmax) * S))
    local yTop = L[2] - Rmax - 70 * (SCALE or 1)                 -- techos y copas se miden desde su base
    local y0 = max(0, floor(yTop * S)); local y1 = min(H4 - 1, floor((L[2] + Rmax) * S))
    for Y = y0, y1 do
      local by = Y // S
      local yc = (Y + 0.5) / S
      for X = x0, x1 do
        local bx = X // S
        local xc = (X + 0.5) / S
        local idx = by * W + bx
        local o, s = OWN[idx], SURF[idx]
        local gx, gy
        if o then gx, gy = xc, o.base
        elseif s and s % 10 ~= WALL then gx, gy = xc, by + houses[s // 10].wallH
        else gx, gy = xc, yc end
        local xs = L.xs
        if L.fan then xs = xs * (1 + L.fan[1] * clamp(1 - (gy - L.fan[2]) / L.fan[3], 0, 1)) end
        local dx, dy = (gx - L[1]) * xs, (gy - L[2]) * L.ys
        local d2 = dx * dx + dy * dy
        local Rw = L[3] * wobble4(li, X, Y, xc, yc)
        if d2 < Rw * Rw then
          local r0 = reachCached(li, bx, by)
          local d = sqrt(d2)
          local k = L[4] * (1 - d / Rw) ^ L.p
          if L.core then
            local fc = 1 - d / (L.core[1] * wobble4(li, X, Y, xc, yc))
            if fc > 0 then k = k + L.core[2] * L.k * fc end
          end
          local hidx = Y * W4 + X
          if r0 < 1 and L.cast and not o and not s then
            SH[hidx] = (SH[hidx] or 0) + k * (1 - r0)
          end
          if r0 > 0 then
            k = k * r0
            A[hidx] = (A[hidx] or 0) + k
            R[hidx] = (R[hidx] or 0) + L[5][1] * k
            G[hidx] = (G[hidx] or 0) + L[5][2] * k
            B[hidx] = (B[hidx] or 0) + L[5][3] * k
            if L.spill then
              SR[hidx] = (SR[hidx] or 0) + L.spill[1] * k
              SG[hidx] = (SG[hidx] or 0) + L.spill[2] * k
              SB[hidx] = (SB[hidx] or 0) + L.spill[3] * k
            end
          end
        end
      end
    end
  end
  return A, R, G, B, SR, SG, SB, SH
end

-- Fondo de la noche por píxel HD (ambiente + luna + viñeta), fijo entre frames
local NIGHT0 = {}
for Y = 0, H4 - 1 do
  local by = Y // S
  local ey = ((Y + 0.5) / S - H / 2) / (H / 2)
  for X = 0, W4 - 1 do
    local bx = X // S
    local ex = ((X + 0.5) / S - W / 2) / (W / 2)
    local v = 1 - 0.28 * clamp(ex * ex * 0.55 + ey * ey * 0.75, 0, 1)
    local m = MOON[by * W + bx]
    NIGHT0[Y * W4 + X] = { (ambient[1] + MOONC[1] * m) * v, (ambient[2] + MOONC[2] * m) * v, (ambient[3] + MOONC[3] * m) * v }
  end
end

local SPILL4 = {}
local function buildNocheHD(f)
  local img = newImg4()
  local A, R, G, B, SR, SG, SB, SH = accumulate(liveLights(f))
  SPILL4[f] = { SR, SG, SB }
  for Y = 0, H4 - 1 do
    local by = Y // S
    for X = 0, W4 - 1 do
      local hidx = Y * W4 + X
      local idx = by * W + X // S
      local c
      if EMIT[idx] then
        c = {255, 255, 255}
      else
        local n = NIGHT0[hidx]
        c = { n[1], n[2], n[3] }
        local shd = SH[hidx]
        if shd then local k = 1 - 0.35 * clamp(shd, 0, 1); c[1], c[2], c[3] = c[1] * k, c[2] * k, c[3] * k end
        local a0 = A[hidx]
        if a0 and a0 > 0 then
          local a = 0.78 * (1 - math.exp(-1.0 * a0))  -- saturación suave, sin escalones; tope 0.78
          c[1] = c[1] * (1 - a) + R[hidx] / a0 * a
          c[2] = c[2] * (1 - a) + G[hidx] / a0 * a
          c[3] = c[3] * (1 - a) + B[hidx] / a0 * a
        end
      end
      img:drawPixel(X, Y, C(c))
    end
  end
  if idleLightFix then idleLightFix(img, f, S) end
  return img
end

-- Brillo: halos continuos (bloom) enmascarados por profundidad + aporte de color
local function buildBrilloHD(f)
  local img = newImg4()
  local sp = SPILL4[f] or { {}, {}, {} }
  local SR, SG, SB = {}, {}, {}
  for k, v in pairs(sp[1]) do SR[k] = v end
  for k, v in pairs(sp[2]) do SG[k] = v end
  for k, v in pairs(sp[3]) do SB[k] = v end
  for _, g in ipairs(glows) do
    local kf = flicker(f, g[5], g[6])
    local r = g[3] * 2.2 * (1 + (kf - 1) * 0.6)    -- bloom más ancho que el halo en píxel
    local inten = g[4] * kf * 0.6
    local x0, x1 = max(0, floor((g[1] - r) * S)), min(W4 - 1, floor((g[1] + r) * S))
    local y0, y1 = max(0, floor((g[2] - r) * S)), min(H4 - 1, floor((g[2] + r) * S))
    for Y = y0, y1 do
      local yc = (Y + 0.5) / S
      for X = x0, x1 do
        local xc = (X + 0.5) / S
        local dx, dy = xc - g[1], yc - g[2]
        local d = sqrt(dx * dx + dy * dy) / r
        if d < 1 then
          local dep = depthAt(X // S, Y // S)
          if not (dep and dep > g[7]) then
            local w = inten * ((1 - d) ^ 2.2 * 0.8 + (1 - d) ^ 8 * 1.6)
            local hidx = Y * W4 + X
            SR[hidx] = (SR[hidx] or 0) + g[8][1] * w
            SG[hidx] = (SG[hidx] or 0) + g[8][2] * w
            SB[hidx] = (SB[hidx] or 0) + g[8][3] * w
          end
        end
      end
    end
  end
  for hidx, r in pairs(SR) do
    local gg, bb = SG[hidx] or 0, SB[hidx] or 0
    if r + gg + bb > 0.5 then img:drawPixel(hidx % W4, hidx // W4, C({ r, gg, bb })) end
  end
  -- Reflejo de faroles en el agua (cálido): REFL lista los puntos de cada escena
  for _, rf in ipairs(REFL or {}) do for k = 0, 3 do
    local sway = 1.5 * math.sin(TAU * (f / NF) * 2 + k * 1.2)
    local xa, xb = floor((rf[1] - k + sway) * S), floor((rf[1] + 5 - k + sway) * S) - 1
    for X = xa, xb do
      for Y = (rf[2] + k * 2) * S, (rf[2] + k * 2) * S + S - 1 do
        local t = 1 - math.abs((X - (xa + xb) / 2) / ((xb - xa) / 2 + 1))
        img:drawPixel(X, Y, C({ 96 * t, 56 * t, 20 * t }))
      end
    end
  end
  end
  if idleLightFix then idleLightFix(img, f, S) end
  return img
end

local function buildLuciHD(f) return upscale(buildLuci(f)) end

local spr = Sprite(W4, H4, ColorMode.RGB)
local default = spr.layers[1]
for _ = 2, NF do spr:newEmptyFrame() end
for i = 1, NF do spr.frames[i].duration = FRAME_MS / 1000 end
local function newLayer(name, blend)
  local layer = spr:newLayer()
  layer.name = name
  if blend then layer.blendMode = blend end
  return layer
end
local lb = newLayer("Base (pixel x4)")
for f = 1, NF do spr:newCel(lb, f, base4, Point(0, 0)) end
-- capas animadas propias de la escena (agua de una fuente, etc.), bajo la luz
for _, a in ipairs(ANIM_LAYERS or {}) do
  local la = newLayer(a[1])
  -- a[4]: constructor propio en HD (dibuja medios píxeles reales en vez de bloques)
  for f = 1, NF do spr:newCel(la, f, a[4] and a[4](f - 1, S) or upscale(a[2](f - 1)), Point(0, 0)) end
end
local ln = newLayer("Luz HD", BlendMode.MULTIPLY)
for f = 1, NF do spr:newCel(ln, f, buildNocheHD(f - 1), Point(0, 0)) end
local lg = newLayer("Bloom HD", BlendMode.ADDITION)
for f = 1, NF do spr:newCel(lg, f, buildBrilloHD(f - 1), Point(0, 0)) end
local ll = newLayer("Luciernagas")
for f = 1, NF do spr:newCel(ll, f, buildLuciHD(f - 1), Point(0, 0)) end
spr:deleteLayer(default)
spr:saveAs(out .. "/" .. (SCENE or "pueblo_noche") .. "_hd.aseprite")
