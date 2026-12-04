# Pendientes del desarrollo

Lista viva de lo que falta o quedó temporal. Se actualiza al cerrar cada paso.
Lo marcado **TEMPORAL** en el código (comentarios `TEMPORAL:`) está explicado aquí.

## Estado actual (prototipo gris)

Hecho: pasos 1–7 (proyecto, jugador, Interactable, máquina con panel 2D, mesa con zonas, agarrar/abrir/comer, tazos con LootSystem, carta con coleccionar/vender/reciclar, llenura y baño, reloj del día con digestión y sueño, cama con confirmación, desmayo a las 02:00, resumen del día y día siguiente, guardado/carga en JSON, caja de envío física (empacar en la mesa → llevarla en el inventario → puerta) con repartidor que llega 1 h después de dejarla (la caja queda bloqueada) y deja el dinero en la bandeja, avisos en pantalla y menú de depuración F1 con control del reloj).
El loop completo comprar → comer → tazo → vender → baño → dormir → guardar funciona en `scenes/world/test_room.tscn`. El fin del día lo coordina `DayCycle` (scenes/world/day_cycle.gd).

## Hoja de ruta (orden acordado, 2026-12-03)

Los modelos finales se hacen en paralelo en una sesión aparte con Blender; las reglas compartidas están en `docs/arte.md`.
El prototipo sigue en gris en este orden (cada punto se parte en pasos chicos al empezarlo):

1. **Menú de pausa (Esc)** — GDD 11 «Pantallas».
   1. **Hecho:** `scenes/ui/pause/` con acción `pause` (Esc / Start). Pausa todo el árbol (física, animaciones y el reloj de `TimeManager`) sin cambiar el modo del jugador; al continuar, el ratón vuelve a como estaba. Continuar y «Guardar y salir al escritorio» (`SaveManager.save_and_quit`); fondo borroso. Con F1 abierto, Esc cierra la depuración. Esc ya no suelta el ratón al caminar (un clic lo recaptura si se soltó por Alt+Tab).
   2. **Hecho:** Opciones (`scenes/ui/options/`, panel reutilizable para el menú principal y la app Ajustes): volumen General / Música / Efectos / Voces / Interfaz (buses en `default_bus_layout.tres`, los aplica `AudioManager`), sensibilidad del ratón 25–300 % e invertir eje vertical (los aplica el jugador), pantalla completa (la aplica `SaveManager`). Los valores viven en `GameSettings` (`SaveManager.settings`), se aplican al momento con `SaveManager.apply_settings()` → `EventBus.settings_changed` y se escriben en `user://settings.cfg` al volver (valen para las 3 ranuras). Esc / B en Opciones vuelve a la lista de la pausa.
   - Falta del GDD 11: FOV, resolución y escala de píxel, V-Sync, límite de FPS, idioma, velocidad del texto, reasignar teclas, accesibilidad y sensibilidad del stick (cuando exista mirar con control). El diseño visual de todos los menús queda para el Theme de la GUI.
   3. «Guardar y salir al menú»: desactivado hasta que exista el menú principal.
   - Ideas: pausar solo al perder el foco de la ventana.
