# Aseprite por script Lua

## Ejecutar

```bash
ASE=/Applications/Aseprite.app/Contents/MacOS/aseprite
"$ASE" -b --script-param out="$PWD" --script escena.lua           # genera escena.aseprite
"$ASE" -b escena.aseprite --scale 3 --save-as escena_x3.gif        # animación
"$ASE" -b escena.aseprite --frame-range 0,0 --save-as escena.png   # frame 0
"$ASE" -b escena.aseprite --frame-range 0,0 --scale 4 --save-as escena_x4.png
```

Recortes para revisar:

```bash
# de día: solo capas de color, sin la noche
"$ASE" -b escena.aseprite --frame-range 0,0 --layer Suelo --layer Sombras --layer Edificios --layer Props \
  --scale 8 --crop X,Y,W,H --save-as recorte_dia.png
# de noche: todas las capas
"$ASE" -b escena.aseprite --frame-range 0,0 --scale 8 --crop X,Y,W,H --save-as recorte_noche.png
```

- **Poner `--scale` antes de `--crop`.** El recorte se mide en píxeles ya escalados: para un recorte centrado en (x, y) a escala 8, usar X = 8·x − W/2. Con `--crop` primero, la salida sale diminuta.
- Las rutas con espacios van entre comillas.
- Para comparar el parpadeo, exportar dos frames distintos, por ejemplo `--frame-range 0,0` y `--frame-range 8,8`.
- **Los GIF tienen 256 colores.** Los degradados suaves (luz HD, bloom) se ven en bandas en un GIF. Para esos casos, exportar WebP animado (`--save-as x.webp`) o una secuencia de PNG.
- **Cuidar el tiempo de render:** unos 5 a 10 s para 320×180 con 16 frames. Si pasa de unos 60 s, hay que cachear cálculos, como la oclusión por luz y por píxel.

## API usada

- `Sprite(W, H, ColorMode.RGB)` e `Image(W, H, ColorMode.RGB)`.
- Para pintar: `img:drawPixel(x, y, app.pixelColor.rgba(r, g, b, a))`.
- Capas: `spr:newLayer()`, con `layer.name` y `layer.blendMode` (`BlendMode.MULTIPLY` para la luz y `BlendMode.ADDITION` para el brillo). `spr:deleteLayer(l)` borra la capa por defecto.
- Frames: `spr:newEmptyFrame()`, `spr.frames[i].duration = 0.1`, `spr:newCel(layer, frame, img, Point(0, 0))`.
- Guardar: `spr:saveAs(app.params.out .. "/escena.aseprite")`.
- Python no tiene PIL en esta máquina, así que todo se dibuja en Lua. Para medir valores de color, agregar un modo de depuración al script o leer píxeles con `img:getPixel`.

## Estructura del script

El orden de capas que funcionó, de abajo hacia arriba:
1. Suelo
2. Agua
3. Sombras (sombras fijas de luna)
4. Edificios
5. Props
6. Arboles
7. Personaje
8. Noche (luz): multiplicar, animada
9. Niebla
10. Brillo: suma, animada (halos, bloom y aporte de color frío o cálido)
11. Luciérnagas: animada

Escribir helpers comunes:
- `set` y `setc` (pintan y registran el dueño del píxel).
- `shade(c, k)`.
- `hash(ix, iy, seed)` y `vnoise` para variación determinista. **Nunca usar `math.random` sin semilla**: los renders tienen que ser reproducibles para comparar rondas.
- `ellipse`, `line`, `sprite(img, x, y, filas, paleta)` para sprites chicos escritos como texto.

**Animación en loop:** 16 frames de 100 ms. Todo lo que varía usa `sin(2π·f/16 + fase)`, con frecuencias enteras, para que el frame 16 empalme con el 0. Las luces fijas casi no deben moverse: una respiración lenta por vuelta y de baja amplitud. El parpadeo rápido cansa a quien mira la escena un rato. El movimiento vivo va en las luciérnagas y el agua.

Hacer siempre una copia de respaldo del script antes de una ronda de cambios grandes.

## Versión HD derivada

`assets/build_hd.py` genera `pueblo_noche_hd.lua` a partir del script de la escena: toma todo hasta la capa Noche y el bloque de luciérnagas, cambia los colores a faroles cálidos y le pega `hd_tail.lua` (los tres archivos van en la misma carpeta que el script). Así la escena se edita en un solo archivo y la versión HD se regenera con `python3 build_hd.py`. Los cortes se hacen por los encabezados de sección (`-- Capa: Noche (mapa de luz`, `-- Capa: Luciérnagas`, `-- Armar el sprite`), así que hay que conservarlos.

## Escenas vecinas (tiles del mismo mapa)

Cada zona es un script propio de 320×180. Para que dos zonas empalmen:

- **Coordenadas globales en el ruido.** Cada escena define su desplazamiento (el mercado está arriba del pueblo: `OY = -180`) y envuelve `vnoise` para sumarlo. Así el pasto y los bordes de los caminos siguen el mismo dibujo al cruzar el borde.
- **El camino que cruza el borde usa las mismas fórmulas en las dos escenas,** evaluadas en coordenadas globales (en el mercado, el camino sur es el camino norte del pueblo con `yv = y + OY`). Lejos del borde puede abrirse o cambiar.
- **Verificar el empalme:** exportar las dos de día a x4 y apilarlas en una imagen (mercado arriba, pueblo abajo). Mirar el borde ampliado.
- **Nada importante pegado al borde:** un objeto cortado por el borde tendría que dibujarse también en la escena vecina.

`build_hd.py` recibe la escena (`python3 build_hd.py mercado_noche`) y `hd_tail.lua` lee de la escena `SCENE` (nombre del archivo de salida), `REFL` (puntos de reflejo de faroles en el agua) y `ANIM_LAYERS` (capas animadas propias, como el agua de una fuente, que van bajo la luz).

**Límite de Lua:** como mucho 200 variables `local` en el cuerpo principal. La versión HD suma las del final, así que una escena grande lo pasa ("too many local variables"). Encerrar en `do ... end` lo que solo se usa en una sección (mercadería, puestos, lajas).

## Mapa combinado animado (MP4)

`assets/mapa_video.lua` arma los 16 frames del mapa entero en 4K (3840×2160): el plano general (`plano4.png`, ×4 y atenuado) con cada escena encima en su celda de 1280×720. De día usa el `.aseprite` normal sin las capas de noche, ampliado ×2; de noche usa el `_hd.aseprite`. También guarda los frames HD de cada escena por separado.

```bash
aseprite -b --script-param s=<carpeta escenas> --script-param o=<carpeta frames> --script-param plan=plano4.png --script mapa_video.lua
```

Después, con ffmpeg (10 fps, ampliado sin suavizar):
- un tramo por loop: `ffmpeg -stream_loop N -framerate 10 -i f/mapa_noche_%02d.png -vf "scale=3840:2160:flags=neighbor,format=yuv420p" -r 30 -c:v libx264 -crf 16 seg.mp4` (las escenas sueltas de 1280×720 se amplían ×3 con el mismo filtro);
- se unen con `ffmpeg -f concat -i list.txt -c copy mapa_animado.mp4`.

El orden que el usuario vio: mapa de día, mapa de noche, y cada escena de noche a pantalla completa. Los PNG estáticos `mapa_dia.png` / `mapa_noche.png` (1920×1080) salen del frame 0.
