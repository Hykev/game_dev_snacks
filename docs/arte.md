# Arte 3D — reglas compartidas entre Blender y el juego

Este archivo es el puente entre la sesión de arte (Blender) y la de programación (Godot).
Ambas lo leen al empezar y lo actualizan cuando cambia algo que afecta a la otra.
Estilo general: GDD sección 3 (low poly + texturas pixel art).

**Flujo:** los modelos son originales. La sesión de arte hace la base (forma low poly, piezas con nombre,
UV y una textura pixel art inicial) y el usuario la retoca a su gusto. Los muebles de packs gratuitos que
hay en el apartamento son solo referencia de distribución y medidas: se reemplazan uno por uno.

## Exportar

- Formato **glTF binario (`.glb`)**, uno por objeto, en `res://assets/models/<objeto>/<objeto>.glb`.
- El `.blend` fuente va en **`art/blender/<objeto>.blend`** (raíz del repo, fuera de `vending-machine-game/`):
  Godot 4 importa por su cuenta los `.blend` que encuentra en el proyecto, y así no lo hace dos veces.
  Las copias `*.blend1` no se versionan (`.gitignore`). La copia del repo es la buena, no la de OneDrive.
- **1 unidad = 1 metro.** Aplicar escala y rotación (Ctrl+A → All Transforms) antes de exportar.
- Eje: Blender usa Z arriba; el exportador glTF lo convierte a Y arriba (dejar «+Y Up» activado).
  El **frente** del objeto mira a **−Y en Blender** (= +Z en Godot, hacia el jugador).
- Origen del objeto principal: centro de la base, en el piso.

## Piezas separadas y nombres

- Un objeto (mesh) por cada pieza que el jugador toca, que se mueve, se ilumina o cambia de material.
  Lo decorativo que nunca cambia va unido al cuerpo.
- Nombres en inglés, `PascalCase`, sin números automáticos (`Key_A`, no `Cube.037`).
- El **origen de cada pieza va donde gira**: tapa → en la bisagra; tecla → en su centro, en la cara de atrás.
- Sin colisiones en el `.glb`: las formas de colisión las pone Godot (cajas simples, más baratas).
- Puntos que usa el código (cámaras, dónde se para el jugador, dónde caen las bolsas) se marcan
  con un **Empty** con el nombre indicado; Godot lo importa como `Node3D`.

## Texturas

- Pixel art, potencias de 2 (64, 128, 256). Un atlas por objeto si se puede.
- Densidad aproximada: **64 px por metro** para lo grande, más para lo que se ve de cerca (teclado, mesa).
- Sin mipmaps ni suavizado: en Godot se importan con filtro *nearest* (lo ajusta la sesión de juego).
- Materiales simples (Principled BSDF con Base Color); nada de nodos que glTF no exporte.
- Las pantallas (LCD) son un plano aparte con material propio: el texto lo dibuja Godot encima.

## Presupuesto

- Objetivo: 60 FPS en gráfica integrada, mundo renderizado a 640×360.
- Orientativo: máquina ≤ 3.000 triángulos, mesa ≤ 1.500, objetos chicos ≤ 300.

## Modelos con interacción (prioridad)

Medidas actuales del prototipo gris; se pueden cambiar avisando aquí.

### Máquina expendedora (`vending_machine`)

Cuerpo 1,2 × 2,0 × 0,8 m (ancho × alto × fondo), asimétrico como una real: vidrio a la izquierda
(hueco x −0,53…0,22, z 0,57…1,86) y panel de controles a la derecha, que sobresale 2 cm más que la puerta
(frente del panel en y = −0,42; frente de la puerta en y = −0,40).
Profundidad, de adelante hacia atrás: vidrio (y = −0,37) → hueco de caída de 11 cm → estantes con
espirales de 45 cm → vórtice (agujero negro de donde salen los snacks) hundido en el fondo.

**Snack:** los rieles están hechos para un snack de **~15 × 4 × 21 cm** (el actual × 0,7). El de
22 × 6 × 30 cm no cabe: 5 filas de 25 cm y columnas de 20 cm. Al ajustarlo en Godot, la bolsa va
parada en la espiral: 15 de ancho, 21 de alto, 4 de grosor; una cada 7 cm (paso de la espiral).

Piezas que usa el código:

