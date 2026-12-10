export default function App() {
  return (
    <main className="min-h-screen w-full overflow-y-auto bg-[#090b0f] px-6 py-10 text-slate-200">
      <div className="mx-auto max-w-3xl space-y-6">
        <header className="border-l-2 border-amber-400 pl-4">
          <p className="font-mono-tabular text-xs uppercase tracking-widest text-amber-400">
            Godot 4.7 · Proyecto Nativo
          </p>
          <h1 className="font-display mt-1 text-3xl font-bold tracking-tight text-white">
            APEX SHIFT
          </h1>
          <p className="mt-1 text-sm text-slate-400">
            La vista web 3D fue removida. Todo el código y los recursos viven en{' '}
            <code className="text-cyan-300">godot_project/</code>.
          </p>
        </header>

        <section className="grid gap-4 sm:grid-cols-2">
          <div className="border border-white/10 bg-[#10131a] p-4">
            <h2 className="font-display text-sm font-bold uppercase tracking-wider text-amber-300">
              1. Abrir en Godot
            </h2>
            <p className="mt-2 text-xs leading-relaxed text-slate-300">
              Descargá o pulleá el proyecto e importá{' '}
              <code className="text-cyan-300">godot_project/project.godot</code> en Godot 4.7
              (compatible 4.3+). Ejecutá con <strong className="text-white">F5</strong>.
            </p>
          </div>

          <div className="border border-white/10 bg-[#10131a] p-4">
            <h2 className="font-display text-sm font-bold uppercase tracking-wider text-cyan-300">
              2. Agregar Autos Nuevos (Sin Código)
            </h2>
            <p className="mt-2 text-xs leading-relaxed text-slate-300">
              Duplicá cualquier <code className="text-amber-300">.tres</code> en{' '}
              <code className="text-cyan-300">godot_project/resources/cars/</code>, asignale tu{' '}
              <code className="text-cyan-300">.glb</code> y editá tracción, peso, batalla y trocha
              desde el Inspector.
            </p>
          </div>
        </section>

        <section className="border border-white/10 bg-[#10131a] p-5">
          <h2 className="font-display text-sm font-bold uppercase tracking-wider text-white">
            Arquitectura Modular y Conducción Estilo NFS Most Wanted
          </h2>
          <ul className="mt-3 space-y-2 text-xs text-slate-300">
            <li>
              <strong className="text-amber-300">CarSpec (Resource):</strong> Define{' '}
              <code>drivetrain</code> (FWD / RWD / AWD), <code>wheelbase_m</code>,{' '}
              <code>track_width_m</code>, <code>base_weight_kg</code>,{' '}
              <code>front_weight_bias</code>, respuesta de giro y factor de derrape.
            </li>
            <li>
              <strong className="text-amber-300">Detección Automática .glb:</strong> Si cargás un{' '}
              <code>.glb</code> con <code>Wheel_FL..RR</code>, mide automáticamente la batalla y
              trocha reales si lo dejás activado.
            </li>
            <li>
              <strong className="text-amber-300">Físicas NFS MW:</strong> Transferencia de peso en
              frenado/aceleración, mordida rápida de dirección, ángulo de deslizamiento controlable
              según tracción, asistencia de contravolante y cámara dinámica de persecución.
            </li>
          </ul>
        </section>
      </div>
    </main>
  );
}
