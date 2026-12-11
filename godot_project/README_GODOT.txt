APEX SHIFT - PROYECTO GODOT 4.7 (COMPATIBLE 4.3+)
======================================================

1. CÓMO ABRIRLO EN LOCAL
- Abrí Godot 4.7 (o 4.3+) -> "Importar" -> seleccioná:
  godot_project/project.godot
- Apretá F5 (Ejecutar proyecto).

2. FILOSOFÍA DE DISEÑO FÁCIL (AGREGAR AUTOS EN SEGUNDOS SIN TOCAR CÓDIGO)
Cada auto del juego es un archivo de recurso `.tres` del tipo `CarSpec` dentro de:
  godot_project/resources/cars/

Autos incluidos por defecto:
- coupe_84.tres       (RWD · 2.46m entre ejes · 1.48m trocha · 1040 kg · 105 HP · starter tranqui)
- galant_vr4.tres     (AWD · 2.60m entre ejes · 1.52m trocha · 1340 kg · 195 HP · turbo de rally)

Cómo crear un auto nuevo:
1. En el FileSystem de Godot, duplicá `coupe_84.tres` o `galant_vr4.tres` dentro de `res://resources/cars/` (ej. `civic_eg6.tres`).
2. Seleccioná el `.tres` para editarlo en el Inspector:
   - `car_id`, `display_name`, `subtitle`, `price`, `default_paint`.
   - `model_scene` (arrastrá tu `.glb` desde Godot) o `model_path` (ej. `"res://assets/models/civic_eg6.glb"`).
   - `auto_detect_dimensions_from_glb`: si está activado y tu `.glb` tiene `Wheel_FL..RR`, mide la distancia entre ejes y trocha reales automáticamente.
   - Geometría y peso: `wheelbase_m`, `track_width_m`, `wheel_radius_m`, `base_weight_kg`, `front_weight_bias`.
   - Tren motriz y caja: `drivetrain` (`FWD`, `RWD`, `AWD`), `redline_rpm`, `peak_torque_rpm`, `final_drive`, `shift_time_sec`, `gear_ratios`.
   - Conducción NFS MW: `steering_response`, `drift_slip_factor`, `stability_assist`, `suspension_stiffness`.
3. `GameData` escanea automáticamente `res://resources/cars/` al arrancar: tu nuevo auto aparece solo en `[TAB] -> Mi Auto`.

3. CONDUCCIÓN Y CAJA ESTILO NEED FOR SPEED: MOST WANTED
- Aceleración real no lineal por curva de torque según RPM, relación de cada marcha (`1..5`), spool del turbo y resistencia aerodinámica cuadrática.
- Cambios automáticos con sensación manual: el piloto corta aceleración al embragar, la trompa cabecea al pasar de marcha, el escape tira petardeo si tiene turbo/titanio, suena el blow-off y el reloj de RPM marca `CAMBIO!`.
- Reloj de RPM completo (0..8 x1000 RPM) con zona roja, luz de corte, indicador de marcha, presión de turbo en BAR, barra lateral de Nitro y ángulo de Drift.
- Dirección progresiva y pesada según velocidad (sin tirones bruscos al tocar A/D), humo de cubiertas traseras y chillido en derrape.

4. CÓMO PROBAR TU GALANT VR-4 (.glb) DE BLENDER
- Exportá desde Blender en formato `.glb` (+Y Up, Apply Modifiers, sin keyframes heredados).
- Copiá el archivo en:
  godot_project/assets/models/galant_vr4.glb
- Nodos recomendados en tu `.glb`:
  - Chassis (carrocería)
  - Hood (capó, origen en bisagra trasera)
  - Trunk (baúl, origen en bisagra delantera)
  - Wheel_FL, Wheel_FR, Wheel_RL, Wheel_RR (origen en el centro de cada rueda)
  - Opcionales: Engine, Turbo, Exhaust, Aero, Nitro
  - Materiales: `Mat_Paint`, `Mat_Headlight`, `Mat_Taillight`
- En el juego, apretá `[TAB]` -> pestaña `Mi Auto` -> botón `Probar gratis (.glb)` en el Mitsubishi Galant VR-4.

5. CONTROLES
A pie:
- W A S D / Shift: Caminar / Correr
- Mouse: Mirar (click para capturar, ESC para liberar)
- E: Interactuar (Nico, Concesionario, herramientas/piezas, subir al auto)
- F: Abrir / Cerrar capó o baúl
- Q: Guardar herramienta o apoyar pieza
- Mantener Click Izquierdo o E: Apretar / aflojar pernos (Shift + Click/E afloja)
- TAB o M: Celular (Clima, Mensajes/GPS, Entregas, Mi Auto / Cambiar Vehículo)

Manejando:
- W / S: Acelerar / Frenar y Reversa
- A / D: Doblar
- Espacio: Freno de mano (inicia drift + impulso al soltar con gas)
- Shift: Nitro (si está instalado)
- C: Cambiar cámara (Chase NFS / Capó)
- L: Luces
- R: Reposicionar auto
- E: Bajar del auto (o iniciar carrera / entrega en la marca)
- Backspace: Abandonar carrera

6. CÓMO METER TU PROPIO MAPA EN .GLB (ROCKPORT / CALLES CON SUBIDAS Y BAJADAS)
- Opción rápida (automática):
  Copiá tu `.glb` adentro de:
    godot_project/assets/maps/
  Al ejecutar el juego (F5), `WorldBuilder` lo carga solo, genera colisiones 3D automáticas
  para las calles, rampas, subidas/bajadas y paredes, y ubica el auto sobre el asfalto.
- Opción editable en Godot:
  1. Arrastrá tu `.glb` al FileSystem de Godot -> clic derecho -> "Nueva escena heredada".
  2. Guardala como `godot_project/scenes/custom_map.tscn` (tiene prioridad sobre `assets/maps/`).
  3. Opcional: agregá un nodo `Marker3D` llamado `CarSpawn` donde quieras aparecer (y rotalo en Y hacia donde mira el auto).
- El auto usa raycasts 3D en las 4 ruedas para adaptarse a pendientes, puentes y saltos, gravedad en subida/bajada y deslizamiento contra paredes.
