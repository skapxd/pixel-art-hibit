# Estilo y materiales hi-bit

La referencia que el usuario eligió es una torre de piedra hi-bit de día, con colores cálidos, tejas grandes, ladrillos irregulares, follaje en racimos, bordes de pasto orgánicos y contornos en el color del material. Sobre esa técnica se armó una escena de noche.

## Principios

- **Zonas planas con 2 a 4 tonos por material:** luz, base, sombra y contorno. Sin tramado bayer y sin puntitos aleatorios. La primera versión se rechazó por "demasiado sucio, con demasiado ruido".
- **Luz arriba a la izquierda.** Cada pieza (teja, piedra, tabla, racimo) lleva su propio borde claro arriba a la izquierda y su contorno oscuro abajo a la derecha.
- **Contorno = `shade(material, ~0.4–0.6)`,** con algo de tono, nunca negro puro. Entre materiales distintos, el contorno pertenece al objeto que queda delante.
- **Variación por pieza, no por píxel.** Cada teja o piedra tiene un tono propio (±10 %, con un leve corrimiento de matiz), pero es plana por dentro.
- **Escala coherente.** Las piezas de materiales vecinos miden algo parecido: tejas de unos 6 a 8 px de ancho y 4 a 6 de alto, piedras de 5 a 9 px y tablas de 4 a 6 px. Una pieza chica al lado de una grande delata el código.
- **Separación de valor entre objetos y su entorno.** Si el objeto y el suelo comparten tono, el objeto desaparece. El pozo gris sobre lajas grises no se entendía: se resolvió con la plaza en arenisca cálida, un cordón más oscuro y una sombra de contacto de 1 px.

## Recetas por material

**Tejas** (función `shingles`): se llena el área con el color de junta (0.52) y se arman filas escalonadas de tejas de ancho variable, `sw−2+0..3`.
- **Forma:**
  - Borde inferior curvo: las esquinas de abajo se redondean.
  - Borde superior que cae 1 px al azar y borde inferior 1 px más largo al azar.
  - El 14 % de las tejas lleva una muesca en el borde.
- **Tonos dentro de cada teja:**
  - Labio claro sobre el borde inferior (1.1).
  - Borde inferior oscuro (0.58).
  - Columna derecha más oscura (0.88).
  - Fila de arriba en la sombra de la teja superior (0.76).
- La vertiente trasera usa tejas más chicas y más oscuras (dim 0.8) y la delantera tejas más grandes.
- La primera versión parecía de ladrillos. Hicieron falta tres iteraciones para llegar a tejas curvas y orgánicas.

**Piedra y ladrillo:**
- Hiladas con juntas desfasadas en cada fila y piedras de largo variable.
- Algunas piedras sobresalen 1 px. El cimiento tiene piedras más grandes que bajan al suelo.
- Para un piso de lajas sueltas sirve Voronoi. Para un empedrado ordenado, hiladas que siguen la forma del objeto central (ver `formas-organicas.md`).

**Madera:**
- Tablas de 4 a 6 px de ancho variable, con veta mínima: una línea más oscura, no ruido.
- Las vigas asoman 1 a 2 px por los costados.

**Follaje:**
- Racimos circulares superpuestos (`clumpFoliage`). Cada racimo tiene luz arriba a la izquierda, sombra abajo a la derecha y contorno oscuro de su propio verde.
- La copa es la unión de 5 a 9 racimos, no un círculo.
- Variantes: verde y otoño (ocre apagado, nunca beige claro, porque de noche se lee como fuente de luz). Los troncos de los abedules son claros.

**Pasto y tierra:**
- El pasto termina en festones (scallops) sobre la tierra, nunca en un borde recto.
- La tierra lleva piedritas de 2×2 con contorno, ralas, y lejos de empedrados para que no se lean como ruido.

**Agua:**
- Plana, con 2 o 3 tonos y reflejos horizontales cortos, animados.
- La orilla es irregular y tiene rocas de tamaños distintos.

**Personajes:** se dibujan como sprite de texto con paleta, y llevan sombra de contacto blanda: una elipse que se afina, no un rectángulo.
