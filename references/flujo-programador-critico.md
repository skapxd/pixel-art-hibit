# Flujo programador/crítico

El usuario lo pidió así: dos agentes, un programador y un crítico, que iteran hasta ponerse de acuerdo. Al usuario se le muestra solo el resultado final. Úsalo para cambios grandes o subjetivos. Para un ajuste puntual, hazlo directo y revisa el render.

## Cómo armarlo

- Corre como Workflow en segundo plano, con hasta 4 rondas.
  - **Programador:** edita solo el script, guarda una copia antes de cada ronda, renderiza, genera los recortes, los mira con Read y devuelve `{summary, rendered, renderSeconds}`.
  - **Crítico:** no edita nada. Revisa los recortes y devuelve `{approved, issues[], praise}`. Aprueba solo si no queda nada que valga la pena corregir.
- Si no aprueba, el programador recibe la lista `issues` y el `praise`, y el `praise` indica qué no tiene que romper.
- **Cuándo cortar:** cuando el crítico aprueba o cuando se llega al tope de rondas. Al final se informa cuántas rondas fueron y si hubo acuerdo.

## Qué poner en el contexto compartido (lo que más influye en la calidad)

1. Qué es la escena, la ruta del script, el comando de render y los comandos exactos de cada recorte. Los recortes van de día, para las formas, y de noche, para la luz, con escala y coordenadas.
2. Lo que dijo el usuario, con sus palabras, y un diagnóstico numerado. El crítico evalúa punto por punto.
3. Lo que no se puede romper: el estilo, el sistema de luz con profundidad y las partes que el usuario ya aprobó.
4. Un tope de tiempo de render.

Dos agentes nunca editan el mismo script a la vez. Si el usuario pide otra cosa sobre el mismo archivo mientras corre un flujo, se anota y se hace después.

## Después de que terminen

- Re-renderizar y mirar uno mismo la escena completa. El crítico puede dejar pasar cosas (por ejemplo, la luz del viajero en forma de caja).
- Exportar el GIF, el PNG y el `.aseprite`, y mandárselos al usuario con un resumen de lo que acordaron.
- Mencionar los retoques opcionales que haya dejado el crítico.
- Agregar a `errores-conocidos.md` lo nuevo que haya aparecido.
