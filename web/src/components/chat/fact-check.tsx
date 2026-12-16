import { Cause, Option } from "effect"
import { Result } from "@effect-atom/atom-react"
import { FactCheckFailed, type FactCheckReport, type FactVerdict } from "@magnitudedev/sdk"
import { ArrowUpRightIcon, CircleNotchIcon, XIcon } from "@phosphor-icons/react"

const VERDICTS: Record<FactVerdict, { readonly label: string; readonly tone: string }> = {
  correct: { label: "Correct", tone: "bg-green-200 text-green-700 dark:bg-green-800 dark:text-green-300" },
  wrong: { label: "Wrong", tone: "bg-orange-200 text-orange-700 dark:bg-blue-800 dark:text-orange-400" },
  unverified: { label: "Couldn’t verify", tone: "bg-slate-100 text-slate-600 dark:bg-slate-800 dark:text-slate-300" },
}

const FAILURES: Record<FactCheckFailed["reason"], string> = {
  no_key: "Add your Exa API key in Settings → General to check facts.",
  rejected: "Exa refused the request. Check your API key and its credit.",
  unreachable: "Couldn’t reach Exa. Check your internet connection and try again.",
  unreadable: "Exa’s answer couldn’t be read. Try again.",
  storage: "Your saved API key couldn’t be read.",
}

export const failureText = (cause: Cause.Cause<unknown>): string => Option.match(Cause.failureOption(cause), {
  onNone: () => "The check didn’t finish. Try again.",
  onSome: (error) => error instanceof FactCheckFailed ? FAILURES[error.reason] : "Couldn’t reach the Edge service. Try again.",
})

/** How much held up, of what could be judged at all. */
export const factSummary = ({ claims }: Pick<FactCheckReport, "claims">): string => {
  const count = (verdict: FactVerdict) => claims.filter((claim) => claim.verdict === verdict).length
  const correct = count("correct")
  const judged = correct + count("wrong")
  const unverified = count("unverified")
  if (claims.length === 0) return "No factual claims to check."
  const held = judged === 0 ? "None of the claims could be verified" : `${correct} of ${judged} checked ${judged === 1 ? "claim is" : "claims are"} correct`
  return unverified > 0 && judged > 0 ? `${held} · ${unverified} couldn’t be verified` : held
}

/** A reply's fact check, under it: searching, what failed, or each claim with its verdict. */
export function FactCheckPanel({ state, onClose }: { state: Result.Result<FactCheckReport, unknown>; onClose: () => void }) {
  return <section aria-label="Fact check" className="rounded-xl border border-slate-200 bg-card p-4 shadow-card dark:border-slate-750">
    <div className="flex items-center justify-between gap-3">
      <p className="text-[13px] font-medium">Fact check</p>
      <button type="button" aria-label="Close fact check" onClick={onClose} className="chat-message-action"><XIcon /></button>
    </div>
    {state.waiting || Result.isInitial(state) ? (
      <p role="status" className="mt-2 flex items-center gap-2 text-[13px] text-slate-600 dark:text-slate-300"><CircleNotchIcon className="size-4 motion-safe:animate-spin" />Searching the web…</p>
    ) : Result.isFailure(state) ? (
      <p role="alert" className="mt-2 text-[13px] text-red-600 dark:text-red-400">{failureText(state.cause)}</p>
    ) : (
      <>
        <p className="mt-1 font-serif text-[22px] leading-7">{factSummary(state.value)}</p>
        <ul className="mt-3 space-y-3">
          {state.value.claims.map((claim, index) => <li key={index} className="text-[13px] leading-5">
            <span className={`mr-2 inline-block rounded-[11px] px-2 py-0.5 text-xs font-medium ${VERDICTS[claim.verdict].tone}`}>{VERDICTS[claim.verdict].label}</span>
            <span>{claim.claim}</span>
            <p className="mt-1 text-slate-600 dark:text-slate-400">{claim.explanation}</p>
            {claim.source && <a href={claim.source.url} target="_blank" rel="noreferrer noopener" className="mt-0.5 inline-flex max-w-full items-center gap-1 text-xs text-orange-700 hover:underline dark:text-orange-400"><span className="truncate">{claim.source.title}</span><ArrowUpRightIcon aria-hidden="true" className="size-3 shrink-0" /></a>}
          </li>)}
        </ul>
        <p className="mt-3 text-[11px] leading-4 text-slate-500">Checked with Exa’s web search. It can be wrong too, so open a source for anything that matters.</p>
      </>
    )}
  </section>
}
