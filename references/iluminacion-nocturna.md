# Iluminación nocturna con profundidad

El usuario rechazó varias veces la luz por no ser físicamente creíble. Por ejemplo: "¿cómo una farola que está detrás de una casa ilumina el frente?", o una lámpara detrás de un árbol que iluminaba su cara delantera. El sistema de abajo resuelve eso. Está implementado en `assets/escena_referencia.lua` y conviene reutilizarlo en lugar de reinventarlo.

## Capas

- **Noche (luz), en modo multiplicar:** ambiente oscuro, más luna, más luz de los faroles en bandas. El vignette es opcional.
  - Si el ambiente es azul (`{62,77,112}`), la escena se lee como "noche de luna".
  - Si es oscuro neutro, se lee al estilo de Jarl.
- **Brillo, en modo suma:**
  - Halos de las fuentes, que se apagan en 3 o 4 pasos y no son discos planos.
  - Bloom de los vidrios.
  - Aporte de color, que corrige lo que el multiplicar no puede hacer (ver Color).
- **Sombras:** capa fija de sombras de luna. Su opacidad baja cerca de cada farol.

## Registro de geometría (lo hace el script al dibujar)

- `SURF[px]`: qué es cada píxel de una casa, con su casa: pared, vertiente delantera o vertiente trasera.
- `FOOT`: la huella en el suelo de cada casa. Las casas siempre tapan la luz.
- `OWN[px]`: el dueño de cada píxel de objeto, con `{shape="round"|"flat", cx, cy, r, base}`. Se llena solo cuando se pinta con `curOwner` puesto. Los troncos son su propio dueño, `flat`, y tienen la base de la copa.
- `BLOCK`: bloqueadores con altura `{x0,y0,x1,y1, hb=altura, lo=altura_baja, o=dueño, leak=fuga}`. Una copa deja pasar la luz por debajo (`lo≈8, hb≈26`). Una cerca deja pasar la mitad (`leak 0.5`).
- `EMIT[px]`: píxeles emisivos, como vidrios, llamas o ventanas. El multiplicar no los oscurece.

**Si se agrega cualquier objeto con altura, hay que registrarlo** en `OWN` y en `BLOCK`, y cada luz ignora su propio poste. Si se mueve un objeto, se mueven también su dueño y su bloqueador.

## Fuentes de luz

Cada luz es `{x, y_suelo, r, i, col, height, mountHouse, own, core, fl, ph}`.

**Cuánta luz llega a cada píxel** (`reach`):
- **Objeto redondo:** según hacia dónde mira la superficie, contra la dirección del farol.
- **Objeto plano:** recibe luz de frente si el farol está al sur, y por arriba (×0.35) si el farol es más alto que el objeto.
- **Pared:** solo la iluminan las luces que están al sur de ella o las que están montadas en la misma casa.
- **Techo:** cada vertiente recibe luz según la pendiente (×0.45).
- **Luces montadas** (ventanas, farolitos de pared): nunca iluminan techos ni lo que está detrás de su pared.

**Oclusión** (`blocked`):
- Se corta el rayo entre el farol y el punto con cada bloqueador (Liang–Barsky).
- Un objeto tapa si el rayo, al cruzarlo, pasa por debajo de su altura.
- El resultado se guarda en caché por luz y por píxel.

**Profundidad de halos y luciérnagas:** un halo solo se dibuja sobre lo que está en su misma profundidad o detrás. Una luciérnaga detrás de un objeto más cercano no se dibuja.

## Charcos de luz (lo que costó más)

- **Centrar la luz en el pie del poste,** no en la cabeza. La luz cae desde arriba.
- **Hacer caer cada luz de forma continua,** algo como `f^2`. **Cuantizar en bandas una sola vez sobre la suma** de todas las luces, no luz por luz: así se evita la diana.
  - Bandas que funcionaron: `{0.07, 0.14, 0.23, 0.34, 0.47, 0.61, 0.75, 0.88}`.
  - El primer escalón tiene que ser chico, para que el borde se desvanezca.
