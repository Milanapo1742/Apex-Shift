APEX SHIFT - PROYECTO GODOT 4.3+ (MODULAR & NFS MW HANDLING)
==============================================================

1. CÓMO ABRIRLO EN LOCAL
- Abrí Godot 4.3 (o 4.4) -> "Importar" -> seleccioná:
  godot_project/project.godot
- Apretá F5 (Ejecutar proyecto).

2. FILOSOFÍA DE DISEÑO FÁCIL (AGREGAR AUTOS EN SEGUNDOS SIN TOCAR CÓDIGO)
Cada auto del juego es un archivo de recurso `.tres` del tipo `CarSpec` dentro de:
  godot_project/resources/cars/

Autos incluidos por defecto:
- coupe_84.tres       (RWD · 2.46m entre ejes · 1.48m trocha · 1040 kg · 105 HP)
- galant_vr4.tres     (AWD · 2.60m entre ejes · 1.52m trocha · 1340 kg · 195 HP)

Cómo crear un auto nuevo:
1. En el FileSystem de Godot, duplicá `coupe_84.tres` o `galant_vr4.tres` dentro de `res://resources/cars/` (ej. `civic_eg6.tres`).
2. Seleccioná el `.tres` para editarlo en el Inspector:
   - `car_id`: identificador único (ej. `"civic_eg6"`).
   - `display_name`, `subtitle`, `price`, `default_paint`.
   - `model_scene` (arrastrá tu `.glb` desde Godot) o `model_path` (ej. `"res://assets/models/civic_eg6.glb"`).
   - `auto_detect_dimensions_from_glb`: si está activado y tu `.glb` tiene `Wheel_FL..RR`, mide la distancia entre ejes y trocha reales automáticamente.
   - `wheelbase_m` (distancia entre ejes en metros): más corta = gira más ágil; más larga = más estable a alta velocidad.
   - `track_width_m` (trocha entre ruedas izq/der): más ancha = mayor agarre lateral y menos balanceo de carrocería.
   - `wheel_radius_m`: radio real de la rueda para velocidad de giro visual exacta.
   - `base_weight_kg` y `front_weight_bias`: peso total y reparto adelante/atrás (afecta relación peso/potencia, frenado y subviraje/sobreviraje).
   - `drivetrain`:
     * `FWD` (Delantera): tracción en salida, subviraje al acelerar doblando y quiebre seco con freno de mano.
     * `RWD` (Trasera): empuje de cola al pisar en curva, ideal para derrapes largos.
     * `AWD` (Integral 4x4): salida explosiva desde 0, ventaja real en asfalto mojado y derrape controlado de las 4 ruedas.
   - Parámetros NFS Most Wanted: `steering_response`, `drift_slip_factor`, `stability_assist`, `suspension_stiffness`.
3. `GameData` escanea automáticamente `res://resources/cars/` al arrancar: tu nuevo auto aparece solo en el menú `[TAB] -> Mi Auto` para comprarlo o probarlo gratis.

3. CONDUCCIÓN ESTILO NEED FOR SPEED: MOST WANTED
- Respuesta rápida de dirección sensible a la velocidad.
- Transferencia longitudinal de peso al acelerar/frenar y balanceo real de carrocería.
- Asistencia de contravolante (`stability_assist`) para sostener derrapes sin trompos incontrolables.
- Impulso de salida de derrape ("Drift Exit Surge") al soltar el freno de mano con acelerador a fondo.
- Cámara dinámica estilo NFS MW que acompaña el ángulo de derrape y se abre al activar Nitro.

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