2. **Teléfono (Tab)** — GDD 11 «El teléfono»: la cámara baja y aparece el teléfono con la pantalla de inicio; el reloj **no** se pausa. Apps que aparecen poco a poco y globo rojo de «nuevo».
   1. **Hecho:** teléfono base (`scenes/ui/phone/`). Modelo 3D (caja gris tipo iPhone, 7,2 × 14,7 × 0,8 cm) en su propio mundo 3D con su cámara (`PhoneViewport`, `own_world_3d`), dibujado encima del juego: nunca atraviesa paredes y no depende de la cámara del jugador. Guardado se asoma abajo a la derecha con la pantalla de bloqueo (hora grande y día): **reemplaza al reloj del HUD**. Tab (o Back del control; acción `phone`) lo sube al frente con el fondo borroso y el ratón libre; Tab, Q o un clic fuera lo guardan (`EventBus.phone_put_away_requested`). La pantalla es 2D: `PhoneScreen` en un SubViewport de 180×390 px (filtro nearest) pegado como textura; los clics se convierten con un rayo contra el plano de la pantalla y se reenvían a ese SubViewport. Las posiciones son `PeekPose` y `OpenPose` (Marker3D editables en el editor). Modo nuevo del jugador `PHONE`: se saca caminando, en la mesa, en la máquina o en el baño y al guardarlo vuelve a ese modo; el reloj no se pausa y el baño sigue vaciando (si termina, al guardarlo se levanta). En la mesa suelta lo agarrado y en la máquina borra lo tecleado y cierra la tapa (igual que alejarse). No se saca con el carrusel abierto. Inicio con las 8 apps del GDD (`PhoneAppButton`: nombre, color e ícono en el Inspector); cada una abre una página vacía con «Inicio».
      - Falta: apps que aparecen poco a poco y globo rojo de «nuevo» (GDD 11), manejar la pantalla con control (foco de la UI del teléfono), sonido al sacarlo, fuente pixel art legible a 180×390, y el modelo final (`docs/arte.md`).
   2. Mejoras como datos: `UpgradeData` (.tres en `data/upgrades/`, costo `C(n) = base · rⁿ`, desbloqueo por capítulo o por otra mejora), compra en `GameState`, `Stats` calcula los efectos. Apps FitBro, CasaMart, TazoBay y VendiMagic (✦) con las mejoras del capítulo 1 primero (GDD 8).
   3. BanCruel: deuda, pago semanal cada 7 días (GDD 7 «Plan de pagos»), abonos, cuenta de ahorro (2 % al dormir) y pantalla de fin de semana («PAGADO» o semana perdida).
   4. TazoBay: publicar tazos desde el teléfono e historial de ventas (convive con la caja física).
   5. Álbum (atajo a la colección), Ajustes (= opciones de la pausa) y Mensajes (cuando exista el diálogo).
3. **Bebidas** en la fila E (GDD 6 «Bebidas») y sus efectos temporales.
4. **Revelación animada del tazo** (GDD 3 «Juice»).
5. **Códigos secretos:** premio de cada código, recordar los usados, esconderlos en el apartamento.

Sistemas del GDD que aún no existen (después, o antes si algo de arriba los necesita):

- **Progresión por capítulos:** `ChapterData` (.tres), fragmentos mágicos (GDD 5.6), llamada del Ente al pagar con los fragmentos, la máquina sube de nivel y desbloquea snacks, apps que aparecen por capítulo.
- **Suerte visible** en el HUD (trébol) y sus fuentes (GDD 5.7); anti-mala-racha.
- **Semana perdida y prestigio:** Ecos, `meta.json`, Compasión de Azar, app Ecos (GDD 4 y 8).
- **Menú principal** con 3 ranuras y pantalla de opciones completa (GDD 11).
- **Tutorial, diálogos y objetivos:** Dialogue Manager, `ObjectiveSystem`, intro, llamadas del Ente, notas del repartidor (GDD 12).
- **Álbumes en la repisa** con páginas y bonos por completar (GDD 5.8).
- **Corruptos y Error 67** (GDD 5.10, desde el capítulo 3).
- **Zonas decorativas:** TV, ventana con planta, refrigerador, bote de basura, mesa de noche (GDD 9).
- Easter eggs, logros de Steam y traducción al inglés (GDD 13 y 15).

## Máquina 3D (último paso del prototipo gris)

Se hace por pasos (GDD 5.1):

1. **Hecho:** máquina gris 4×5 (`scenes/world/vending/`), modo MÁQUINA con cámara fija (Q para alejarse), outline compartido con la mesa (`Outline`), cursor compartido (`ScreenCursor`), carrito en `GameState` (máx. 6, no se guarda), LCD grande con la lista.
2. **Hecho:** teclado A–E + 0–9 + < + + y $ generado desde `KEYPAD_LAYOUT`, siempre clicable desde el frente (sin zoom, para no perder de vista el stock y la lista); pantalla chica con lo tecleado; «A1 +» agrega, $ solo paga el carrito; < con la pantalla chica vacía quita el último snack agregado (historial `_cart_history` en `GameState`; también se paga en ese orden); cualquier error borra lo tecleado y la pantalla grande explica; códigos secretos como datos (`SecretCodeData` en `data/secret_codes/`, ej. `DEBE`). Clic directo en las casillas solo con la mejora «Vidrio Táctil» (`touch_glass`; interruptor en F1; base mínima de mejoras en `GameState`: niveles por id, guardados). Los 16 snacks del GDD ya están en la máquina (13 bloqueados, con series vacías hasta tener sus tazos). Falta: recompensa de cada código y recordar cuáles se usaron; esconderlos en el apartamento; bebidas en la fila E.
3. **Hecho:** bandeja. Lo pagado cae a la bandeja (`GameState._tray`, se guarda) y comprar ya no exige lugar en el inventario. Cursor al borde de abajo (6 % de la pantalla) → la cámara baja a la bandeja (`TrayView`); al borde de arriba → vuelve al frente (`FrontView`), sin clic. Clic en la tapa la abre o cierra (gira hacia el jugador); con la tapa abierta, clic en una bolsa (`TrayItem`) o E (la primera) la guarda en el inventario; si no cabe, aviso y se queda. Se dibujan hasta 8 bolsas (pool) y «+N» si hay más; la tapa dice cuántas hay. Decisiones: la bandeja no tiene límite (TEMPORAL; quizá con mejoras); al alejarse, la tapa se cierra y la cámara vuelve al frente.
4. **Con el modelo final:** las bolsas caen una por una; vidrio; pantalla con fuente pixel art (revisar que se lea a 640×360).

