# Planificación del pueblo

El usuario pidió planear el pueblo entero en baja definición antes de detallar partes. Surgió al ver un pozo y una fuente en escenas vecinas: cada escena estaba bien sola, pero juntas no tenían sentido.

## El plano

- **Archivo:** `assets/plano_pueblo.lua`, que genera `plano_pueblo.aseprite`. Se exporta a x5 para mostrarlo.
- **Escala:** 1 px del plano = 4 px de escena. Una escena de 320×180 ocupa 80×45 px del plano. El plano de 3×3 escenas mide 240×135.
- **Nombres de escena:** columnas A a C (oeste a este) y filas 1 a 3 (norte a sur). Las escenas ya detalladas van con borde dorado.
- **Contenido:** pasto, bosque, agua, campos, caminos, plazas, edificios (techo, pared y sombra) y rótulos con una letra de 3×5. Sin texturas ni luz.
- **Las escenas ya hechas se dibujan en el plano con sus coordenadas reales:** se pasa de escena a plano con `P(columna, fila, x, y)`. Así los caminos del plano y los de las escenas coinciden.

## Reglas de coherencia

- **Un solo centro** con su punto de agua (fuente o pozo). Un segundo punto de agua solo va lejos del centro y con motivo propio, como el pozo de una granja.
- **Cada camino lleva a algún lado:** una salida del mapa, el molino, la iglesia, los campos o una granja. Los ejes principales cruzan el centro.
- **La densidad baja hacia afuera:** casas juntas en el centro, sueltas en los barrios, granjas y campos en las afueras, y bosque en los bordes.
- **Cada edificio está donde lo pide su función:** el molino de agua sobre el río, el aserradero junto al bosque y al río, la iglesia en alto con el cementerio al lado, la herrería sobre un camino de paso y la taberna en la plaza.
- **Los bordes entre escenas se cruzan por caminos o por terreno continuo,** nunca por la mitad de un edificio.

## Coherencia dentro de la escena

El usuario la pidió explícitamente. Cada elemento necesita un motivo en lo que lo rodea, y el suelo cuenta el uso del lugar.

- **El suelo dice cuánto se usa el lugar.** Pasto donde nadie pisa, tierra pisada en caminos y cruces, empedrado solo en plazas, mercados o frente a edificios importantes, donde alguien pagó por pavimentar. Al pie de un árbol crece pasto entre las raíces, porque ahí no se camina.
- **Al reemplazar un elemento, se quita todo lo que dependía de él.** Pasó con el pozo: al cambiarlo por un árbol quedaron el empedrado, el cordón gris y la sombra de contacto del pozo. Antes de reemplazar, buscar en el script todo lo que usa la posición o la forma del elemento viejo (máscaras, anillos de piedra, sombras, luces, recortes del pasto) y decidir pieza por pieza si sigue teniendo motivo.
- **El protagonista es uno solo en todo el mapa.** Vive en una escena (hoy, el barrio sur B3). Las demás escenas se hacen sin él (`hero` fuera del lienzo), porque al unirlas se vería repetido. Lo mismo vale para cualquier personaje con nombre: cada uno, en un solo lugar.
- **Los NPC van primero en el plano.** Cada uno es una figurita del color de su ropa, con su oficio y su lugar: el molinero en el molino, el herrero frente a la fragua, el tabernero en la puerta de la taberna. Cada NPC aparece en una sola escena.
- **De noche hay poca gente afuera.** Un sereno con farol, alguien en la puerta de su casa o de la taberna, los vendedores cerrando. Un NPC con farol suma su luz al sistema (como el viajero).
- **Dibujo de NPC: a mano, al nivel del protagonista.** Cada NPC es un sprite propio en `NPC_SPRITES` (filas de caracteres + paleta), con las proporciones y el contorno del protagonista: cabeza casi la mitad del alto, ojos de 2 px (párpado oscuro arriba, blanco y iris abajo), contorno azul noche por fuera y marrón oscuro por dentro, 2 o 3 tonos por material. La silueta cuenta el oficio: el sereno con capote, sombrero de ala y el farol colgado de una pértiga; la vecina con pañuelo de lunares, delantal y canasta. En `NPCS` se pone `spr = "<nombre>"`; los pies quedan en `y + 23` y la luz del farol sale del vidrio (`lantern = {x, y}` dentro del sprite). La plantilla con cambio de colores queda solo para figuras lejanas o de relleno. **No todos miran a la cámara:** cada uno se orienta según lo que hace (el pescador de perfil hacia el río, el molinero de tres cuartos caminando a su puerta con la bolsa, quien atiende un puesto girado hacia el cliente). De frente solo quien tiene motivo para mirar al camino, como el sereno en su ronda. Todos de frente se leen como poses de catálogo. Cuidar que no queden detrás de copas ni debajo de un farol de pared: la capa Personaje va encima.
- **Que los personajes se vean orgánicos.** Esto salió de estudiar los sprites de un RPG táctico de DS con el estilo del protagonista; se estudió la técnica y no se copió nada. Ningún sprite queda en pose de firmes:
  - **Pose:** piernas algo abiertas, un pie adelantado o girado y el peso sobre una pierna. Los brazos van separados del torso y las manos son grupitos de 2–3 px.
  - **Cara en 3/4:** aunque mire al frente, la cara va corrida a un lado, el ojo del fondo es de 1 px y se ve más un hombro que el otro. Sin simetría de espejo; los botones y el cinturón van corridos.
  - **Silueta:** hombros anchos, cintura angosta y pies chicos. Faldas, delantales y capotes se abren abajo con el dobladillo escalonado o en picos, nunca en una fila recta de contorno.
  - **Pelo y sombreros:** una masa más grande que la cabeza, con mechones que rompen el contorno, 3 tonos y un brillo en banda arriba a la izquierda.
  - **Volumen:** 3–4 tonos por material, con la sombra siguiendo los pliegues. El contorno es casi negro por fuera y, por dentro, un tono oscuro del propio material.
  - **Objetos:** se sostienen con intención y legibles a x1. La jarra tiene asa, el pescado tiene cola en V y aleta, la canasta tiene asa. Un objeto de 2 px de ancho se lee como cuchillo.
  - **Vendedores:** los brazos y lo que venden asoman por encima del mostrador, y cada uno tiene una cara distinta.
  - **Vista previa:** `assets/npc_preview.lua` (params `src`, `ref`, `o`, `s`) dibuja todos los NPC al lado del protagonista, con un mostrador sobre los vendedores. Usarla en cada ronda antes de renderizar las escenas.

- **Los objetos van donde se usan:** barriles y cajas junto a la puerta del que los usa, bolsas de harina en el molino, leña junto a una casa con chimenea. Nada suelto en medio del pasto sin razón.
- **Los caminos se gastan donde se camina:** se abren en las puertas y en los cruces, y se angostan donde pasa menos gente.
- **Preguntas antes de dar algo por terminado:** ¿por qué está esto aquí? ¿quién lo usa? ¿qué pasaría con lo que lo rodea si no existiera?

## Flujo

1. Armar o actualizar el plano y mostrárselo al usuario antes de detallar.
2. Detallar escena por escena. Cada escena nueva toma del plano su rectángulo: caminos, zonas y edificios.
3. Si al detallar algo cambia de lugar, se corrige el plano también.
