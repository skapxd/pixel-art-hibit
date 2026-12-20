# Errores conocidos (síntoma → causa → arreglo)

Son errores que el usuario o el crítico ya señalaron. Hay que revisar cada render contra esta lista y agregar los nuevos a medida que aparezcan.

| Síntoma | Causa | Arreglo |
|---|---|---|
| "Demasiado sucio, con ruido" | Tramado bayer y puntitos aleatorios | Zonas planas con 2–4 tonos por material y variación por pieza |
| Farol detrás de una casa ilumina el techo delantero | Luz sin oclusión ni lado | `SURF`/`FOOT`: la casa siempre tapa, y cada vertiente se ilumina según la pendiente |
| Farol detrás de un árbol ilumina su frente | Sin registro de objetos | `OWN` + `reach` según la cara que mira a la luz, y `BLOCK` con altura |
| Halo o luciérnaga dibujados delante de un objeto más cercano | Brillo sin profundidad | Enmascarar con `depthAt`: solo se dibuja sobre lo que queda detrás |
| Tejas que parecen ladrillos | Rectángulos con junta uniforme | Tejas curvas abajo, escalonadas, de ancho variable y con labio claro |
| Objeto que no se entiende (el pozo) | Mismo valor que el suelo y silueta sin volumen | Cilindro con caras iluminada y en sombra, estructura reconocible y suelo de otro valor y temperatura |
| Empedrado que parece un parche pegado | Disco con borde duro y sin relación con el objeto ni los caminos | Cordón, hiladas que siguen la forma, lenguas hacia los caminos y margen parejo |
| Charcos de luz como dianas | Cada luz cuantizada por separado y círculos perfectos | Caída continua, bandas sobre la suma, borde ondulado y núcleo |
| Pasto verde lima bajo la luz blanca | Multiplicar no agrega matiz | Color de luz corrido más aporte aditivo del matiz |
| Noche lavada | Charcos grandes que se funden | Radio menor, caída más rápida y oscuridad entre faroles |
| Sombras sin luz que las cause | Sombras fijas sin luna | Luna direccional tenue y sombras de luna que se apagan cerca de los faroles |
| Objetos dentro de la luz sin sombra | Sin oclusión de objetos bajos sobre el suelo | Sombra proyectada opuesta al farol, uno o dos escalones más oscura |
| Charco corrido hacia arriba | Centro en la cabeza del farol | Centrar en el pie del poste |
| Luz de ventana como zócalo iluminado | Franja continua | Un lóbulo por ventana |
| Luz cálida del personaje como una caja | Luz débil que solo se nota sobre el material claro, y el personaje tapando su propia luz | Más intensidad, aporte aditivo y `own` para no taparse |
| Sombra del personaje como un rectángulo o una raya | Máscara rectangular | Lengua blanda que se afina, pegada a los pies |
| Copas claras o troncos que parecen brillar | Material claro con demasiada luna | Bajar valor y saturación, o la luna sobre ese material |
| "Muchas estructuras muy rectas" | Siluetas de regla: techos, caminos, estanque, cercas, sombras | Ver `formas-organicas.md` |
| Poste de cerca "partido" | Desplazamiento sin redibujar el contorno | Contorno continuo en el escalón |
| Estanque octogonal | Ondas de baja amplitud sobre una elipse | Más amplitud en los tramos largos |
| Chimenea pegada y artificial | Rectángulo plano sin unión, sin volumen, sin sombra y a otra escala | Base con tejas alrededor, dos caras, tapa, sombra y ladrillo a escala |
| Puntitos sueltos junto al empedrado | Guijarros de 1–2 px | Tamaño mínimo y alejarlos de las zonas pavimentadas |
| Irregularidad invisible a escala de juego | Mordidas de 0–1 px por fila, que solo se ven con zoom 10x | Escalones de 1–2 px cada 3–6 px, revisados a x4 |
| Sombra de contacto del personaje que desaparece de noche | Estaba en la máscara de luna, que el propio farol borra | Dibujarla en la capa Sombras, bajo los pies |
| Titileo de las farolas molesto al mirar un rato | Parpadeo rápido: 2 y 5 ciclos por vuelta de 1,6 s | Una sola respiración lenta por vuelta, a un cuarto de la amplitud (`1 + fl·0.25·sin(2π·t + fase)`) |
| Noche demasiado oscura y farolas demasiado intensas (versión HD) | Ambiente casi negro (`{40,44,56}`), viñeta fuerte y mezcla de luz que satura casi al 100 % | Ambiente `{72,78,94}`, viñeta 0.28, mezcla `0.78·(1 − e^(−A))` y bloom al 60 %. Lo oscuro tiene que seguir siendo legible y la luz no tiene que quemar el color del material |
| Farolas y cercas "demasiado rectas" aunque sean fabricadas | Ejemplares idénticos, postes de regla y cercas sobre terreno perfectamente plano | Desgaste y variantes por ejemplar, poste vencido, base irregular, cerca que sigue el terreno y puntas variadas |
| Árboles "muy iguales" | Una sola receta radial y simétrica, dos especies, tronco recto y la misma paleta | Especies y formas por árbol, paleta corrida, lóbulos, tronco curvo con raíces y pinos de pisos asimétricos |
| Pino que parece un racimo de bolas | Pisos armados con racimos redondos | Pisos triangulares con festón en el borde inferior |
| Arbustos "muy iguales" | Cuatro racimos en posición fija y misma paleta | Forma, cantidad de racimos y paleta por arbusto, lóbulo suelto y flores o bayas en algunos |
| Puestos de mercado con forma de caja | Toldo rectangular de borde recto | Tela combada entre postes, puntas caídas y faldón de picos redondeados |
| "too many local variables" al armar la versión HD | La escena más la cola HD pasan las 200 variables locales del cuerpo principal | Encerrar en `do ... end` las secciones que no exportan nada |
| Pozo y fuente en escenas vecinas | Cada escena se diseñó sola, sin plano del pueblo | Planear el pueblo entero en baja definición antes de detallar (`references/planificacion.md`) |
| Empedrado y cordón alrededor de un árbol en un cruce de tierra | Se reemplazó el pozo por un árbol y quedó lo que existía por el pozo | Al reemplazar un elemento, quitar todo lo que dependía de él; el suelo tiene que reflejar el uso (pasto al pie del árbol, tierra pisada en el cruce) |
| Rueda de molino sin aro visible, pegada a la pared | El aro quedó en Props con 1 px y la rueda no tocaba el agua | Aro de 3 px en la capa animada, canal pegado al pie de la pared y la parte baja de la rueda oculta bajo el agua |
| El mismo personaje aparece en dos escenas del mapa | Cada escena se armó copiando la anterior, con su `hero` | El protagonista va en una sola escena; en las demás, `hero` fuera del lienzo. Revisar el mapa unido antes de entregar |
| Los NPC no tienen el detalle ni la personalidad del protagonista | Salían de una plantilla con cambio de colores: misma silueta, cara de 2 px, ropa plana | Dibujar cada NPC a mano con las proporciones, la cara y el contorno del protagonista, y una silueta y un objeto que cuenten su oficio (ver planificacion.md) |
| Todos los personajes miran a la cámara | Se dibujaron de frente por costumbre | Orientar cada NPC según lo que hace: perfil, tres cuartos o de espaldas; de frente solo con motivo |
| La mercadería del mostrador tapa la cara del vendedor | El sprite del vendedor terminaba justo en la tapa del mostrador | Alargar el torso con filas limpias (`ext`) para que la cabeza asome por encima de la mercadería y quede debajo de los picos del toldo |
| Los personajes "no parecen orgánicos" | Poses de firmes (brazos pegados, piernas paralelas), simetría de espejo, lados verticales y dobladillos rectos, pelo en casquete de un tono, relleno plano con una raya | Reglas de personajes en planificacion.md ("Que los personajes se vean orgánicos"). Iterar con `assets/npc_preview.lua` y el flujo programador/crítico |
| La cabeza de la farola parece desconectada del poste | Quedaba una fila vacía entre la cabeza y el poste, y la cabeza cerraba con una línea de contorno horizontal encima del poste | Que el poste suba hasta tocar la cabeza y cerrarla con un cuello del mismo ancho y tonos que el poste (sin línea de contorno que lo cruce). Revisar a x6 cada unión de piezas apiladas |
| Las farolas se ven torcidas | El tramo de arriba del poste estaba "vencido" 1 px desde el anillo: un escalón duro de 1 px en un poste de 4 px se lee como un poste roto, no como desgaste | Postes, mástiles y troncos rectos van rectos. La irregularidad "hecha a mano" va en la base, las mellas o el color, no en un quiebre del eje. Si hace falta una inclinación, que sea suave, con píxeles de transición de subpíxel, nunca un escalón |
| La animación subpíxel "está mal aplicada" | Se movía solo el contorno de los hombros con alfa y luego saltaba 1 px; farol con alfa; en HD medio píxel físico (mixel) | Mover la luz interna por la rampa, escalonado y con dirección clara, solo con colores de la paleta; ver `subpixel.md` y sus ejemplos enlazados |
