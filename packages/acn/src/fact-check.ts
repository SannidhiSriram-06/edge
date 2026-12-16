import { HttpClient } from "@effect/platform"
import { Context, Effect, Layer, Option, Schema } from "effect"
import { FactCheckFailed, FactVerdict, type FactCheckReport } from "@magnitudedev/acn-protocol"
import { createExaWebSearch } from "@magnitudedev/providers"
import { MagnitudeStorage } from "@magnitudedev/storage"

const PROVIDER = "exa"
const QUESTION_CHARS = 500
const ANSWER_CHARS = 4_000

/** Exa synthesizes this from what it finds; its limit is ten properties over two levels. */
const OUTPUT = {
  type: "object",
  required: ["claims"],
  properties: {
    claims: {
      type: "array",
      description: "Up to 8 factual claims made by the answer, each checked against the search results.",
      items: {
        type: "object",
        required: ["claim", "verdict", "explanation"],
        properties: {
          claim: { type: "string", description: "The claim as the answer states it, in one sentence." },
          verdict: { type: "string", enum: ["correct", "wrong", "unverified"], description: "unverified when the results neither support nor contradict it." },
          explanation: { type: "string", description: "If wrong, what is right. Otherwise why, briefly." },
          source: { type: "string", description: "URL of the search result this verdict rests on." },
        },
      },
    },
  },
}

const Output = Schema.Struct({
  claims: Schema.Array(Schema.Struct({
    claim: Schema.String,
    verdict: FactVerdict,
    explanation: Schema.String,
    source: Schema.optional(Schema.String),
  })),
})

const cut = (text: string, chars: number) => text.length > chars ? `${text.slice(0, chars)}…` : text

export const factCheckQuery = (question: string, answer: string) =>
  `Fact-check this answer. Judge only what the answer claims, against current sources.\n\nQuestion: ${cut(question, QUESTION_CHARS)}\n\nAnswer: ${cut(answer, ANSWER_CHARS)}`

/** The report from a search's synthesized object; a source is kept only if the search actually returned it. */
export const factCheckReport = (
  data: unknown,
  sources: ReadonlyArray<{ readonly title: string; readonly url: string }>,
): Option.Option<FactCheckReport> =>
  Option.map(Schema.decodeUnknownOption(Output)(data), ({ claims }) => ({
    claims: claims.map(({ claim, verdict, explanation, source }) => ({
      claim,
      verdict,
      explanation,
      source: sources.find((found) => found.url === source) ?? null,
    })),
    sources: sources.map(({ title, url }) => ({ title, url })),
  }))

export interface FactChecker {
  readonly status: Effect.Effect<{ readonly configured: boolean }, FactCheckFailed>
  readonly setKey: (key: string | null) => Effect.Effect<void, FactCheckFailed>
  readonly check: (question: string, answer: string) => Effect.Effect<FactCheckReport, FactCheckFailed>
}
export const FactChecker = Context.GenericTag<FactChecker>("@magnitudedev/acn/FactChecker")

export const FactCheckerLive = Layer.effect(FactChecker, Effect.gen(function* () {
  const storage = yield* MagnitudeStorage
  const http = yield* HttpClient.HttpClient
  const storageFailed = () => new FactCheckFailed({ reason: "storage" })
  const saved = storage.auth.get(PROVIDER).pipe(
    Effect.mapError(storageFailed),
    Effect.map((info) => info?.type === "api" ? Option.some(info.key) : Option.none<string>()),
  )
  return FactChecker.of({
    status: Effect.map(saved, (key) => ({ configured: Option.isSome(key) })),
    setKey: (key) => (key === null
      ? storage.auth.remove(PROVIDER)
      : storage.auth.set(PROVIDER, { type: "api", key: key.trim() })
    ).pipe(Effect.mapError(storageFailed)),
    check: (question, answer) => Effect.gen(function* () {
      const key = yield* saved
      if (Option.isNone(key)) return yield* new FactCheckFailed({ reason: "no_key" })
      // Synthesis takes longer than a plain search.
      const found = yield* createExaWebSearch({ apiKey: key.value, timeout: "60 seconds" }).webSearch(factCheckQuery(question, answer), OUTPUT).pipe(
        Effect.provideService(HttpClient.HttpClient, http),
        Effect.mapError((error) => new FactCheckFailed({
          reason: error._tag === "WebSearchRejected" ? "rejected" : error._tag === "WebSearchInvalidResponse" ? "unreadable" : "unreachable",
        })),
      )
      return yield* Option.match(factCheckReport(found.data, found.sources), {
        onNone: () => Effect.fail(new FactCheckFailed({ reason: "unreadable" })),
        onSome: Effect.succeed,
      })
    }),
  })
}))
