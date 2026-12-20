# Formas orgánicas: que no se vea generado por código

El usuario detecta enseguida las líneas de regla y las figuras perfectas, aunque no sepa nombrarlas ("veo muchas estructuras muy rectas"). Antes de entregar, recorrer esta lista.

## Criterio general

- **Romper la silueta, no el relleno.** Lo que delata al código es el contorno: bordes rectos, esquinas a escuadra, elipses exactas. La textura interior ya varía por pieza.
- **Las irregularidades tienen que verse a la escala de entrega (x3–x4).** Una mordida de 1 px cada fila no se nota. Hacen falta escalones de 1–2 px cada 3–6 px, bultos y entrantes.
- **Cada irregularidad tiene que tener una lógica física,** como una teja que cuelga, una piedra asentada o un poste vencido por el peso. Si no la tiene, parece un error de render.
- **Al desplazar parte de un objeto, hay que redibujar su contorno.** Un poste corrido 1 px sin contorno continuo se lee partido, como una "Y".
- **Sin fragmentos sueltos.** Una pieza se dibuja entera o no se dibuja. Descartar piezas por debajo de unos 3×3 px y las medias lunas que quedan cortadas por el borde de otro material.

## Por elemento

**Techos:**
- Técnica aprobada: dibujar las tejas 2 px más anchas por lado y recortar fila por fila. En cada costado, una fila sobresale 1–2 px y la siguiente queda al ras, con izquierda y derecha desfasadas. El borde superior sale de las tejas reales de la primera fila (tres niveles: +1, 0 o −1 px), con valles de 2–3 px en las juntas y esquinas redondeadas 2 px. Al final, un pase que quite picos sueltos de menos de 3 px. La silueta real del techo alimenta `SURF` y la máscara de sombra.
- Alero festoneado: la última fila de tejas cuelga 2–3 px sobre la pared.
- Cumbrera de tejas curvas de 4 px de alto (las bajas de 3), que montan 2–3 px sobre la vertiente trasera, con panza oscura y algunas 1 px más bajas de silueta. En cada punta va un remate redondo de unos 7×7 px. Si las tejas se meten dentro del techo, se leen como una línea punteada.
- Costados y borde superior con escalones visibles y esquinas redondeadas.
- Contornear la silueta real, no un rectángulo.

**Paredes y cimientos:**
- Tablas de ancho variable y vigas que asoman.
- Cimiento de piedras de 4–9 px que suben o bajan 1 px y se salen por los costados.
- La sombra del alero sigue el festón.

**Chimeneas** (y cualquier objeto que atraviesa otro):
- Base donde las tejas se acomodan alrededor.
- Cara iluminada y cara en sombra.
- Tapa visible en vista 3/4, con borde y hueco oscuro.
- Remate que sobresale.
- Sombra sobre el techo.
- Ladrillos a la escala de las tejas y en un tono que la separe del techo.
- Técnica aprobada (`drawChimney` en `assets/escena_referencia.lua`):
  - Cuerpo de 9 px de ancho que sale de la vertiente trasera y termina detrás de la cumbrera.
  - Hiladas de 4 px con ladrillos de 5 px desfasados y tono por ladrillo. Canto izquierdo iluminado (×1.14) y los 2 px de la derecha en sombra.
  - Remate que sobresale 1 px a cada lado, con contorno, tapa clara, hueco oscuro y frente, y esquinas romas.
  - Pie de tejas del color del techo montadas sobre el ladrillo.
  - Sombra de 2 px sobre el techo, solo en píxeles de techo.
  - Material que contraste: ladrillo cálido sobre techos fríos y piedra clara sobre el techo rojo.
  - Registrar sus píxeles: el cuerpo como cara que mira al sur y la tapa como cara que mira al cielo, y sumarlos a la máscara de la sombra proyectada de la casa.
  - Si el objeto toca el borde del lienzo, bajar su tope para que el remate quede visible.

**Caminos:**
- Eje que serpentea apenas y ancho que varía por tramos.
- Se ensanchan en cruces y entradas, y se angostan en el medio.
- Borde de pasto en festón.

**Plazas y empedrados alrededor de un objeto:**
- Cordón de piedras grandes al pie del objeto y sombra de contacto de 1 px.
- Hiladas concéntricas que siguen la forma del objeto. Se calculan con la distancia real al pie, no con polares de radio fijo, para que el ancho sea constante.
- Junta de 1 px pareja.
- El empedrado entra como lengua en cada camino: ancha cerca de la plaza (2 piedras), se angosta (2, 2, 1) y termina en una piedra sola desplazada.
- El margen de tierra hasta el pasto es parejo en todo el contorno.
- Hacia los lados sin camino, el empedrado termina antes.

