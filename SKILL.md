---
name: pixel-art-hibit
description: Cómo generar y corregir escenas de pixel art hi-bit top-down (vista 3/4) en Aseprite con scripts Lua — estilo limpio, materiales (tejas, piedra, madera, follaje, pasto), formas orgánicas, iluminación nocturna con profundidad (faroles, ventanas, luna, sombras, halos), animación en loop y el flujo programador/crítico para iterar. Úsala SIEMPRE que haya que crear, ampliar o arreglar una zona del mapa o una escena en pixel art (pueblo, bosque, plaza, interior, costa…), dibujar props o edificios en ese estilo, ajustar su luz, o cuando el usuario diga que algo "se ve raro", "artificial", "muy recto", "sucio" o "no respeta la profundidad" en una escena de pixel art, aunque no mencione Aseprite ni hi-bit.
---

# Pixel art hi-bit top-down con Aseprite

Este conocimiento salió de construir y corregir una escena real (un pueblo de noche) con el usuario. Cada regla responde a algo que el usuario vio y señaló. Seguirla evita repetir esos errores en otras zonas del mapa.

## Qué busca el usuario

- **Hi-bit limpio:** pixel art con más resolución y colores que el retro, con formas grandes y legibles. Sin tramado y sin puntitos de ruido. Cada zona de color tiene un motivo.
- **Que se vea hecho a mano:** irregularidades deliberadas, ninguna línea de regla ni figura geométrica perfecta. "Orgánico" no significa ruidoso.
- **Que sea físicamente creíble:** la luz respeta la profundidad, la altura y la cara que mira a la fuente. Cada sombra tiene una luz que la causa.
- **Que sea original:** se puede tomar la cámara o la técnica de un juego de referencia, pero nunca su arte, sus personajes ni sus niveles.

## Flujo de trabajo

0. **Antes de detallar una zona, ubicarla en el plano del pueblo.** El plano es el mapa entero en baja definición (1 px = 4 px de escena), cortado en escenas de 320×180: zonas, caminos, agua y edificios, sin texturas ni luz (`assets/plano_pueblo.lua`). Ahí se decide qué va en cada escena, para que el conjunto tenga sentido. Si la zona no está en el plano, se agrega primero al plano y se muestra al usuario. Las reglas de coherencia están en `references/planificacion.md`.
1. **Escribir la zona como un script Lua** que genera el `.aseprite` completo: capas, frames y animación. No dibujar a mano. El script es la fuente y se re-renderiza en segundos, así que cualquier corrección se aplica y se verifica rápido. Para el arranque, los comandos y la API, leer `references/aseprite-lua.md`. Hay dos escenas completas de ejemplo: `assets/escena_referencia.lua` (pueblo) y `assets/escena_mercado.lua` (plaza de mercado al norte del pueblo). Para una zona nueva, partir de una copia de la más parecida: reutilizar sus funciones de materiales y su sistema de luz en lugar de reescribirlos. Si la zona es vecina de otra, leer "Escenas vecinas" en `references/aseprite-lua.md`.
2. **Construir de día primero.** Primero van las capas de color base sin luz nocturna: suelo, agua, sombras, edificios, props, árboles y personajes. Las formas y los materiales se juzgan de día. Para materiales y estilo, leer `references/estilo-y-materiales.md`. Para evitar lo artificial, leer `references/formas-organicas.md`. Para suavizar líneas finas y curvas, o animar a los NPC quietos, leer `references/subpixel.md`.
3. **Agregar la noche como capas aparte:** un mapa de luz en modo multiplicar, un brillo en modo suma y efectos animados. Leer `references/iluminacion-nocturna.md` antes de tocar la luz, porque el sistema de profundidad es lo que más fácil se rompe.
4. **Mirar uno mismo cada render.** Exportar recortes ampliados (x6 a x10) de día y de noche, y abrirlos con Read antes de mostrarlos. Revisarlos contra `references/errores-conocidos.md`, que es la lista de lo que el usuario ya rechazó.
5. **Para cambios grandes o subjetivos, usar el flujo programador/crítico.** Es lo que pidió el usuario: dos agentes que iteran y le muestran solo el resultado acordado. La plantilla está en `references/flujo-programador-critico.md`.
6. **Entregar** el GIF animado a x3 (o WebP, si la luz tiene degradados), el PNG del frame 0 a x4 y el `.aseprite`. Mostrar un recorte de día cuando el cambio sea de formas.

## Reglas que más se olvidan

- **Luz de arriba a la izquierda en todo.** Borde claro arriba a la izquierda, contorno oscuro abajo a la derecha.
- **El contorno es un tono oscuro del propio material, nunca negro.**
- **Cada objeto con altura se registra en el sistema de luz,** con su dueño (forma y base) y su bloqueador con altura. Si no se registra, la luz lo atraviesa o lo ilumina por la cara equivocada.
- **Todo objeto debe mostrar su volumen,** con cara iluminada, cara en sombra, tapa visible en vista 3/4 si corresponde y sombra de contacto. Un rectángulo con un solo tono y un contorno uniforme se lee como "pegado". La chimenea fue un ejemplo.
- **Los objetos se integran con lo que los rodea.** Donde un objeto se apoya o atraviesa otro, tiene que haber una unión: tejas que rodean la chimenea, un cordón al pie del pozo, piedras de cimiento que bajan al suelo.
- **Ninguna mancha de luz ni de sombra tiene forma de caja, de diana o de elipse perfecta.**
- **Coherencia: cada elemento tiene un motivo en lo que lo rodea.** Antes de dibujar algo, preguntarse por qué estaría ahí en un pueblo real: quién lo puso, para qué y quién lo pisa. Un empedrado existe porque hay una plaza o un pozo que se usa mucho; alrededor de un árbol en un cruce de tierra no tiene sentido. Al reemplazar un elemento, se quita también todo lo que existía por él (el cordón, el empedrado y la sombra del pozo se fueron con el pozo). Las reglas y los casos están en `references/planificacion.md`.
- **Cuidar la escala de los detalles.** Ladrillos, tejas y piedras vecinas tienen que estar a la misma escala. Dos objetos dibujados con "lupas distintas" delatan el código.

## Cómo hacer crecer esta skill

Cada vez que el usuario señale un problema nuevo y quede resuelto, agregarlo a `references/errores-conocidos.md` con síntoma, causa y arreglo. Si la técnica es nueva, va a la referencia del tema. Si reemplaza a una existente, se actualiza en lugar de duplicarse. Si cambia la escena de ejemplo, reemplazar `assets/escena_referencia.lua` por la versión aprobada.