## Guardado y envíos (pendientes menores)

- `meta.json` para los Ecos (cuando existan) y menú principal con 3 ranuras (hoy siempre ranura 1, se carga sola al iniciar).
- Para empezar de cero: menú de depuración (F1) → «Nueva partida» (ranura actual) o «Borrar TODOS los guardados y cerrar» (todas las ranuras; cierra sin volver a guardar).
- Caja de envío: capacidad 5 (`GameState.SHIPPING_BOX_CAPACITY`, TEMPORAL). Futura rama de mejoras para agrandarla.
- Al cargar, el jugador aparece en su posición inicial de la escena (no se guardan posiciones).
- Envíos: falta la bandeja animada de la puerta, publicar desde la app TazoBay del teléfono, las notas del repartidor y las mejoras (Recolección a Domicilio, Repartidor Puntual, Venta Instantánea).
- Menú de depuración: falta simular N snacks con estadísticas y forzar rareza. Abrirlo sentado a la mesa te levanta al cerrarlo (usa el modo PANEL).
- Decisiones tomadas que el GDD no define: sueño a las 00:00 = 70 % de velocidad; dormir conserva la llenura; al despertar (también tras desmayo) el jugador aparece junto a la cama (`Bed/WakePoint`); en el baño con el estómago vacío se queda sentado hasta Q; el repartidor llega 1 h de juego después de dejar la caja con tazos (`COURIER_DELAY_MINUTES`) y, si sigue pendiente al dormir, llega durante la noche; una caja vacía en la puerta no genera pedido; «lleno» dura desde 100 hasta bajar de 90 (`FULL_RELEASE_FULLNESS`); dormir desde las 12:00 cuando quiera (`DayCycle.EARLIEST_SLEEP_MINUTE`; confirmación antes de las 22:00), sin importar stock ni dinero, y nunca con llenura > 80 (`DayCycle.MAX_FULLNESS_TO_SLEEP`).
- Prestigio (cuando exista): perder a propósito durmiendo no debe convenir. La fórmula de Ecos ya da poco sin dinero ganado; falta el umbral mínimo para dar la Compasión de Azar (GDD «Semana perdida y prestigio»).

## Después de la máquina 3D

- **Sensación de la mesa:** agarrar la bolsa desde arriba y que cuelgue con física (péndulo) + mecánica de **agitar** (GDD 5.3).

## Tazos y colección

