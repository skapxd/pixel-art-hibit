# Subpíxel: antialiasing a mano y animación por cambio de color

El usuario pidió "arte subpíxel". La primera versión de la animación salió mal (usaba alfa y movía solo el contorno) y hubo que rehacerla estudiando ejemplos reales. Los ejemplos están enlazados abajo: estúdialos antes de animar.

## Ejemplos de referencia

Estudiar estos ejemplos antes de animar (son de sus autores; aquí solo se enlazan):
- saint11 (Pedro Medeiros), "<1 pixel movement": https://saint11.art/img/pixel-tutorials/Subpixel.gif. La silueta casi no cambia; se mueven la banda de luz del pecho, la bufanda y el ruedo; "mueve una parte primero", "desliza el punto de quiebre a lo largo de la línea", "mueve la luz, no la forma".
- saint11, agua: https://saint11.art/img/pixel-tutorials/Water.gif. Ondas de un solo trozo que crecen o se achican; nada se mueve más de 1 px.
- saint11, idle: https://saint11.art/img/pixel-tutorials/characterIdle.gif.
- Kiwi (2DWillNeverDie): https://2dwillneverdie.com/tutorial/give-your-sprites-depth-with-sub-pixel-animation/. Respiración con pocos colores: la sombra del estómago crece y se encoge; ejemplos de Metal Slug y Castlevania (luces internas desfasadas, pies quietos, pelo con retraso).

## Reglas de la animación subpíxel

1. **Mover colores, no píxeles.** Es animar el antialiasing y las bandas de luz/sombra internas. La silueta casi no cambia.
2. **Mover sobre todo la luz.** Para respirar, el límite claro/medio del pecho avanza 1 píxel por paso a lo largo de la misma diagonal (1, 2, 3, pausa, vuelve en el mismo orden). Un píxel suelto que se prende y apaga se lee como destello.
3. **Solo tonos de la rampa del material.** Nada de alfa parcial ni mezclas nuevas en la capa animada: eso fue el error de la primera versión.
4. **Escalonar.** Una parte primero y el resto un frame después; el interior va antes o después de la silueta (en el farol: primero el colgante, la perilla un frame después).
5. **Deslizar puntos de quiebre** en diagonales y curvas en lugar de engordar la línea. En el vidrio de un farol, la columna en sombra pasa de un lado al otro; el vidrio nunca queda sin sombreado.
6. **Dirección clara.** Nada que vaya y vuelva en un solo frame.
7. **Máximo 1 px por paso** en lo sutil (agua, respiración, rueda lenta). Si el loop obliga a más, cambia el diseño (una rueda de 12 rayos gira 1/12 por loop ≈ 1 px por frame en el aro; una de 6 tiene que girar 1/6 y salta 2 px).
8. **Dos ritmos por NPC** (respiración más un gesto chico: mirada, pelo, tela) y desfasados entre NPC; todo igual se ve robótico. Parpadeo, como mucho, una vez cada varios loops.
9. **Sin mixels en HD.** En la versión HD el subpíxel también es cambio de color por celda del arte (bloques de 2×2), nunca medio píxel físico.
10. **La luz nocturna se calcula con la silueta estática.** Un píxel que la animación agrega fuera de la silueta queda casi negro de noche: copiarle la luz de la celda de contorno vecina (`idleLightFix` en `npc_idle.lua`).
11. **Partes rígidas que giran lento**: poses pre-dibujadas que se trasladan a posición entera, con el exceso de redondeo repartido entre los tramos (nunca acumulado en un frame), y lo que pase bajo el agua se recorta con la máscara del cauce.

## Antialiasing (AA) estático

- En cada escalón de una diagonal o curva va un píxel de valor intermedio, en el tono del color real que hay detrás.
- No va en líneas rectas, diagonales a 45°, detalles chicos, tramos de 2–3 px de una línea casi empinada, el píxel sobre un gancho o unión, ni en lo que gira entre frames.
- Código compartido en las tres escenas: `aaPath` / `aaLine` (trazos) y `aaShape` (siluetas, modos `over` y `runs`).

## Código

- `assets/npc_idle.lua`: respiración y farol del sereno, versión normal y HD (`idleBuild`, `idleBuildHD`, `idleLightFix`).
- `assets/escena_mercado.lua`, capa "Agua fuente": anillos de onda que nacen junto a la columna y se abren 1 px por paso, gotas de espuma que se alejan.
- `assets/escena_molino.lua`, capa "Rueda y agua": parámetro `rayos=6|12`, por defecto 12 (elegido por el usuario: con 6 la rueda salta 2 px por frame).

Fuentes: 2dwillneverdie.com (Kiwi), saint11.art (Pedro Medeiros), the-pixel.art, pixor.art, pixelart.school, slynyrd.com.
