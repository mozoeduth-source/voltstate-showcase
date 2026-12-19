# Voltstate

Videojuego en **Godot 4** donde construyes robots con piezas que son **componentes reales de electrónica**: la rueda es un motor, el brazo un servo y el visor un sensor PIR o ultrasónico. Armas el robot, lo conectas a una placa y lo programas con bloques.

Está pensado para chicos de 10 a 15 años: que aprendan electrónica jugando, sin que se sienta como una clase.

> **Estado: en desarrollo.** El taller (ensamblaje, circuito y programación por bloques) es jugable. El mundo exterior (recolectar materiales) está en construcción. Todavía no hay una versión descargable.
>
> **Este repositorio es un escaparate:** muestra capturas y una selección del código. El proyecto completo es privado, así que lo que hay aquí no se puede ejecutar como juego.

<p align="center">
  <img src="docs/media/voltstate-camina.gif" width="420" alt="El ingeniero de Voltstate caminando">
</p>

## Capturas

| Ensamblaje | Circuito |
|---|---|
| ![Pantalla de ensamblaje con estadísticas de energía y pines](docs/media/voltstate-constructor.webp) | ![Piezas conectadas a los pines de la placa](docs/media/voltstate-circuito.webp) |
| **Programación por bloques** | **Mundo** |
| ![Programa del robot hecho con bloques](docs/media/voltstate-bloques.webp) | ![Bosque en pixel art generado por semilla](docs/media/voltstate-mundo.webp) |

En el editor de Godot:

![Escena del taller en el editor de Godot](docs/media/voltstate-editor-escena.webp)

## Cómo se juega (hasta ahora)

1. **Ensamblaje:** eliges cabeza, brazos, torso, movilidad y extras. Cada pieza cambia la salud, el ataque, la defensa y la velocidad, y también **cuánta corriente consume (mA) y cuántos pines ocupa**.
2. **Circuito:** conectas cada pata de cada pieza (señal, + y −) a la placa. Si un cable va mal, esa pieza no funciona; si la batería no está bien conectada, no funciona nada.
3. **Programa:** le das instrucciones al robot con bloques (si / entonces, repetir, esperar, leer un sensor…) y ves en un monitor lo que lee.
4. **Mundo** *(en construcción):* sales con el ingeniero a recolectar materiales para fabricar y mejorar piezas.

## Muestras de código

Cuatro scripts de la lógica del juego, escritos en GDScript, con sus pruebas automáticas. La lógica está separada de las escenas (clases sin nodos), así se puede probar sin abrir el juego.

| Archivo | Qué hace |
|---|---|
| [`codigo/core/circuit.gd`](codigo/core/circuit.gd) | El cableado del robot: a dónde va cada pata de cada pieza, qué conexiones son correctas y qué partes funcionan según cómo esté conectada la batería |
| [`codigo/core/program.gd`](codigo/core/program.gd) | El programa del robot (bloques "al encender" y "siempre", y variables), que se guarda y se carga en JSON sin romperse con datos raros |
| [`codigo/core/program_runner.gd`](codigo/core/program_runner.gd) | El intérprete de bloques: ejecuta el programa paso a paso, como Scratch, con un límite de pasos para que nunca se cuelgue |
| [`codigo/core/part_data.gd`](codigo/core/part_data.gd) | Cómo se define una pieza: el componente real que representa, su tipo de pin, su consumo y sus estadísticas |
| [`codigo/tests/`](codigo/tests/) | Las pruebas de esos cuatro scripts |

Los scripts usan otras clases del proyecto que no están incluidas aquí (por ejemplo `RobotBuild` o `CodeBlock`).

## Tecnologías

- **Godot 4.7** con **GDScript** (renderizador GL Compatibility)
- **Pixel art** dibujado a mano, con paleta propia y un mundo 3D que se ve como pixel art
- **Pruebas automáticas** propias que corren sin ventana

## Autor

**Eduth Mozo**, docente de Tecnología y Robótica y desarrollador. [github.com/mozoeduth-source](https://github.com/mozoeduth-source)
