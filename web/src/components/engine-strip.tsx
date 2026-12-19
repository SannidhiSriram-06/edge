import { shortcut } from "../lib/shortcut"
import { Result } from "@effect-atom/atom-react"
import { Option } from "effect"
import {
  activeLocalModel, deriveHardwareMemoryView, formatLocalModelDisplayName, formatMemoryCapacity, formatModelLoadPercentage,
  isMeasuredModelLoadStage, memoryDomainBarLayout, participatingMemoryDomains, residentModelAllocation, useLocalInferenceHardware, useLocalModels,
} from "@magnitudedev/client-common"

/** The one live fact about the engine, in one line: what is in memory, how much memory is in use, and the way to the palette. */
export function EngineStrip({ onOpenPalette }: { onOpenPalette: () => void }) {
  const models = useLocalModels()
  const hardware = useLocalInferenceHardware()
  const active = Result.isSuccess(models) ? Option.getOrUndefined(activeLocalModel(models.value)) : undefined
  const residency = active?.residency
  const name = active ? formatLocalModelDisplayName(active.model) : null
  const loading = residency?._tag === "Requested" || residency?._tag === "Loading"
  const serving = residency?._tag === "Ready"
  const stopping = residency?._tag === "Stopping"
  const percent = residency?._tag === "Loading" && isMeasuredModelLoadStage(residency.stage) ? formatModelLoadPercentage(residency.fraction) : null
  const memory = Result.isSuccess(hardware)
    ? participatingMemoryDomains(deriveHardwareMemoryView(hardware.value, residency ? residentModelAllocation(residency) : Option.none())).map(memoryDomainBarLayout)
    : []
  const total = memory.reduce((sum, layout) => sum + layout.domain.totalBytes, 0)
  const free = memory.every(layout => layout.freeBytes !== null) ? memory.reduce((sum, layout) => sum + (layout.freeBytes ?? 0), 0) : null
  const modelBytes = memory.reduce((sum, layout) => sum + (layout.modelBytes ?? 0), 0)
  const share = (bytes: number) => `${total > 0 ? Math.min(100, bytes / total * 100) : 0}%`
  const status = serving ? "Serving" : loading ? "Loading" : stopping ? "Stopping" : "Idle"
  const mark = serving ? "bg-green-500 ring-4 ring-green-200 dark:bg-green-400 dark:ring-green-800"
    : loading || stopping ? "bg-orange-500 ring-4 ring-orange-200 motion-safe:animate-pulse-dot dark:ring-blue-800" : "bg-slate-450"
  return <div role="status" className="flex h-12 shrink-0 items-center gap-4 border-t border-slate-200 bg-slate-50 px-5 text-[13px] text-slate-600 dark:border-slate-750 dark:bg-slate-925 dark:text-slate-300">
    <span className="flex min-w-0 items-center gap-2.5">
      <span aria-hidden="true" className={`size-[9px] shrink-0 rounded-full ${mark}`} />
      <span className="truncate">{status}{name ? <> <span className="font-medium text-slate-950 dark:text-slate-50">{name}</span></> : " · nothing in memory"}{percent ? ` · ${percent}` : ""}</span>
    </span>
    <span className="ml-auto flex shrink-0 items-center gap-3.5 text-[12.5px]">
      {total > 0 && free !== null && <>
        <span aria-hidden="true" className="flex h-2 w-24 overflow-hidden rounded-xs bg-slate-100 max-md:hidden dark:bg-slate-800">
          <span className="bg-orange-500" style={{ width: share(modelBytes) }} />
          <span className="ml-auto bg-sand-300 dark:bg-sand-600" style={{ width: share(total - free - modelBytes) }} />
        </span>
        <span className="tabular-nums">{formatMemoryCapacity(total - free)} of {formatMemoryCapacity(total)} in use</span>
      </>}
      <button type="button" onClick={onOpenPalette} className="rounded-[9px] border border-slate-200 bg-card px-2 py-0.5 font-mono text-[11.5px] hover:bg-slate-100 focus-visible:outline-2 focus-visible:outline-orange-500 dark:border-slate-750 dark:hover:bg-slate-800" aria-label="Open command palette">{shortcut("K")}</button>
    </span>
  </div>
}
