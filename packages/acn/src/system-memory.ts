import { execFile } from "node:child_process"
import { totalmem } from "node:os"
import type { SystemMemory } from "@magnitudedev/acn-protocol"
import { Effect } from "effect"

/**
 * Activity Monitor's "Memory Used" from `vm_stat` output: all physical memory that is neither free
 * nor file cache. Its app, wired and compressed figures add up to less, because memory the kernel
 * holds outside the page counts is used too. Null when a figure is missing.
 */
export const memoryUsedBytes = (vmStat: string, totalBytes: number): number | null => {
  const pageSize = /page size of (\d+) bytes/.exec(vmStat)?.[1]
  const pages = (label: string) => new RegExp(`^${label}:\\s+(\\d+)\\.`, "m").exec(vmStat)?.[1]
  const free = pages("Pages free")
  const fileBacked = pages("File-backed pages")
  if (!pageSize || !free || !fileBacked) return null
  return Math.max(0, totalBytes - (Number(free) + Number(fileBacked)) * Number(pageSize))
}

const vmStat = Effect.async<string, Error>((resume, signal) => {
  execFile("/usr/bin/vm_stat", { signal, timeout: 5_000 }, (error, stdout) =>
    resume(error ? Effect.fail(error) : Effect.succeed(stdout)))
})

export const readSystemMemory: Effect.Effect<SystemMemory> = process.platform !== "darwin"
  ? Effect.succeed({ _tag: "Unavailable" })
  : vmStat.pipe(
    Effect.map((output): SystemMemory => {
      const totalBytes = totalmem()
      const usedBytes = memoryUsedBytes(output, totalBytes)
      return usedBytes === null ? { _tag: "Unavailable" } : { _tag: "Available", usedBytes, totalBytes }
    }),
    Effect.catchAll(error => Effect.logWarning("Could not read system memory", error).pipe(
      Effect.as<SystemMemory>({ _tag: "Unavailable" }))),
  )
