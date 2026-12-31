import { describe, expect, it } from "vitest"
import { memoryUsedBytes } from "./system-memory"

const sample = `Mach Virtual Memory Statistics: (page size of 16384 bytes)
Pages free:                               4000.
Pages wired down:                          300.
Pages purgeable:                            50.
"Translation faults":                   123456.
Anonymous pages:                          1000.
Pages occupied by compressor:              200.
`

describe("memoryUsedBytes", () => {
  it("adds app, wired and compressed memory", () => {
    expect(memoryUsedBytes(sample)).toBe((1000 - 50 + 300 + 200) * 16384)
  })
  it("reports nothing when a figure is missing", () => {
    expect(memoryUsedBytes(sample.replace("Anonymous pages", "Other"))).toBeNull()
  })
})
