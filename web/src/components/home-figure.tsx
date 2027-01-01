import { Result } from "@effect-atom/atom-react"
import type { ReactNode } from "react"
import { deriveHardwareRoles, formatStorageSize, localModelResidency, useLocalInferenceHardware } from "@magnitudedev/client-common"
import type { LocalModel } from "@magnitudedev/sdk"
import { Option } from "effect"
import { formatUsedMemory, useSystemMemory } from "./memory-used"
import { quantOf } from "./models/data"

/** This machine's memory drawn to scale: what is in use now, and what the chosen model would add. */
export function MemoryFigure({ totalBytes, modelBytes, usedBytes, resident, processor }: {
  readonly totalBytes: number
  readonly modelBytes: number
  /** Null where live memory can't be read. */
  readonly usedBytes: number | null
  /** The model is already in memory, so `usedBytes` counts it. */
  readonly resident: boolean
  readonly processor: string | null
}): ReactNode {
  const used = Math.min(usedBytes ?? 0, totalBytes)
  const added = resident ? 0 : Math.min(modelBytes, totalBytes - used)
  const width = (bytes: number) => ({ width: `${bytes / totalBytes * 100}%` })
  return <>
    <div className="memory-figure" aria-hidden="true">
      {usedBytes !== null && <span data-segment="used" style={width(used)} />}
      {added > 0 && <span data-segment="model" style={width(added)} />}
      <span data-segment="free" />
    </div>
    <div className="memory-figure-legend">
      <span>{usedBytes !== null && `${formatUsedMemory(usedBytes)} used · `}{formatStorageSize(modelBytes)} model</span>
      <span>{Math.round(totalBytes / 1024 ** 3)} GB memory{processor ? ` · ${processor}` : ""}</span>
    </div>
  </>
}

/** The chosen model's size against this machine's memory. */
export function HomeFigure({ model }: { readonly model: LocalModel }): ReactNode {
  const hardware = useLocalInferenceHardware()
  const memory = useSystemMemory()
  if (!Result.isSuccess(hardware)) return null
  const quant = quantOf(model, deriveHardwareRoles(hardware.value).servingMemory)
  const resident = Option.exists(localModelResidency(model), ({ _tag }) => _tag === "Loading" || _tag === "Ready" || _tag === "Stopping")
  return <figure className="home-figure chat-column mx-auto w-full">
    <MemoryFigure totalBytes={hardware.value.totalSystemMemoryBytes} modelBytes={quant.sizeBytes}
      usedBytes={memory?.usedBytes ?? null} resident={resident} processor={Option.getOrNull(hardware.value.processor)} />
    {quant.fits && <figcaption>Fig. 1 — {model.presentation.displayName} fits in memory.</figcaption>}
  </figure>
}
