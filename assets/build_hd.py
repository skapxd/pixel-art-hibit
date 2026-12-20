# Genera <escena>_hd.lua a partir de <escena>.lua + hd_tail.lua (luz HD).
# Uso: python3 build_hd.py [escena]   (por defecto pueblo_noche)
import os, sys
SC = sys.argv[1] if len(sys.argv) > 1 else 'pueblo_noche'
D = os.path.dirname(os.path.abspath(__file__))
s = open(os.path.join(D, SC + '.lua')).read()
SEP = '---------------------------------------------------------------------------\n'
cut = s.index(SEP + '-- Capa: Noche (mapa de luz')
a = s.index(SEP + '-- Capa: Luciérnagas'); b = s.index(SEP + '-- Armar el sprite')
head, luci = s[:cut], s[a:b]
for x, y in [("W = {240,246,255}, L = {196,212,238}", "W = {255,242,206}, L = {255,198,120}"),
             ("local LAMPC = {172, 202, 244}", "local LAMPC = {255, 168, 88}"),
             ("local LSPILL = {12, 24, 56}", "local LSPILL = {46, 20, 0}"),
             ("0.22, ph, l[2], {46, 54, 76} }", "0.22, ph, l[2], {120, 66, 22} }"),
             # Titileo casi imperceptible: una sola respiración lenta por vuelta de la
             # animación y a un cuarto de la amplitud. El parpadeo rápido cansa la vista.
             ("  return 1 + fl * (0.6 * math.sin(TAU * 2 * t + ph) + 0.4 * math.sin(TAU * 5 * t + ph * 2.3))",
              "  return 1 + fl * 0.25 * math.sin(TAU * t + ph)")]:
    assert head.count(x) == 1, x
    head = head.replace(x, y)
head = '-- GENERADO por build_hd.py: no editar a mano. Versión HD (luz continua, faroles cálidos).\n' + head
open(os.path.join(D, SC + '_hd.lua'), 'w').write(head + luci + open(os.path.join(D, 'hd_tail.lua')).read())
