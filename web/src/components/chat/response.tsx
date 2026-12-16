import { memo, useMemo, type ReactNode } from "react"
import { DateTime, Option } from "effect"
import {
  type ChatAssistantMessage,
  responseExceedsContext,
  responseMetrics,
  responseStatusText,
} from "@magnitudedev/sdk"
import { ArrowCounterClockwiseIcon, CaretDownIcon, LightningIcon, PlusIcon } from "@phosphor-icons/react"
import Markdown, { type Components } from "react-markdown"
import remarkGfm from "remark-gfm"
import { CopyText, SentAt, ThinkingFor, number, seconds, tokens } from "./shared"
import { ChatCodeBlock } from "./code-block"
import { artifactOf, opensInPanel, type Artifact } from "./artifacts"
import { rehypeLongTokens } from "./long-tokens"
import { CITATION_HREF, rehypeCitations } from "./citations"
import { PassageDialog, ResponseSourceList, type ResponseSources, useOpenPassage } from "./sources"
import { FailureDetails } from "../failure-details"
import { wordsPerSecond } from "../../lib/speed"

const CHIP = "inline-flex items-center gap-1.5 rounded-[11px] bg-slate-100 px-2.5 py-1 font-medium leading-4 whitespace-nowrap tabular-nums dark:bg-slate-800"
/** A response's parts of one kind, joined in order. */
const partsText = (response: ChatAssistantMessage, part: "text" | "reasoning") =>
  response.content.flatMap((p) => (p._tag === part ? [p.text] : [])).join("")

export function ChatResponse({
  response: g,
  retry,
  newChat,
  notify,
  openInPanel,
  compare,
  sources,
}: {
  response: ChatAssistantMessage
  retry?: () => void
  newChat?: () => void
  notify: (text: string) => void
  /** Opens a finished response's code block in the side panel. */
  openInPanel?: (artifact: Artifact) => void
  /** The action that asks another model the same, where this response can be compared. */
  compare?: ReactNode
  /** The passages the response was given and can cite. */
  sources?: ResponseSources
}) {
  const cited = useOpenPassage(sources)
  const m = responseMetrics(g)
  const content = partsText(g, "text")
  const reasoning = partsText(g, "reasoning")
  const running = Option.isNone(g.end)
  const thinkingSince = running && g.content.at(-1)?._tag === "reasoning"
    ? g.content.find((part) => part._tag === "reasoning")?.time.started
    : undefined
  const { label, problem: failure, detail } = responseStatusText(g)
  // Every measurement the engine reported, condensed onto one line; a bare number gets a word only where it'd be ambiguous.
  const at = (speed: Option.Option<number>) => Option.match(speed, { onNone: () => "", onSome: (n) => ` at ${Math.round(n).toLocaleString()} tok/s` })
  const metrics = [
    // Prefill counts the tokens it computed, the ones its speed covers; those the cache already held follow.
    Option.map(m.inputTokens, (n) => {
      const cached = Option.getOrElse(m.cachedTokens, () => 0)
      return `Prefill ${tokens(n - cached)}${at(m.prefillTokensPerSecond)}${cached > 0 ? ` (${number(cached)} cached)` : ""}`
    }),
    Option.map(m.outputTokens, (n) => `Decode ${tokens(n)}${at(m.tokensPerSecond)}`),
    Option.map(m.ttftMs, (n) => `TTFT ${seconds(n)}`),
    Option.map(m.totalMs, (n) => `${seconds(n)} total`),
    label,
  ].flatMap(Option.toArray)
  return (
    <article aria-label="Assistant response" className="chat-hover-group">
      {reasoning && (
        <details className="mb-3">
          <summary className="cursor-pointer py-1 text-xs text-slate-500 dark:text-slate-400">
            {thinkingSince !== undefined
              ? <ThinkingFor started={DateTime.toEpochMillis(thinkingSince)} />
              : running && !content
              ? "Thinking"
              : Option.match(m.thoughtForMs, {
                  onNone: () => "Thought process",
                  onSome: (ms) => `Thought for ${seconds(ms)}`,
                })}
          </summary>
          <div className="mt-2 whitespace-pre-wrap break-words rounded-lg border border-dashed border-slate-300 p-3 text-[13px] leading-6 text-slate-600 dark:border-slate-700 dark:text-slate-400">
            {reasoning}
          </div>
        </details>
      )}
      {content && (
        <ChatMarkdown content={content} notify={notify} openInPanel={running ? undefined : openInPanel} known={sources?.known} onCite={cited.open} />
      )}
      {sources && !running && <ResponseSourceList sources={sources} text={content} onOpen={cited.open} />}
      {cited.passage && <PassageDialog passage={cited.passage} onClose={cited.close} notify={notify} />}
      {!running && (
        <>
          {Option.isSome(failure) && (
            <p
              role="alert"
              className="mt-3 text-xs leading-5 text-red-600 dark:text-red-400"
            >
              {failure.value}
            </p>
          )}
          {Option.isSome(detail) && (
            <FailureDetails text={detail.value} notify={notify} />
          )}
          {metrics.length > 0 && (
            // Speed in plain words; every measurement the engine reported stays one click away.
            <div className="mt-4 flex flex-wrap items-center gap-2.5 text-xs text-slate-600 dark:text-slate-300">
              {Option.isSome(m.tokensPerSecond) && <span className={CHIP}><LightningIcon aria-hidden="true" className="size-3.5" />About {wordsPerSecond(m.tokensPerSecond.value)} words a second</span>}
              <details className="group min-w-0 open:basis-full">
                <summary className="inline-flex cursor-pointer list-none items-center gap-1 py-1 text-slate-500 hover:text-slate-950 dark:hover:text-slate-50 [&::-webkit-details-marker]:hidden">
                  Details<CaretDownIcon aria-hidden="true" className="size-3 transition-transform group-open:rotate-180" />
                </summary>
                <p className="mt-2 font-mono text-xs tabular-nums text-slate-500 dark:text-slate-400">{metrics.join(" · ")}</p>
              </details>
            </div>
          )}
          <div className="mt-1 flex items-center">
            <span className="chat-message-actions">
              {Option.match(g.end, { onNone: () => null, onSome: (end) => <SentAt time={DateTime.toEpochMillis(end.time)} /> })}
              {content && <CopyText text={content} label="Copy response" notify={notify} />}
              {retry && responseExceedsContext(g) && newChat ? (
                <button type="button" className="chat-message-action" aria-label="New chat" title="New chat" onClick={newChat}>
                  <PlusIcon />
                </button>
              ) : (
                retry && (
                  <button type="button" className="chat-message-action" aria-label="Retry response" title="Retry response" onClick={retry}>
                    <ArrowCounterClockwiseIcon />
                  </button>
                )
              )}
              {compare}
            </span>
          </div>
        </>
      )}
    </article>
  )
}

