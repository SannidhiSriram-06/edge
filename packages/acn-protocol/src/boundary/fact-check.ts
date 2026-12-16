import { Rpc } from "@effect/rpc"
import { Schema } from "effect"
import { atMostOnce, replaySafe } from "../transport/recovery"

// Checking an answer against the web. This is the one place a chat's text leaves the computer, and only when asked:
// the question and answer go to Exa, with the user's own API key.

export const FactVerdict = Schema.Literal("correct", "wrong", "unverified")
export type FactVerdict = typeof FactVerdict.Type

export const FactClaim = Schema.Struct({
  claim: Schema.String,
  verdict: FactVerdict,
  /** What is right, where the claim is wrong; otherwise a short reason. */
  explanation: Schema.String,
  /** A page the search returned that bears on the claim, if the check named one. */
  source: Schema.NullOr(Schema.Struct({ title: Schema.String, url: Schema.String })),
})
export type FactClaim = typeof FactClaim.Type

export const FactCheckReport = Schema.Struct({
  claims: Schema.Array(FactClaim),
  sources: Schema.Array(Schema.Struct({ title: Schema.String, url: Schema.String })),
})
export type FactCheckReport = typeof FactCheckReport.Type

export class FactCheckFailed extends Schema.TaggedError<FactCheckFailed>()("FactCheckFailed", {
  reason: Schema.Literal("no_key", "rejected", "unreachable", "unreadable", "storage"),
}) {}

export const FactCheck = {
  /** Whether an Exa API key is saved. The key itself is never sent back. */
  status: Rpc.make("GetFactCheckStatus", {
    payload: Schema.Struct({}),
    success: Schema.Struct({ configured: Schema.Boolean }),
    error: FactCheckFailed,
  }).pipe(replaySafe),
  /** Saves the key, or removes it when null. */
  setKey: Rpc.make("SetFactCheckKey", {
    payload: Schema.Struct({ key: Schema.NullOr(Schema.String.pipe(Schema.minLength(1), Schema.maxLength(512))) }),
    success: Schema.Void,
    error: FactCheckFailed,
  }).pipe(replaySafe),
  check: Rpc.make("CheckAnswerFacts", {
    payload: Schema.Struct({
      question: Schema.String.pipe(Schema.maxLength(1_048_576)),
      answer: Schema.String.pipe(Schema.minLength(1), Schema.maxLength(1_048_576)),
    }),
    success: FactCheckReport,
    error: FactCheckFailed,
    // Each check spends the user's search credit, so a lost reply is never silently asked again.
  }).pipe(atMostOnce),
}