- **Hacer ondular el borde ±10 %** con ruido suave de baja frecuencia, para que no sea un círculo perfecto.
- **Sumar un núcleo** al pie del poste, de unos 9 px con peso 0.6, para que el charco tenga un centro.
- **No agrandar mucho los charcos.** Con radio 44 se fundían entre sí y "lavaban" la noche. Hace falta que entre farol y farol vuelva la oscuridad.
- **Las ventanas** proyectan un lóbulo por ventana delante de la pared, no una franja continua, que se leía como "zócalo iluminado".
- **Una luz débil sobre un material claro y no sobre los demás se lee como una caja.** Dar a la luz suficiente intensidad y un aporte aditivo, para que tiña todos los materiales por igual.

## Color

- **Multiplicar no puede agregar un matiz que el material no tiene.** El blanco sobre un pasto amarillo deja el pasto lima, y se lee "radiactivo".
- La solución es multiplicar con un color algo corrido y sumar en Brillo un aporte del matiz de la luz, con la misma banda.
  - Luz fría: `LAMPC {172,202,244}` y aporte `{12,24,56}`.
  - Luz cálida de mano: `{255,196,132}` y aporte `{30,14,0}`.
- **La luz en el suelo tiene que leerse como la misma luz que sale del vidrio.**
- Las ventanas usan una vela cálida (`{250,210,164}`).
- **Materiales claros lejos de la luz** (copas ocre, troncos de abedul): de noche se leen como fuentes de luz. Bajarles valor y saturación, o darles menos luna.

## Luna y sombras

- **Toda sombra fija necesita su luz.** Si hay sombras hacia abajo a la derecha, tiene que haber una luna fría y tenue desde arriba a la izquierda que ilumine más lo que mira al cielo.
  - Valores de partida: vertiente trasera ×1.75, vertiente delantera ×0.65, borde de las copas ×1.5 y troncos ×0.1.
  - Techos y copas tienen que quedar a un nivel parecido, porque reciben el mismo cielo.
- **Cerca de un farol, la sombra de luna se apaga** (`MFADE`). Para calcularlo se usa la luz que llegaría sin tapar objetos, porque la sombra de luna queda justo detrás del objeto, donde la luz real vale 0.
- **Los objetos dentro de un charco proyectan sombra hacia el lado opuesto al farol.**
  - Largo: `min(22, max(h·1.3, d·h/(H−h)))`.
  - Oscurecimiento: uno o dos escalones (×0.8 o ×0.66) por debajo de su entorno, para que se lea la forma.
- **La sombra de un personaje es blanda y alargada,** pegada a los pies y opuesta a su farol. Nunca es un rectángulo ni una raya de 1 px.

## Luz HD (alternativa, estilo Jarl o Children of Morta)

- El arte se mantiene en píxel y la luz se calcula a la resolución de pantalla (por ejemplo, 1280×720 para 320×180 a 4x), con degradado continuo y sin bandas, más bloom.
- En Aseprite, un sprite tiene una sola resolución. Por eso se usan dos archivos: la fuente en píxel, que es la que se edita, y un compuesto HD generado por script, con la base escalada a 4x sin suavizado.
- La geometría de profundidad se consulta en la resolución base.
- Exportar en WebP o PNG, no GIF.
- Para pasarlo a Godot, sirven el mapa de luz por fuente, las normales, la emisión y un JSON de luces y oclusores. Los `LightOccluder2D` de Godot tienen altura infinita: los objetos bajos no deberían proyectar sombra de farol.
- Implementación que funcionó (`pueblo_noche_hd.lua`, unos 33 s para 16 frames a 1280×720):
  - Compone las capas de día con `drawImage` y las escala x4.
  - Acumula cada luz recorriendo solo su caja en píxeles HD, con ondulación continua y cacheada, y `reach` consultado en el píxel base.
  - Mezcla con saturación suave `a = 1 − e^(−1.35·A)`, en lugar de bandas.
  - El bloom son halos ×2.2 de ancho con caída `(1−d)^2.2·0.8 + (1−d)^8·1.6`, enmascarados por profundidad.
  - Estilo Jarl: faroles `{255,168,88}` con aporte `{46,20,0}`, vidrio cálido y ambiente `{40,44,56}`.
