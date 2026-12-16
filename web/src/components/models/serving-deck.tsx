import { Result } from "@effect-atom/atom-react"
import { ChatCircleIcon, SquareIcon } from "@phosphor-icons/react"
import { Option } from "effect"
import {
  activeLocalModel, deriveHardwareMemoryView, formatLocalModelDisplayName, formatMemoryCapacity, formatModelLoadPercentage,
  isMeasuredModelLoadStage, memoryDomainBarLayout, participatingMemoryDomains, residentModelAllocation,
  useLocalInferenceHardware, useLocalModelMutations, useLocalModels, useLocalModelStopStatus,
} from "@magnitudedev/client-common"
import { useNavigate } from "../../session"
import { MemoryFigures } from "../memory-breakdown"
import { Button } from "../ui/button"

/**
 * The one leading object of the Models page: the model in memory with its memory bar and what to do with it, or, with
 * nothing loaded, a quiet line saying so. It reads the same atoms as Settings → General.
 */
export function ServingDeck() {
  const models = useLocalModels()
  const hardware = useLocalInferenceHardware()
  const { stop } = useLocalModelMutations()
  const stopping = useLocalModelStopStatus()
  const navigate = useNavigate()
  const active = Result.isSuccess(models) ? Option.getOrUndefined(activeLocalModel(models.value)) : undefined
  if (active === undefined) {
    return <section aria-label="In memory" className="mb-4 rounded-3xl border border-slate-200 bg-card px-[22px] py-4 shadow-card dark:border-slate-750">
      <p className="text-[13px] font-semibold">Nothing in memory</p>
      <p className="text-[13px] text-slate-600 dark:text-slate-400">Load a model below. Your fans will let you know.</p>
    </section>
  }
  const residency = active.residency
  const loading = residency?._tag === "Requested" || residency?._tag === "Loading"
  const serving = residency?._tag === "Ready"
  const percent = residency?._tag === "Loading" && isMeasuredModelLoadStage(residency.stage) ? formatModelLoadPercentage(residency.fraction) : null
  const allocation = residentModelAllocation(residency)
  const inMemory = Result.isSuccess(hardware)
    ? participatingMemoryDomains(deriveHardwareMemoryView(hardware.value, allocation)).map(memoryDomainBarLayout).reduce((sum, layout) => sum + (layout.modelBytes ?? 0), 0)
    : 0
  // The amount and its own unit, so a model under 1 GB reads "755 MB in memory", never "755 MB" over "GB in memory".
  const [inMemoryAmount, inMemoryUnit] = formatMemoryCapacity(inMemory).split(" ") as [string, string]
  const state = serving ? "Serving" : loading ? (percent ? `Loading ${percent}` : "Loading") : "Stopping"
  return <section aria-label="In memory" className="serving-deck mb-4 rounded-3xl border border-slate-200 bg-card p-1.5 shadow-card dark:border-slate-750">
    <div className="flex items-start justify-between gap-6 px-4 pt-3">
      <div className="min-w-0">
        <span className={`inline-flex items-center gap-1.5 rounded-[11px] px-2.5 py-1 text-xs font-medium leading-4 ${serving ? "bg-green-200 text-green-700 dark:bg-green-800 dark:text-green-300" : "bg-orange-200 text-orange-700 dark:bg-blue-800 dark:text-orange-400"}`}>
          <span aria-hidden="true" className={`size-[7px] rounded-full ${serving ? "bg-green-500 dark:bg-green-400" : "bg-orange-500"}`} />{state}
        </span>
        <h2 className="mt-3.5 truncate font-serif text-[36px] font-normal leading-[1.1]">{formatLocalModelDisplayName(active.model)}</h2>
      </div>
      {inMemory > 0 && <div className="shrink-0 text-right">
        <div className="font-serif text-[56px] leading-[0.95] tabular-nums">{inMemoryAmount}<span className="text-2xl text-slate-600 dark:text-slate-300"> {inMemoryUnit}</span></div>
        <div className="mt-1 text-[13px] text-slate-600 dark:text-slate-300">in memory</div>
      </div>}
    </div>
    <MemoryFigures allocation={Result.isSuccess(models) ? allocation : null} hardware={Result.value(hardware)} pendingLabel="Available once loaded" />
    <div className="flex items-center gap-2.5 px-4 pb-3 pt-2">
      {serving && <Button size="lg" onClick={() => navigate("chat")}><ChatCircleIcon />Chat with it</Button>}
      <Button size="lg" variant="outline" disabled={stopping.pending || residency?._tag === "Stopping"} onClick={() => stop()}><SquareIcon />{loading ? "Cancel" : "Stop"}</Button>
    </div>
  </section>
}