const ChatMarkdown = memo(function ChatMarkdown({
  content,
  notify,
  openInPanel,
  known,
  onCite,
}: {
  content: string
  notify: (text: string) => void
  openInPanel?: (artifact: Artifact) => void
  known?: ReadonlyMap<number, unknown>
  onCite: (number: number) => void
}) {
  // Stable renderer identities preserve copy feedback while new tokens arrive.
  const components = useMemo<Components>(
    () => ({
      pre: ({ node, children }) => {
        const code = node?.children.find(
          (child) => child.type === "element" && child.tagName === "code"
        )
        if (!code || code.type !== "element") return <pre>{children}</pre>
        // Markdown adds one display newline. Remove only that one, preserving
        // indentation, trailing spaces and intentional blank lines when copying.
        const text = code.children
          .flatMap((child) => (child.type === "text" ? [child.value] : []))
          .join("")
          .replace(/\n$/, "")
        const classes = code.properties.className
        const language = Array.isArray(classes)
          ? String(
              classes.find((name) => String(name).startsWith("language-")) ?? ""
            ).slice(9)
          : ""
        const artifact = artifactOf(text, language)
        return <ChatCodeBlock code={text} language={language} notify={notify} onOpen={openInPanel && opensInPanel(artifact) ? () => openInPanel(artifact) : undefined} />
      },
      // A list's numbers sit in its own padding, so it is as wide as its widest number ("138.") and never cut off.
      ol: ({ node, children, start }) => {
        const items = node?.children.filter((child) => child.type === "element" && child.tagName === "li").length ?? 0
        const digits = String(Math.max(1, (start ?? 1) + items - 1)).length
        return <ol start={start} style={{ paddingLeft: `calc(${digits}ch + 1em)` }}>{children}</ol>
      },
      a: ({ children, href }) =>
        href?.startsWith(CITATION_HREF) ? (
          <button
            type="button"
            className="cursor-pointer font-medium tabular-nums text-blue-600 hover:underline dark:text-blue-400"
            aria-label={`Open source ${href.slice(CITATION_HREF.length)}`}
            onClick={() => onCite(Number(href.slice(CITATION_HREF.length)))}
          >
            {children}
          </button>
        ) : (
          <a href={href} target="_blank" rel="noreferrer noopener">
            {children}
          </a>
        ),
      img: ({ alt }) => (
        <span className="text-slate-500">
          {alt ? `[Image: ${alt}]` : "[Image]"}
        </span>
      ),
    }),
    [notify, openInPanel, onCite]
  )
  return (
    <div className="chat-prose text-[15px] leading-6">
      <Markdown remarkPlugins={[remarkGfm]} rehypePlugins={known ? [rehypeCitations(new Set(known.keys())), rehypeLongTokens] : [rehypeLongTokens]} components={components}>
        {content}
      </Markdown>
    </div>
  )
})