| Pieza | Para qué |
| --- | --- |
| `Cabinet` | Cuerpo, estantes, etiquetas, marcos y zona de pago (monedas, billetes, POS, devolución) |
| `Window` | Vidrio de las casillas (material `VM_Glass` transparente; plano de 2 caras) |
| `Slot_A1` … `Slot_E4` | 20 espirales, filas A–E de arriba a abajo × columnas 1–4 de izquierda a derecha. Origen al frente de la espiral, en su eje (girarla en el eje Y de Blender = Z de Godot para soltar el snack). Comparten la malla `Coil`. Estante = origen − 0,068 m en altura |
| `CartScreen` | LCD grande del carrito, 27 × 30 cm (material `VM_Screen`, UV 0..1) |
| `CodeScreen` | Pantalla chica con lo tecleado, 18 × 4,5 cm (material `VM_Screen`, UV 0..1) |
| `Key_A`…`Key_E`, `Key_0`…`Key_9`, `Key_Back`, `Key_Add`, `Key_Pay` | Teclado (una pieza por tecla; origen en el centro de la cara de atrás: se hunden hacia +Y de Blender) |
| `TrayFlap` | Tapa de la bandeja; origen en la bisagra de abajo (gira en X hacia adentro) |
| `Tray` | Hueco de la bandeja donde caen las bolsas |
| Empty `TrayDrop` | Dónde aparecen las bolsas al caer |
| `Sign` | Letrero de arriba (se ilumina; sin texto porque el nombre puede cambiar) |
| `InteriorLight` | Tubo de luz interior (se ilumina) |
| `Vortex` | Agujero negro del fondo; material propio `VM_Vortex` y origen en su centro para girarlo con un shader o en Y |
| `MagicSlot` | Ranura mágica del costado derecho (reciclar tazos, GDD 5.1); la rendija usa `VM_Glow` |

Materiales: `VM_Atlas` (todo lo opaco), `VM_Glow` y `VM_Vortex` (mismo atlas como emisión), `VM_Glass`, `VM_Screen`.
El atlas es `art/blender/textures/vending_machine_atlas.png` (512 px, pixel art; se incrusta en el `.glb`).
Las etiquetas de cada casilla (código, precio, stock) van sobre la franja oscura del borde de cada estante.
Triángulos: ~8.000 (las 20 espirales son ~4.700); más que el orientativo porque es el objeto principal.

La base se generó con `art/blender/scripts/build_vending_machine.py` (medidas arriba del archivo).
Volver a correrlo borra los retoques hechos a mano. La colección `Reference` del `.blend` tiene
bolsas de prueba para ver la proporción: **no se exporta**.

### Mesa + sofá (`eating_table`)

Mesa 1,6 × 0,75 × 0,9 m. La superficie debe ser plana (los snacks usan física).
Zona de comer = 75 % derecho, bandeja de tazos = 25 % izquierdo (`TazoTray`), con un borde bajo.

### Teléfono (`phone`)

Tipo iPhone, 7,2 × 14,7 × 0,8 cm. En el juego vive en su propio visor 3D encima de la escena (no en el apartamento).

| Pieza | Para qué |
| --- | --- |
| `Body` | Cuerpo, marco y botones (unidos) |
| `Screen` | Plano de la pantalla: UV de 0 a 1 que cubra exactamente la pantalla, mirando al frente. El juego le pega encima la imagen 2D de las apps |

- La pantalla se dibuja a **180 × 390 px** (pixel art). Íconos de apps: cuadros de **32 × 32 px**.
- Hoy la pantalla mide 6,5 × 14,1 cm (proporción 180:390). Si cambia, avisar para ajustar la resolución.

### Otros con interacción

Cama, inodoro, puerta (con bandeja), caja de envío, repisa de álbumes, teléfono, TV, refrigerador,
ventana, bote de basura, mesa de noche (GDD sección 9). Se agregan aquí al empezar cada uno.

## Estado

| Modelo | Estado | Notas |
| --- | --- | --- |
| Apartamento (`apartment`) | Limpio, sin exportar | `art/blender/apartment.blend`. 8,38 × 6,81 m, paredes de 2,55 m (`Walls`); piso en Z = 0 y centro en el origen; escalas y rotaciones aplicadas; nombres en `PascalCase`. Habitaciones: dormitorio (−X, +Y), sala (+X, +Y), baño (−X, −Y), cocina (+X, −Y), entrada al centro de la pared −Y (`FrontDoor`). Muebles de packs gratuitos con licencia libre para juegos, sin texturas: placeholders hasta tener los originales. |
| Máquina expendedora (`vending_machine`) | Base lista, en revisión (usuario) | `art/blender/vending_machine.blend`. Falta: correcciones del usuario y exportar el `.glb`. |
| Mesa + sofá | Por hacer | |
| Teléfono | Por hacer | Hoy es una caja gris en `scenes/ui/phone/phone.tscn` |
