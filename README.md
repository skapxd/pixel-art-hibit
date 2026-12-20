# pixel-art-hibit

Skill de Claude Code para generar y corregir escenas de pixel art hi-bit top-down (vista 3/4) en Aseprite con scripts Lua: estilo limpio, materiales, formas orgánicas, iluminación nocturna con profundidad, animación subpíxel en loop y un flujo programador/crítico para iterar.

## Instalación

```bash
git clone https://github.com/skapxd/pixel-art-hibit ~/.claude/skills/pixel-art-hibit
```

Claude Code la carga sola; se activa cuando pides crear o arreglar una escena de pixel art.

## Contenido

- `SKILL.md`: flujo de trabajo y reglas principales.
- `references/`: estilo y materiales, formas orgánicas, iluminación nocturna, subpíxel, planificación del mapa, API de Aseprite, errores conocidos y el flujo programador/crítico.
- `assets/`: escenas completas de ejemplo (pueblo, mercado, molino), NPC y su animación en espera, generador HD, plano del pueblo y armado del mapa animado en MP4.

## Requisitos

- [Aseprite](https://www.aseprite.org/) (se usa su CLI: `aseprite -b --script ...`).
- Python 3 para `build_hd.py`, y ffmpeg para el video del mapa.
- Las escenas leen un `personaje.png` (sprite del protagonista) desde la carpeta de salida; no viene en el repo, pon el tuyo.

## Licencia

MIT. Ver `LICENSE`.
