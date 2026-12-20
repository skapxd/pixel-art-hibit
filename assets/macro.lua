local S, out = app.params.s, app.params.out
for _, mode in ipairs({"dia", "noche"}) do
  local k = 2                                   -- escenas al doble: 640x360 cada una
  local TW, TH = 320 * k, 180 * k
  local plan = Image{fromFile = S .. "/plano4.png"}
  if k > 1 then plan:resize(plan.width * k, plan.height * k) end
  local o = Image(3 * TW, 3 * TH, ColorMode.RGB)
  o:drawImage(plan, Point(0, 0))
  -- las zonas solo planeadas van atenuadas para distinguirlas de las hechas
  for y = 0, o.height - 1 do for x = 0, o.width - 1 do
    local c = o:getPixel(x, y)
    local r, g, b = app.pixelColor.rgbaR(c), app.pixelColor.rgbaG(c), app.pixelColor.rgbaB(c)
    local l = (r + g + b) / 3
    if mode == "noche" then r, g, b = r * 0.35, g * 0.38, b * 0.5 else r, g, b = (r + l) / 2 * 0.8, (g + l) / 2 * 0.8, (b + l) / 2 * 0.8 end
    o:drawPixel(x, y, app.pixelColor.rgba(math.floor(r), math.floor(g), math.floor(b), 255))
  end end
  for _, t in ipairs({ {"A2", 0, 1, "molino_noche"}, {"B2", 1, 1, "mercado_noche"}, {"B3", 1, 2, "pueblo_noche"} }) do
    local img
    if mode == "dia" then img = Image{fromFile = S .. "/d_" .. t[1] .. ".png"}
    else img = Image{fromFile = out .. "/" .. t[4] .. "_hd.png"}; img:resize(TW, TH) end
    o:drawImage(img, Point(t[2] * TW, t[3] * TH))
  end
  -- (ya sale a 1920x1080)
  o:saveAs(out .. "/mapa_" .. mode .. ".png")
end
