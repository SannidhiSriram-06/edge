import { Result } from "@effect-atom/atom-react"
import type { ReactNode } from "react"
import { deriveHardwareRoles, formatStorageSize, useLocalInferenceHardware } from "@magnitudedev/client-common"
import type { LocalModel } from "@magnitudedev/sdk"
import { Option } from "effect"
import { quantOf } from "./models/data"

/** The chosen model's size against this machine's memory, drawn to scale. */
export function HomeFigure({ model }: { readonly model: LocalModel }): ReactNode {
  const hardware = useLocalInferenceHardware()
  if (!Result.isSuccess(hardware)) return null
  const quant = quantOf(model, deriveHardwareRoles(hardware.value).servingMemory)
  const total = hardware.value.totalSystemMemoryBytes
  const processor = Option.getOrNull(hardware.value.processor)
  return <figure className="home-figure chat-column mx-auto w-full">
    <div className="memory-figure" aria-hidden="true">
      <span style={{ width: `${Math.min(100, quant.sizeBytes / total * 100)}%` }} />
      <span />
    </div>
    <div className="memory-figure-legend">
      <span>{formatStorageSize(quant.sizeBytes)} model</span>
      <span>{Math.round(total / 1024 ** 3)} GB memory{processor ? ` · ${processor}` : ""}</span>
    </div>
    {quant.fits && <figcaption>Fig. 1 — {model.presentation.displayName} fits in memory.</figcaption>}
  </figure>
}
