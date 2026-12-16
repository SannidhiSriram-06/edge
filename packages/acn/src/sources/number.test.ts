import { DateTime, Option } from "effect"
import { describe, expect, it } from "vitest"
import { type ChatMessage, MessageId, type SourcePassage } from "@magnitudedev/acn-protocol"
import { numberPassages } from "./number"

const found = (path: string, text: string) => ({ path, locator: { _tag: "lines", start: 1, end: 1 } as const, text })

const asked = (folder: string, passages: ReadonlyArray<SourcePassage>): ChatMessage => ({
  _tag: "user",
  id: MessageId.make(`m-${passages.length}`),
  text: "q",
  attachments: [],
  sources: Option.some({ folder, passages, files: 1, skippedCount: 0, skipped: [] }),
  time: DateTime.unsafeMake(0),
})

describe("numberPassages", () => {
  it("numbers from one", () => {
    expect(numberPassages([], "/n", [found("a", "x"), found("b", "y")]).map((p) => p.number)).toEqual([1, 2])
  })

  it("keeps the number of a passage shown before and continues after the highest", () => {
    const history = [asked("/n", [{ number: 1, ...found("a", "x") }, { number: 2, ...found("b", "y") }])]
    expect(numberPassages(history, "/n", [found("c", "z"), found("b", "y"), found("a", "changed")]).map((p) => p.number))
      .toEqual([3, 2, 4])
  })

  it("does not take another folder's passage for the same one", () => {
    const history = [asked("/n", [{ number: 1, ...found("a", "x") }])]
    expect(numberPassages(history, "/other", [found("a", "x")]).map((p) => p.number)).toEqual([2])
  })
})
