import { useEffect, useRef, useState } from "react"
import { Atom, Result, useAtomSet, useAtomValue } from "@effect-atom/atom-react"
import { Effect, Option } from "effect"
import {
  chatMessages,
  generateSessionId,
  liveResponse,
  runningResponse,
  type SessionId,
} from "@magnitudedev/sdk"
import { chatSend, useAgentClient } from "@magnitudedev/client-common"
import { ArrowUpIcon, CircleNotchIcon, PlusIcon, SquareIcon } from "@phosphor-icons/react"
import { Button } from "./ui/button"
import { MagnitudeMark } from "./magnitude-mark"
import { ErrorNotice } from "./error-notice"
import { ChatRequestStatus } from "./chat/activity"
import { ComposerAlert, composerError } from "./chat/composer-alert"
import { submitsChatMessage } from "./chat/keyboard"
import { MESSAGE_CHARS, PASTE_TOO_LONG, noticeAfterEdit, pasteTooLong } from "./chat/paste"
import { ChatResponse } from "./chat/response"
import { chatModelsPending, lastModelStore, useChatSelection } from "./chat/served-models"
import { errorText, unwatched } from "./chat/shared"
import { submitBlocked } from "./chat/submit-blocked"

/** The panel's frame, which is also what it shows before it reaches the service. */
export function QuickAskFrame({ title = "Quick ask", actions, children }: { title?: string; actions?: React.ReactNode; children?: React.ReactNode }) {
  return (
    <main aria-label="Quick ask" className="flex h-full flex-col border border-slate-300 bg-slate-50 dark:border-slate-700 dark:bg-slate-925">
      {/* The window has no title bar, so this moves it. */}
      <header className="flex shrink-0 items-center gap-2 px-4 pb-1 pt-3 [-webkit-app-region:drag]">
        <MagnitudeMark className="size-4 shrink-0" />
        <p className="min-w-0 flex-1 truncate text-xs font-medium text-slate-600 dark:text-slate-400">{title}</p>
        {actions}
        <span className="shrink-0 text-xs text-slate-500">Esc to close</span>
      </header>
      {children}
    </main>
  )
}

