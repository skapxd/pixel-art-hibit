import sys
# Agrega NPC dibujados a mano (con las proporciones del protagonista: cabeza
# grande, ojos de 2 px con brillo, contorno azul noche afuera y marrón adentro).
# Un NPC con spr = "<nombre>" usa su sprite; los demás siguen con la plantilla.
p = sys.argv[1]
s = open(p).read()
if 'NPC_SPRITES' in s:
    print('ya estaba'); sys.exit()

def rep(a, b):
    global s
    assert s.count(a) == 1, a[:80]
    s = s.replace(a, b)

SPR = r'''
  -- Sprites a mano. lantern = { x, y } del vidrio del farol dentro del sprite.
  -- Paleta común: c contorno, b línea interior, g/h piel, f blanco del ojo.
  local NPC_PAL = { c = {16,24,41}, b = {49,16,0}, g = {255,205,156}, h = {213,139,115}, f = {255,255,222},
    a = {131,74,16}, e = {164,115,0}, Y = {238,189,0}, L = {255,206,110}, W = {255,248,214} }
  NPC_SPRITES = {
    -- Sereno: hombre mayor de capote azul y sombrero de ala, bigote canoso, ojos
    -- entrecerrados de sueño. Lleva el farol colgado de una pértiga con gancho.
    sereno = { lantern = { 1, 5 }, fx = 2, pal = {
        N = {92,108,168}, n = {52,62,110}, m = {139,24,32}, l = {204,64,56}, w = {150,150,164}, W2 = {226,226,220},
        r = {236,150,128}, K = {92,92,112}, k = {58,58,76} },
      rows = {
        ".baaab..............",
        ".b..ab..............",
        ".c..ab..............",
        "ccc.ab..............",
        "cLWcab....cccccc....",
        "cWWcab...cNNnnnnc...",
        "cLWcab...cNnnnnnc...",
        "ccccab...cmmmmmmc...",
        ".cc.abcnnNnnnnnnnnc.",
        "....ab.cbhhhhhhhbcc.",
        "....ab.cwgccggccgwc.",
        "....ab.cwrgghhggrwc.",
        "....ab.cwgZZwwZZgwc.",
        "....ab..cgwZZZZwgc..",
        "....ab..ccbhhhhbcc..",
        "....ab.cmllllllllmc.",
        "....abcNNcnnYnncNnc.",
        "...cghcNNcnnnnncNnc.",
        "....abcNncnnYnnccghc",
        "....ab.cbaaaYaaabcc.",
        "....ab.cNnnnYnnnnc..",
        "....ab.cNnnncnnnnc..",
        "....ab.cNnnnbnnnnnc.",
        "....ab.cNnnnbnnnnnc.",
        "....ab.cccccccccccc.",
        "....ab..cKkc.cKkc...",
        "....ab..caac.caac...",
        "....ab.caaabcaaabc..",
        "....cc.cccccccccc...",
      } },
    -- Vecina: pañuelo rojo de lunares anudado bajo el mentón, mejillas
    -- coloradas, blusa clara, delantal y canasta de pan y manzanas al brazo.
    vecina = { pal = {
        S = {204,58,64}, s = {138,32,48}, k = {246,150,140}, i = {110,70,40}, m = {176,60,60},
        J = {240,226,200}, j = {197,180,156}, A = {240,236,226}, q = {196,190,180},
        P = {150,84,96}, p = {104,52,70}, B = {232,172,92}, R = {214,52,52}, E = {214,164,84} },
      rows = {
        "....cccccc........",
        "...cSSfSSSc.......",
        "..cSfSSSSfSc......",
        "..cSSSSfSSSSc.....",
        ".cSSfSSSSSfSc.....",
        ".csSSSSSSSSsc.....",
        ".cssbaaaaabssc....",
        ".csbgggggggbsc....",
        ".csgccgggccgsc....",
        ".csgfigggifgsc....",
        ".cskggghgggksc....",
        ".csshgbmbghssc....",
        "..csbhhhhhbsc.....",
        "....cSSsSSc.......",
        "..cJJjSsSjJJc.cc..",
        ".cJjcAAAAAcJjc..c.",
        ".cJcAAAAAAccBBRRBc",
        "cgcPAAAAAPccEeEeEc",
        ".cPPAAqAAPPceEeEec",
        ".cpPAAqAAPpc.cccc.",
        ".cpPAAqAAAPpc.....",
        "cpPPAAqAAAPPpc....",
        "cpPPAAAAAAPPpc....",
        "cpPPqqqqqqPPpc....",
        "cpPPPPPPPPPPpc....",
        "cccccccccccccc....",
        "...cbac..cbac.....",
        "...cccc..cccc.....",
      } },
  }
'''

rep('''  for _, n in ipairs(NPCS or {}) do
    local x, y = n[1], n[2]
    local rows = {}
    for i, r in ipairs(BASE) do rows[i] = r end''', SPR + '''  for _, n in ipairs(NPCS or {}) do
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
    for i, r in ipairs(BASE) do rows[i] = r end''')
rep('''      for k = 1, (n.rod[3] or 6) * S do setc(pj, hx + dx, y + 13 + dy + k, {210,214,214}, 150) end
    end
    curOwner = nil
  end
end''', '''      for k = 1, (n.rod[3] or 6) * S do setc(pj, hx + dx, y + 13 + dy + k, {210,214,214}, 150) end
    end
    curOwner = nil
    end
    ::continue::
  end
end''')
# la luz del farol sale de donde está el vidrio (alto, en la pértiga del sereno)
rep('''  table.insert(lights, { n.lx, n.feet - 1, 24 * S, 1.0, {255,196,132}, 0.12, 1.3 + ni, nil, 12, n.feet,''',
    '''  table.insert(lights, { n.lx, n.feet - 1, 24 * S, 1.0, {255,196,132}, 0.12, 1.3 + ni, nil, n.lh or 12, n.feet,''')
rep('''  table.insert(glows, { n.lx, n[2] + 16, 6 * S, 0.8, 0.2, 1.3 + ni, n.feet, {70, 48, 22} })''',
    '''  table.insert(glows, { n.lx, n.ly or (n[2] + 16), 6 * S, 0.8, 0.2, 1.3 + ni, n.feet, {70, 48, 22} })''')
rep('for _, n in ipairs(NPCS or {}) do contactShadow(n[1] + 7, n.feet, 6) end',
    'for _, n in ipairs(NPCS or {}) do contactShadow(n.fx or (n[1] + 7), n.feet, 6) end')
open(p, 'w').write(s)
print('ok')
