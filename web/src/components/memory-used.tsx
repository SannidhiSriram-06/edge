import { Result, useAtomValue } from "@effect-atom/atom-react"
import { Option } from "effect"
import type { ReactNode } from "react"
import type { LocalInferenceHardware } from "@magnitudedev/sdk"
import { useAgentClient } from "@magnitudedev/client-common"

/** Two decimals in GB, as Activity Monitor shows it; megabytes below 1 GB. */
export const formatUsedMemory = (bytes: number): string => bytes < 1024 ** 3
  ? `${Math.round(bytes / 1024 ** 2)} MB`
  : `${(bytes / 1024 ** 3).toFixed(2)} GB`

/**
 * `hardware` with the shared memory domain's free figure taken from the same sample as "Memory Used",
 * so the memory bar adds up to it. For display only: whether a model fits is the engine's figure.
 */
export function useHardwareAsCounted(hardware: Option.Option<LocalInferenceHardware>): Option.Option<LocalInferenceHardware> {
  const client = useAgentClient()
  const result = useAtomValue(client.Models.GetSystemMemory({})).result
  if (!Result.isSuccess(result) || result.value._tag !== "Available") return hardware
  const { usedBytes } = result.value
  return Option.map(hardware, value => ({
    ...value,
    memoryDomains: value.memoryDomains.map(domain => domain.kind === "PhysicalDevice"
      ? domain
      : { ...domain, availableBytes: Option.some(Math.max(0, domain.totalBytes - usedBytes)) }),
  }))
}

/** The host's "Memory Used", refreshed every few seconds. Renders nothing where it can't be read. */
export function MemoryUsed({ className }: { readonly className?: string }): ReactNode {
  const client = useAgentClient()
  const result = useAtomValue(client.Models.GetSystemMemory({})).result
  if (!Result.isSuccess(result) || result.value._tag !== "Available") return null
  const { usedBytes, totalBytes } = result.value
  return <span className={className} data-memory-used={usedBytes}>
    Memory Used <strong>{formatUsedMemory(usedBytes)}</strong> of {Math.round(totalBytes / 1024 ** 3)} GB
  </span>
}
