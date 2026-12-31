import { describe, expect, it } from "vitest"
import { memoryUsedBytes } from "./system-memory"

const sample = `Mach Virtual Memory Statistics: (page size of 16384 bytes)
Pages free:                               4000.
Pages wired down:                          300.
"Translation faults":                   123456.
File-backed pages:                        1000.
`

describe("memoryUsedBytes", () => {
  it("counts everything that is neither free nor file cache", () => {
    expect(memoryUsedBytes(sample, 10_000 * 16384)).toBe(5000 * 16384)
  })
  it("reports nothing when a figure is missing", () => {
    expect(memoryUsedBytes(sample.replace("File-backed pages", "Other"), 10_000 * 16384)).toBeNull()
  })
})
