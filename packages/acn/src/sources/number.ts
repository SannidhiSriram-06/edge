import { Option } from "effect"
import type { ChatMessage, SourcePassage } from "@magnitudedev/acn-protocol"
import type { FoundPassage } from "./index"

const identity = (folder: string, { path, locator, text }: FoundPassage) => JSON.stringify([folder, path, locator, text])

/**
 * Numbers a search's passages for their chat: one already shown keeps its number, so a citation
 * means one passage throughout, and a new one takes the next.
 */
export const numberPassages = (
  history: ReadonlyArray<ChatMessage>,
  folder: string,
  passages: ReadonlyArray<FoundPassage>,
): ReadonlyArray<SourcePassage> => {
  const shown = new Map<string, number>()
  let last = 0
  for (const message of history) {
    if (message._tag !== "user" || Option.isNone(message.sources)) continue
    for (const passage of message.sources.value.passages) {
      shown.set(identity(message.sources.value.folder, passage), passage.number)
      last = Math.max(last, passage.number)
    }
  }
  return passages.map((passage) => ({ number: shown.get(identity(folder, passage)) ?? ++last, ...passage }))
}
