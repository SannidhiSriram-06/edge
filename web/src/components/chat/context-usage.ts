import { Option } from "effect"
import { type ChatAssistantMessage, type ChatMessage, responseMetrics } from "@magnitudedev/sdk"

export type ContextPart = "system" | "yours" | "replies" | "thinking" | "passages" | "other"

export interface ContextUsage {
  /** The tokens the conversation holds now, as the engine counted them for its latest reply. */
  readonly used: number
  /** How they divide, estimated from the length of each part's text; "other" is what text doesn't account for. */
  readonly parts: ReadonlyArray<{ readonly part: ContextPart; readonly tokens: number }>
}

/** English text averages about four characters a token. */
const tokensOf = (chars: number) => Math.round(chars / 4)

const lastReported = (messages: ReadonlyArray<ChatMessage>): ChatAssistantMessage | undefined =>
  messages.findLast((message): message is ChatAssistantMessage =>
    message._tag === "assistant" && Option.isSome(responseMetrics(message).inputTokens))

/** What fills the context window, once a reply has been measured; nothing before that. */
export const contextUsage = (messages: ReadonlyArray<ChatMessage>): Option.Option<ContextUsage & { readonly model: string }> => {
  const reply = lastReported(messages)
  if (reply === undefined) return Option.none()
  const metrics = responseMetrics(reply)
  const used = Option.getOrElse(metrics.inputTokens, () => 0) + Option.getOrElse(metrics.outputTokens, () => 0)
  const through = messages.slice(0, messages.indexOf(reply) + 1)
  let yours = 0
  let replies = 0
  let thinking = 0
  let passages = 0
  for (const message of through) {
    if (message._tag === "user") {
      yours += message.text.length
      passages += Option.match(message.sources, { onNone: () => 0, onSome: (sources) => sources.passages.reduce((sum, passage) => sum + passage.text.length, 0) })
    } else {
      for (const part of message.content) {
        if (part._tag === "text") replies += part.text.length
        else thinking += part.text.length
      }
    }
  }
  const counted = [
    { part: "system" as const, tokens: tokensOf(reply.settings.systemPrompt.length) },
    { part: "yours" as const, tokens: tokensOf(yours) },
    { part: "replies" as const, tokens: tokensOf(replies) },
    { part: "thinking" as const, tokens: tokensOf(thinking) },
    { part: "passages" as const, tokens: tokensOf(passages) },
  ]
  const estimated = counted.reduce((sum, { tokens }) => sum + tokens, 0)
  // The total is the engine's; estimates that overshoot it are scaled to fit inside it.
  const scale = estimated > used && estimated > 0 ? used / estimated : 1
  const parts = counted.map(({ part, tokens }) => ({ part, tokens: Math.round(tokens * scale) }))
  const other = used - parts.reduce((sum, { tokens }) => sum + tokens, 0)
  return Option.some({
    used,
    model: reply.model,
    parts: [...parts, { part: "other" as const, tokens: Math.max(0, other) }].filter(({ tokens }) => tokens > 0),
  })
}
