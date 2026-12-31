import { execFile } from "node:child_process"
import { totalmem } from "node:os"
import type { SystemMemory } from "@magnitudedev/acn-protocol"
import { Effect } from "effect"

/**
 * Activity Monitor's "Memory Used" from `vm_stat` output: app memory (anonymous pages less
 * purgeable ones) plus wired and compressed pages. Null when a figure is missing.
 */
export const memoryUsedBytes = (vmStat: string): number | null => {
  const pageSize = /page size of (\d+) bytes/.exec(vmStat)?.[1]
  const pages = (label: string) => new RegExp(`^${label}:\\s+(\\d+)\\.`, "m").exec(vmStat)?.[1]
  const anonymous = pages("Anonymous pages")
  const purgeable = pages("Pages purgeable")
  const wired = pages("Pages wired down")
  const compressed = pages("Pages occupied by compressor")
  if (!pageSize || !anonymous || !purgeable || !wired || !compressed) return null
  return (Number(anonymous) - Number(purgeable) + Number(wired) + Number(compressed)) * Number(pageSize)
}

const vmStat = Effect.async<string, Error>((resume, signal) => {
  execFile("/usr/bin/vm_stat", { signal, timeout: 5_000 }, (error, stdout) =>
    resume(error ? Effect.fail(error) : Effect.succeed(stdout)))
})

export const readSystemMemory: Effect.Effect<SystemMemory> = process.platform !== "darwin"
  ? Effect.succeed({ _tag: "Unavailable" })
  : vmStat.pipe(
    Effect.map((output): SystemMemory => {
      const usedBytes = memoryUsedBytes(output)
      return usedBytes === null ? { _tag: "Unavailable" } : { _tag: "Available", usedBytes, totalBytes: totalmem() }
    }),
    Effect.catchAll(error => Effect.logWarning("Could not read system memory", error).pipe(
      Effect.as<SystemMemory>({ _tag: "Unavailable" }))),
  )