- Revelación animada del tazo (vuela a la cámara, gira, destello por rareza; GDD 3 Juice).
- Teclas C / V / R con el cursor sobre la ficha (requiere acciones nuevas en el Input Map).
- **Tazos en la mesa como baraja:**
  1. **Hecho:** bandeja de tazos (`TazoTray`, izquierda, 25 % de la mesa; la zona de comer ocupa el 75 %). Los tazos no usan el motor de física: caen (animación con gravedad, giran en el aire) en un lugar al azar (de 6 intentos, el más bajo) y se apilan con `TazoPile` (lógica pura); si su centro cuelga del borde de otro, se inclinan sobre ese borde hasta tocar lo de abajo (máx. 35°). Aproximación: solo se revisa lo que hay bajo la orilla que baja, así que un tazo inclinado puede rozar a un vecino. Para los snacks son sólidos (`StaticBody3D`, capa `tazos`; el snack tiene `collision_mask` = 9): caen encima sin moverlos. Con un snack en la bandeja, los tazos evitan su lugar; si no hay lugar libre quedan encima del snack y caen cuando se mueve o se come. Los tazos sobre un snack (aunque sea sobre otros tazos) o cayendo no son sólidos: al agarrar el snack lo atraviesan en vez de empujarlo contra la mesa; al aterrizar se vuelven sólidos cuando ningún snack ocupa su lugar (capas: `tazos` = sólido, `tazo_pick` = cursor). Quitar un tazo de en medio baja a los de encima. Disco de 7.65 cm. El contorno de los snacks se acerca 2 cm a la cámara (`depth_offset` en outline.gdshader) para no verse metido en los tazos. Máximo 30 (`GameState.MAX_TABLE_TAZOS`): con la bandeja llena no se abren snacks. Al cargar la partida se vuelven a colocar (no se guardan posiciones). F1: «Tazos +10 en la mesa». Clic en un tazo abre el carrusel con ese tazo al centro.
  2. **Hecho:** carrusel infinito (`scenes/ui/tazo_carousel/`, reemplaza a la carta suelta). Clic en un tazo lo abre con ese al centro; clic en la bandeja fuera de un tazo, en el más nuevo. Un tazo al centro y 3 por lado, más chicos y oscuros, detrás del de enfrente como baraja (20 % tapado), sobre un fondo borroso y oscuro (`assets/shaders/blur_dim.gdshader`); gira con la rueda, ← → o LB/RB (acciones `tazo_next` / `tazo_prev`) y clic en uno de los lados lo trae al centro. Abajo, la carta del tazo del centro: Coleccionar / Empacar / Reciclar solo desde ahí, con clic o con C / V / R (`tazo_collect` / `tazo_pack` / `tazo_recycle`); Q vuelve a la mesa y otra Q levanta al jugador; tras actuar sigue abierto con el siguiente y se cierra sin tazos. Señales `tazo_carousel_requested` / `tazo_carousel_closed`.
  3. **Pendiente:** botones de control para coleccionar / empacar / reciclar (hoy solo teclado y ratón), mostrar la serie en la carta (Database aún no indexa series), resaltar en la mesa el tazo del centro, y la revelación animada al salir del snack.
  - Notas: se probó con física real (los snacks empujaban los tazos) y no convenció: discos de 1 cm se veían atravesados y temblaban con un snack encima. Queda `penetration_slop` = 0.002 y `position_steps` = 6 en project.godot para que un snack apoyado sobre un tazo no se hunda. Revisar con el modelo final del tazo (radio en `TazoTray.TAZO_RADIUS` y en tazo_body.tscn).
- Contenido: series completas de 15 tazos (hoy 5 por serie, nombres provisionales).
- Sistemas pendientes de LootSystem: anti-mala-racha, holográfico, mal impreso, fragmentos mágicos, Corruptos y el Error 67.
- Álbumes en la repisa (la colección ya existe en `GameState`).

## UI y audio

- Avisos (ya existe `EventBus.notification_requested`): falta usarlo para inventario lleno al recoger snacks del piso.
- Gruñido del estómago al pasar de 80 de llenura (AudioManager).
- Periódico del baño (decorativo, GDD 5.4).

## Balance y datos

- Mover las constantes marcadas TEMPORAL a un `BalanceConfig.tres` (GameState, LootSystem, Economy, EatingStation).
- `Stats`: calcular límites desde mejoras (espacios de inventario, pila, snacks abiertos, velocidad, duración del baño, llenura máxima).
- Revisar el redondeo de precios en snacks baratos (un Común de Lazy's vale $2,40 y se paga $2).

## Técnico

- Mover `.gitattributes` a la raíz del repo (quita los avisos LF/CRLF de `CLAUDE.md` y `docs/`).
- Instalar GUT y convertir `tests/loot_simulation.gd` en pruebas automáticas de LootSystem y Economy.
- `main.tscn` con el mundo en un SubViewport de 640×360 (filtro nearest) y la UI encima.
- Medir rendimiento con el renderizador Mobile frente a Forward+ (objetivo: 60 FPS en gráfica integrada).
- Rendimiento: ya no hay límite de snacks colocados en la mesa (tirarlos es parte del chiste). El GDD presupuesta ~6 cuerpos con física; medir con muchos snacks (los quietos duermen y casi no cuestan).
- Baño: ajustar `SitPoint` y la altura de cámara sentada cuando exista el modelo final del inodoro.