**Agua y estanques:**
- Orilla con entrantes y salientes de amplitud suficiente en los tramos largos. Si no, la forma pasa de elipse a octógono. Lo que funcionó: un corrimiento de la orilla con dos ondas arriba y abajo (unos ±1,5 px con período 24 y ±0,7 px con período 14) y una onda corta de ±1,1 px en los costados.
- Las rocas se colocan a mano sobre la orilla real, buscando el borde por ángulo. Mezclar rocas planas, alguna alta, un par pegadas, un hueco largo y un grupo.
- Rocas de tamaños y separaciones distintos.

**Cercas:**
- El terreno no es plano: cada poste queda hasta 1 px más arriba o más abajo que su vecino, y los travesaños suben o bajan 1 px en un punto del tramo (no en la mitad exacta).
- Las puntas de los postes varían: planas, redondeadas o en bisel. Los altos también varían entre 0 y 3 px.
- Algún poste levemente inclinado (con el contorno continuo), alturas y separaciones variadas. El quiebre va por encima del travesaño de arriba, nunca a su altura, y la parte inclinada mide 4–5 px.
- Si hay un travesaño caído, que sea una diagonal limpia de 1 px de bajada cada 3–5 px, con contorno, apoyada en el travesaño de abajo, que se dibuja antes. Ponerlo lejos de los faroles, para que no quede tapado.

**Objetos fabricados (farolas, carteles, barriles):** aunque sean de fábrica, tienen uso y desgaste.
- Base de piedra redondeada, en dos tonos y con alguna mella.
- Pie ensanchado y un anillo a media altura.
- En algunos, el tramo de arriba vencido 1 px desde el anillo, que disimula el quiebre.
- Variantes entre ejemplares, como cabeza con o sin remate. Si se corre la cabeza, se corre también el halo.

**Sombras y manchas de luz:**
- Siguen la silueta de quien las proyecta y tienen bordes blandos.
- Ni rectángulos ni elipses perfectas.

**Árboles:** ningún árbol igual a otro (`treeShape`, `treePalette` y `drawTree` en `assets/escena_referencia.lua`).
- Mezclar especies (frondoso verde, abedul otoñal, pino) y formas: ancha (1.18×0.82), alta (0.78×1.22) e inclinada, con la copa corrida 0.28·r.
- Paleta propia por árbol: valor ±6 % y temperatura ±3 %.
- Copa de racimos de tamaño muy desparejo (0.26–0.56·r), con 2 o 3 lóbulos en el borde que rompen la silueta.
- Tronco que se ensancha 1 px al pie y se curva hacia la copa inclinada, con raíces de largo distinto a cada lado. Las marcas del abedul van a alturas desparejas, no en patrón.
- Pino: 3 pisos triangulares dibujados de abajo hacia arriba, cada uno colgando sobre el de abajo, asimétricos (un lado más largo y corridos 0–1 px), con borde inferior en dientes de alto desparejo. Con 4 pisos los bordes quedan muy juntos y se leen como rayado.
- El dueño de la luz usa el centro real de la copa, no el del tronco.

**Arbustos:** misma lógica que los árboles, pero a escala chica.
- Forma por arbusto: bajo y ancho (1.35×0.7), redondo o alto (0.8×1.2).
- Entre 4 y 7 racimos grandes (0.5–0.78·r) más un lóbulo que sobresale. Si los racimos son chicos, a esta escala se leen como ruido.
- Color: verde o verde azulado oscuro, con la paleta corrida por arbusto (`treePalette`).
- Flores o bayas en la mitad, de 1 px y solo dentro de la silueta del arbusto (chequear `OWN`). Un arbusto entero rojo o vino se confunde con un objeto; el color va en las bayas.

**Puestos de mercado (toldo de tela):**
- El toldo no es una caja: la tela se comba 2–3 px entre los postes, las puntas de atrás caen 1–2 px y el borde de atrás tiene alguna ondulación de 1 px.
- Faldón de picos: un pico por raya, con la punta redondeada en dos escalones (el centro más largo que los bordes) y algunos picos 1 px más largos.
- Rayas de 5 px (color y crudo), con el borde izquierdo de cada raya más claro. La fila del borde delantero va más oscura, como un pliegue.
- De atrás hacia adelante: telón en sombra, vendedor asomando del pecho para arriba, tapa del mostrador con la mercadería, frente de tablas de ancho desparejo y con un nudo, postes (uno apenas vencido) y el toldo.
- Mercadería en canastas o cajones, con piezas de 3 a 7 px y luz arriba a la izquierda. Con 3 a 4 colores por pieza se lee a x4.

**Empedrado de una plaza grande:** hiladas concéntricas solo alrededor del objeto central (cordón y 3 hiladas). El resto va en lajas irregulares: celdas de Voronoi sobre una grilla trabada, más anchas que altas (escala vertical 1.5), con junta de 1 px. Las lajas van en otro tono de piedra que las hiladas, y una laja se dibuja entera o no se dibuja. Si toda la plaza fuera concéntrica, se leería como una diana.
