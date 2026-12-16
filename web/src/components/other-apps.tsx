import { useState, type ReactNode } from "react"
import { ArrowUpRightIcon, CaretDownIcon, PlugsIcon } from "@phosphor-icons/react"
import { CopyCommand } from "./copy-command"
import { pageLayout } from "./page-layout"
import { exampleRequest } from "./example-request"

const docs = "https://docs.magnitude.dev"
const inlineLink = "inline-flex items-center gap-0.5 font-medium text-slate-700 hover:underline dark:text-slate-300"

function DocsLink({ path, children }: { path: string; children: ReactNode }) {
  return <a href={`${docs}${path}`} target="_blank" rel="noreferrer" className={inlineLink}>{children}<ArrowUpRightIcon aria-hidden="true" className="size-3.5" /></a>
}

/** The inference API for other apps; from another device it describes the key that device must send. */
export function OtherApps({ origin, model, modelName, modelState = "idle", platform, remote = false, networkAccess = false, onOpenSettings }: {
  origin: string
  model: string | undefined
  /** The model's display name, and whether it is loaded now, loading, or not in memory: what the example says about it. */
  modelName?: string
  modelState?: "loaded" | "loading" | "idle"
  platform: string
  remote?: boolean
  networkAccess?: boolean
  onOpenSettings: () => void
}) {
  const [showExample, setShowExample] = useState(false)
  const baseUrl = `${origin}/inference/v1`
  return <section aria-label="Other apps and agents">
    <h2 className={pageLayout.harnessHeading}>Endpoint</h2>
    <article className="rounded-3xl border border-slate-200 bg-card p-6 shadow-card dark:border-slate-750">
      <div className="flex min-w-0 items-center gap-4">
        <span className="flex size-12 shrink-0 items-center justify-center rounded-[16px] bg-orange-200 text-orange-700 dark:bg-blue-800 dark:text-orange-400"><PlugsIcon aria-hidden="true" className="size-6" /></span>
        <div className="min-w-0">
          <h3 className="text-base font-medium">OpenAI-compatible API</h3>
          <p className="mt-0.5 text-[13.5px] text-slate-600 dark:text-slate-300">{remote ? "Served by the computer running Edge. Apps and agents on this device can use it." : "Served on your computer. Any app or agent can use it."} <DocsLink path="/integrations/other-agents">Learn more</DocsLink></p>
        </div>
      </div>
      <div className="mt-4 pl-16 max-md:pl-0">
        <div className="mb-2 flex items-baseline justify-between gap-4 text-xs text-slate-500"><span className="font-medium text-slate-700 dark:text-slate-300">Base URL</span><span>{remote ? "Send the Network access key" : "Any API key works"}</span></div>
        <CopyCommand command={baseUrl} label="Copy base URL" />
        <div className="mt-2 flex flex-wrap items-center justify-between gap-x-4 gap-y-1 text-xs text-slate-500">
          <p>Anthropic-compatible apps use <code>/inference/anthropic</code> instead.</p>
          <button type="button" aria-expanded={showExample} aria-controls="other-apps-example" onClick={() => setShowExample(value => !value)} className="inline-flex cursor-pointer items-center gap-1 font-medium text-slate-600 transition-colors hover:text-slate-900 dark:text-slate-400 dark:hover:text-slate-100">Example request<CaretDownIcon aria-hidden="true" className={`size-3.5 transition-transform ${showExample ? "rotate-180" : ""}`} /></button>
        </div>
        {showExample && <div id="other-apps-example" className="mt-3"><CopyCommand multiline command={exampleRequest(baseUrl, model ?? "MODEL_ID", platform, remote)} label="Copy example request" />{modelName && <p className="mt-2 text-xs text-slate-500">{modelName} {modelState === "loaded" ? "is loaded now." : modelState === "loading" ? "is loading now." : "is not loaded; the first request loads it."} The example follows whichever model is in memory.</p>}</div>}
      </div>
      <p className="mt-3 pl-16 text-xs text-slate-500 max-md:pl-0">{remote ? "Copy the key from Network access in " : networkAccess ? "Other devices use the address and API key under Network access in " : "To use it from another device, turn on network access in "}<button type="button" onClick={onOpenSettings} className={`${inlineLink} cursor-pointer`}>Settings</button>.</p>
    </article>
  </section>
}