/** One question and its follow-ups, saved as an ordinary chat, so the app's sidebar lists it. */
export function QuickAsk() {
  const client = useAgentClient()
  const [chatId, setChatId] = useState<SessionId | null>(null)
  const [text, setText] = useState("")
  const [notice, setNotice] = useState<string | null>(null)
  const watched = useAtomValue(chatId ? client.Chat.WatchChat({ chatId }) : unwatched).result
  const chat = Result.isSuccess(watched) && watched.value._tag === "open" ? watched.value : null
  const messages = chat ? chatMessages(chat) : []
  const active = Option.getOrUndefined(runningResponse(messages))
  const {
    result: modelResult, local, models, nameOf, savedResult, modelId, model, request, settingsValid,
  } = useChatSelection(chat?.messages ?? [], {})
  const start = useAtomSet(client.Chat.StartChat, { mode: "promise" })
  const send = useAtomSet(client.Chat.SendChatMessage, { mode: "promise" })
  const stop = useAtomSet(client.Chat.StopChatResponse)
  const clearStart = useAtomSet(client.Chat.StartChat)
  const clearSend = useAtomSet(client.Chat.SendChatMessage)
  const startState = useAtomValue(client.Chat.StartChat)
  const sendState = useAtomValue(client.Chat.SendChatMessage)
  const stopState = useAtomValue(client.Chat.StopChatResponse)
  const pending = startState.waiting || sendState.waiting
  const input = useRef<HTMLTextAreaElement>(null)
  const scroller = useRef<HTMLDivElement>(null)

  const clearError = () => {
    setNotice(null)
    clearStart(Atom.Reset)
    clearSend(Atom.Reset)
  }
  const startOver = () => {
    clearError()
    setChatId(null)
    input.current?.focus()
  }

  // A chat deleted in the app leaves nothing to continue.
  const removed = Result.isSuccess(watched) && watched.value._tag === "removed"
  useEffect(() => { if (removed) setChatId(null) }, [removed])

  // Each visit asks something new, except that a reply still being written is there to come back to.
  const replying = pending || active !== undefined
  useEffect(() => {
    const onVisibility = () => {
      if (document.visibilityState === "visible") input.current?.focus()
      else if (!replying) {
        setChatId(null)
        setNotice(null)
      }
    }
    document.addEventListener("visibilitychange", onVisibility)
    return () => document.removeEventListener("visibilitychange", onVisibility)
  }, [replying])

  const content = messages.at(-1)
  useEffect(() => {
    const node = scroller.current
    if (node) node.scrollTop = node.scrollHeight
  }, [content])

  const ready = Option.filter(request, () =>
    !replying && settingsValid && model !== undefined && !(chatId && !chat) && text.trim() !== "")
  const submit = async () => {
    if (Option.isNone(ready)) {
      if (!replying && text.trim() !== "") {
        Option.match(submitBlocked({ chosen: modelId !== undefined, available: model !== undefined, settingsValid, servable: models.length > 0 }), { onNone: () => undefined, onSome: setNotice })
      }
      return
    }
    if (modelId) lastModelStore.set(modelId)
    const id = chatId ?? Effect.runSync(generateSessionId)
    const payload = Effect.runSync(chatSend(id, text, ready.value))
    try {
      await (chatId ? send(payload) : start(payload))
      setChatId(id)
      setText(current => current === payload.text ? "" : current)
    } catch {
      /* The mutation's typed failure is shown below; the question stays in the composer. */
    }
  }

  const error = composerError(pending, [startState, sendState, stopState, savedResult, modelResult], errorText(watched))
  const alert = notice ?? error
  const reading = chatModelsPending({ servable: modelResult, local, defaults: savedResult, models })
  const noModels = !reading && Result.isSuccess(modelResult) && models.length === 0

  return (
    <QuickAskFrame
      title={model ? nameOf(model) : noModels ? "No model downloaded" : reading ? "Reading models…" : "No model selected"}
      actions={chatId && (
        <Button variant="ghost" size="sm" aria-label="New question" onClick={startOver}>
          <PlusIcon />
          New
        </Button>
      )}
    >
      <div ref={scroller} className="chat-scroll min-h-0 flex-1 overflow-y-auto px-4 py-2">
        {Result.isFailure(watched) ? (
          <ErrorNotice title="Couldn’t open this chat" description={errorText(watched) ?? "Please try again."} />
        ) : messages.map(message =>
          message._tag === "user" ? (
            <div key={message.id} className="chat-bubble mb-4 ml-auto w-fit max-w-[88%] whitespace-pre-wrap break-words rounded-[18px] border border-slate-200 bg-slate-100 px-3.5 py-2 dark:border-slate-750 dark:bg-slate-800">
              {message.text}
            </div>
          ) : (
            <div key={message.id} className="mb-4">
              <ChatResponse response={message} notify={setNotice} />
            </div>
          ))}
      </div>
      <div className="shrink-0 px-3 pb-3">
        {active && chat && <ChatRequestStatus response={active} live={liveResponse(chat, active)} />}
        {alert && <ComposerAlert text={alert} onDismiss={clearError} />}
        {noModels && <p className="mb-2 text-xs text-slate-500">Download a model in Edge to start asking.</p>}
        <form
          onSubmit={event => { event.preventDefault(); void submit() }}
          className="chat-composer flex items-end gap-2 rounded-2xl border border-slate-300 bg-card py-2 pl-4 pr-2 shadow-card dark:border-slate-700"
        >
          <textarea
            ref={input}
            autoFocus
            rows={1}
            maxLength={MESSAGE_CHARS}
            aria-label="Question"
            placeholder={chatId ? "Ask a follow-up…" : "Ask anything…"}
            value={text}
            onChange={event => { setText(event.target.value); setNotice(noticeAfterEdit) }}
            onPaste={event => {
              const field = event.currentTarget
              // Pasting past the limit would keep only what fits, so the question would lose its end unnoticed.
              if (pasteTooLong(field.value, field.selectionStart, field.selectionEnd, event.clipboardData.getData("text/plain"))) {
                event.preventDefault()
                setNotice(PASTE_TOO_LONG)
              }
            }}
            onKeyDown={event => {
              if (submitsChatMessage(event.key, event.shiftKey, event.nativeEvent.isComposing, event.keyCode)) {
                event.preventDefault()
                void submit()
              }
            }}
            className="max-h-32 min-h-9 w-full resize-none bg-transparent py-1.5 leading-6 outline-none [field-sizing:content]"
          />
          {active && chatId ? (
            <Button type="button" size="icon" aria-label="Stop generation" disabled={stopState.waiting} onClick={() => stop({ chatId, responseId: active.id })}>
              <SquareIcon weight="fill" />
            </Button>
          ) : (
            <Button type="submit" size="icon" aria-label="Send message" disabled={Option.isNone(ready)}>
              {pending ? <CircleNotchIcon className="motion-safe:animate-spin" /> : <ArrowUpIcon weight="bold" />}
            </Button>
          )}
        </form>
      </div>
    </QuickAskFrame>
  )
}
