import type { ReactNode } from "react"

export function SettingsGroup({ label, children }: { label?: string; children: ReactNode }) {
  return <section aria-label={label} className={label === undefined ? "mt-4 first:mt-0" : "mt-7"}>
    {label !== undefined && <h2 className="mb-2 px-1 text-xs font-medium uppercase tracking-wide text-slate-500">{label}</h2>}
    <div className="divide-y divide-slate-200 overflow-hidden rounded-xl border border-slate-200 bg-card shadow-card dark:divide-slate-750 dark:border-slate-750">{children}</div>
  </section>
}
export function SettingsRow({ label, hint, alert, control, children, nested = false }: { label: ReactNode; hint?: ReactNode; alert?: ReactNode; control?: ReactNode; children?: ReactNode; nested?: boolean }) {
  return <div className={nested ? "bg-slate-50 py-2.5 pl-6 pr-4 dark:bg-slate-900/40 md:pl-10" : "px-[22px] py-4"}>
    <div className="flex flex-col items-start gap-2 md:flex-row md:items-center md:justify-between md:gap-6">
      <div className="min-w-0"><p className={nested ? "text-[13px] font-medium" : "text-[15px] font-medium"}>{label}</p>
        {hint && <div className="mt-0.5 text-[13px] text-slate-600 dark:text-slate-400">{hint}</div>}

      </div>
      {control && <div className="flex shrink-0 flex-wrap items-center gap-2 md:flex-nowrap">{control}</div>}
    </div>
    {alert && <div className="mt-2">{alert}</div>}
    {children}
  </div>
}
