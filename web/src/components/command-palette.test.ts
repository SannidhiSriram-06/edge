import { describe, expect, it } from "vitest"
import { matchingCommands, paletteShortcut } from "./command-palette"

const commands = [{ label: "New Chat" }, { label: "Models" }, { label: "Settings" }, { label: "Fix the build script" }]

describe("command palette", () => {
  it("shows every command for an empty search", () => {
    expect(matchingCommands(commands, "  ")).toEqual(commands)
  })
  it("matches every typed word, in any order and case", () => {
    expect(matchingCommands(commands, "BUILD fix").map(c => c.label)).toEqual(["Fix the build script"])
    expect(matchingCommands(commands, "mod").map(c => c.label)).toEqual(["Models"])
    expect(matchingCommands(commands, "nothing like this")).toEqual([])
  })
  it("opens on Cmd+K or Ctrl+K only", () => {
    const key = { key: "k", metaKey: false, ctrlKey: false, altKey: false, shiftKey: false }
    expect(paletteShortcut({ ...key, metaKey: true })).toBe(true)
    expect(paletteShortcut({ ...key, key: "K", ctrlKey: true })).toBe(true)
    expect(paletteShortcut(key)).toBe(false)
    expect(paletteShortcut({ ...key, metaKey: true, shiftKey: true })).toBe(false)
  })
})
