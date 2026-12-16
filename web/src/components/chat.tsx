import { submitsChatMessage } from "./chat/keyboard"
import { useCallback, useContext, useEffect, useRef, useState } from "react"
import {
  Atom,
  RegistryContext,
  Result,
  useAtom,
  useAtomSet,
  useAtomValue,
} from "@effect-atom/atom-react"
import { Cause, DateTime, Effect, Option } from "effect"
import {
  chatMessages,
  type ChatAssistantMessage,
  type ChatUserMessage,
  generateSessionId,
  type InferenceModel,
  type LocalModel,
  liveResponse,
  runningResponse,
  responseStatus,
  type MessageId,
  ServingModelId,
  type SessionId,
} from "@magnitudedev/sdk"
import {
  activeLocalModel,
  carryoverChatTurnToNewDraft,
  chatComposerText,
  chatComposerUploads,
  chatDraft,
  chatUploadPreparations,
  chatRequest,
  chatRetry,
  chatFolder,
  chatSend,
  chatStartingSettings,
  completeChatSubmission,
  hasPendingImageUpload,
  localModelResidency,
  localModelSizeBytes,
  type PendingUpload,
  readStoredChatAttachment,
  selectedChat,
  type ChatRequestSettings,
  useAgentClient,
} from "@magnitudedev/client-common"
import {
  ArrowUpIcon,
  ExportIcon,
  GlobeIcon,
  PencilSimpleLineIcon,
  PlusIcon,
  SquareIcon,
  CircleNotchIcon,
  ListBulletsIcon,
  SparkleIcon,
  WrenchIcon,
} from "@phosphor-icons/react"
import { Button } from "./ui/button"
import { ChatIdleFigure } from "./chat/idle-figure"
import { Starters } from "./chat/starters"
import { saveMarkdown, transcriptMarkdown } from "./chat/transcript"
import { ErrorNotice } from "./error-notice"
import { SkeletonLine } from "./page-skeletons"
import { CopyText, SentAt, errorText, none, number, unwatched } from "./chat/shared"
import {
  AddAttachmentMenu,
  ComposerUploadChips,
  ComposerFolderChip,
  MessageAttachments,
  revokeUploadPreviews,
  stageChatFiles,
} from "./chat/attachments"
import { ComposerAlert, composerError } from "./chat/composer-alert"
import { ChatResponse } from "./chat/response"
import { responseSources } from "./chat/sources"
import { FolderPicker, choosePath, useNativeOpenPath } from "./folder-picker"
import { useSession } from "../session"
import {
  CompareNotice,
  ComparePicker,
  CompareResponses,
  comparedReply,
  compareIcon,
  compareWith,
  nextComparisonStep,
  pendingComparison,
} from "./chat/compare"
import { ChatCanvas } from "./chat/canvas"
import type { Artifact } from "./chat/artifacts"
import { ChatRequestStatus } from "./chat/activity"
import { ContextMeter } from "./chat/context-meter"
import { contextUsage } from "./chat/context-usage"
import { FactCheckPanel } from "./chat/fact-check"
import { UnloadButton } from "./chat/unload-button"
import { ChatTitle } from "./chat/chat-title"
import { ModelPicker, type PickerModel } from "./chat/model-picker"
import { chatModelsPending, lastModelStore, useChatSelection } from "./chat/served-models"
import { ChatSkeleton, ChatTranscriptSkeleton, ModelPickerSkeleton } from "./chat/skeletons"
import { submitBlocked } from "./chat/submit-blocked"
import { MESSAGE_CHARS, PASTE_TOO_LONG, noticeAfterEdit, pasteTooLong } from "./chat/paste"
import { useNavigate } from "../session"

/** Starting points offered before the first message, so an empty chat is never a blank box. */
const SUGGESTED_PROMPTS = [
  { icon: SparkleIcon, prompt: "Explain how you run on my computer", note: "A plain-English tour of what happens on-device" },
  { icon: ListBulletsIcon, prompt: "Summarize an idea in three bullet points", note: "Paste anything and get the short version" },
  { icon: WrenchIcon, prompt: "Help me debug a problem", note: "Describe it, or drop in a file" },
] as const

/** Below this size a model is better at rewriting than at debugging. */
const SMALL_MODEL_BYTES = 2 * 1024 ** 3
const SMALL_MODEL_PROMPT = { icon: PencilSimpleLineIcon, prompt: "Rewrite a message to sound friendlier", note: "Paste a draft and pick the tone" } as const

const suggestedPrompts = (local: LocalModel | undefined) =>
  local && localModelSizeBytes(local) < SMALL_MODEL_BYTES ? [...SUGGESTED_PROMPTS.slice(0, 2), SMALL_MODEL_PROMPT] : SUGGESTED_PROMPTS
import type { ServiceObservation } from "../service-view"

export function ChatPage({ observation }: { observation?: ServiceObservation }) {
  const id = useAtomValue(selectedChat)
  const select = useAtomSet(selectedChat)
  const modelsSettled = useRef(false)
  if (observation !== undefined) {
    const service = Result.isSuccess(observation.service) ? observation.service.value : null
    if (service?._tag !== "Ready") {
      modelsSettled.current = false
      if (Result.isFailure(observation.service)) {
        return <ErrorNotice title="Edge needs your attention" description="The inference service is unavailable." />
      }
      return <ChatSkeleton startingService />
    }
  }
  return <ChatView key={id ?? "new"} id={id} select={select} modelsSettled={modelsSettled} />
}
function ChatView({
  id,
  select,
  modelsSettled,
}: {
  id: SessionId | null
  select: (id: SessionId | null) => void
  modelsSettled: { current: boolean }
}) {
  const client = useAgentClient()
  const registry = useContext(RegistryContext)
  const navigate = useNavigate()
  const clearStart = useAtomSet(client.Chat.StartChat)
  const clearSend = useAtomSet(client.Chat.SendChatMessage)
  const clearRetry = useAtomSet(client.Chat.RetryChatResponse)
  const clearStop = useAtomSet(client.Chat.StopChatResponse)
  const clearKeep = useAtomSet(client.Chat.KeepChatResponse)
  const clearError = () => {
    clearStart(Atom.Reset)
    clearSend(Atom.Reset)
    clearRetry(Atom.Reset)
    clearStop(Atom.Reset)
    clearKeep(Atom.Reset)
  }
  const draftAtom = chatDraft(id)
  const preparationAtom = chatUploadPreparations(id)
  const preparingUploads = useAtomValue(preparationAtom)
  const draft = useAtomValue(draftAtom)
  const setDraft = useAtomSet(draftAtom)
  const setNewDraft = useAtomSet(chatDraft(null))
  // A new draft has no chat yet; an inert atom stands in, so no request is made.
  const watched = useAtomValue(
    id ? client.Chat.WatchChat({ chatId: id }) : unwatched
  ).result
  const chat =
    Result.isSuccess(watched) && watched.value._tag === "open"
      ? watched.value
      : null
  // A chat found absent reads as one removed while watched.
  const removed =
    (Result.isSuccess(watched) && watched.value._tag === "removed") ||
    (Result.isFailure(watched) &&
      Option.exists(
        Cause.failureOption(watched.cause),
        (error) => error._tag === "ChatNotFound"
      ))
  const messages = chat ? chatMessages(chat) : []
  const {
    result: modelResult, local, models, resolveModelId, localFor, nameOf, contextFor, contextLimitFor,
    savedResult, saved, modelId, model, settings, effectiveSettings, request, settingsValid,
  } = useChatSelection(chat?.messages ?? [], draft.settings)
  // Choosing commits the chat to the model it shows, so a model list that changes meanwhile can't move it.
  const patch = (change: Partial<ChatRequestSettings>) =>
    setDraft({
      ...draft,
      settings: { ...draft.settings, model: effectiveSettings.model, ...change },
    })
  const start = useAtomSet(client.Chat.StartChat, { mode: "promise" })
  const send = useAtomSet(client.Chat.SendChatMessage, { mode: "promise" })
  const retry = useAtomSet(client.Chat.RetryChatResponse, {
    mode: "promise",
  })
  const stop = useAtomSet(client.Chat.StopChatResponse)
  const startState = useAtomValue(client.Chat.StartChat)
  const sendState = useAtomValue(client.Chat.SendChatMessage)
  const retryState = useAtomValue(client.Chat.RetryChatResponse)
  const stopState = useAtomValue(client.Chat.StopChatResponse)
  const keep = useAtomSet(client.Chat.KeepChatResponse, { mode: "promise" })
  const keepState = useAtomValue(client.Chat.KeepChatResponse)
  const pending = startState.waiting || sendState.waiting || retryState.waiting
  const active = Option.getOrUndefined(runningResponse(messages))
  const input = useRef<HTMLTextAreaElement>(null)
  const checkFacts = useAtomSet(client.FactCheck.CheckAnswerFacts)
  const factState = useAtomValue(client.FactCheck.CheckAnswerFacts)
  // The reply whose check is shown.
  const [checked, setChecked] = useState<MessageId | null>(null)
  // A chat opened with nothing in memory is for reading until the reader chooses to go on.
  const [writing, setWriting] = useState(false)
  const scroller = useRef<HTMLDivElement>(null)
  /** Starts a new chat with this model: empty, or carrying over a turn whose chat outgrew its context. */
  const startNewChat = (
    carryover?: { readonly asked: ChatUserMessage; readonly responseId: MessageId },
  ) => {
    clearError()
    revokeUploadPreviews(registry.get(chatDraft(null)).uploads)
    // The new chat keeps this model and starts from its settings.
    const nextSettings = { model: effectiveSettings.model }
    if (carryover && id !== null) {
      void carryoverChatTurnToNewDraft(
        registry,
        nextSettings,
        { chatId: id, sourceDraft: draft, asked: carryover.asked, responseId: carryover.responseId },
        (chatId, attachmentId) => readStoredChatAttachment(registry, client, chatId, attachmentId),
      )
    } else {
      registry.set(chatUploadPreparations(null), [])
      setNewDraft({
        text: carryover?.asked.text ?? "",
        uploads: [],
        settings: nextSettings,
        submitted: null,
      })
    }
    select(null)
    input.current?.focus()
  }
  const follow = useRef(true)
  const lastScrollTop = useRef(0)
  // Following the bottom ends the moment the reader scrolls up and resumes once they return to it;
  // while following, any growth of the transcript (streamed text, an opened thinking panel) is
  // pinned to the bottom before it paints.
  const followScroll = useCallback(() => {
    const node = scroller.current
    if (!node) return
    const distance = node.scrollHeight - node.clientHeight - node.scrollTop
    if (node.scrollTop < lastScrollTop.current && distance > 1) follow.current = false
    else if (distance < 32) follow.current = true
    lastScrollTop.current = node.scrollTop
  }, [])
  const pinTranscript = useCallback((content: HTMLDivElement) => {
    const observer = new ResizeObserver(() => {
      const node = scroller.current
      if (node && follow.current) node.scrollTop = node.scrollHeight
    })
    observer.observe(content)
    return () => observer.disconnect()
  }, [])
  const [notice, setNotice] = useState<string | null>(null)
  // The code block open in the side panel; another chat starts with the panel closed.
  const [panel, setPanel] = useState<Artifact | null>(null)
  useEffect(() => setPanel(null), [id])
  const [dragging, setDragging] = useState(false)
  const last = messages.at(-1)
  const lastAssistant = last?._tag === "assistant" ? last : undefined
  const composerText = chatComposerText(draft, lastAssistant)
  const composerUploads = chatComposerUploads(draft, lastAssistant)
  const modelSupportsVision = model?.architecture.input_modalities.includes("image") ?? false
  const folder = chatFolder(draft, messages)
  const sourcesAt = responseSources(messages)
  const session = useSession()
  const nativeOpenPath = useNativeOpenPath()
  const [browsing, setBrowsing] = useState(false)
  // A folder can be chosen after the draft has changed under a dialog, so it lands on the draft as it then is.
  const chooseFolderPath = (path: string | null) => registry.set(draftAtom, { ...registry.get(draftAtom), folder: path })
  const addFolder = choosePath(nativeOpenPath, { title: "Choose a folder to search", defaultPath: folder }, chooseFolderPath, () => setBrowsing(true))
  /** A dropped folder is searched; dropped files are attached. */
  const dropped = (transfer: DataTransfer) => {
    const directory = [...transfer.items].find((item) => item.webkitGetAsEntry?.()?.isDirectory)?.getAsFile()
    if (!directory) {
      if (transfer.files.length > 0) void addFiles(transfer.files)
      return
    }
    Option.match(Option.flatMap(session.pathForFile, (pathFor) => pathFor(directory)), {
      onNone: () => setNotice("Use Add folder in the + menu to choose a folder."),
      onSome: chooseFolderPath,
    })
  }
  const hasImages = hasPendingImageUpload(composerUploads)
  const visionBlocked = hasImages && model !== undefined && !modelSupportsVision

  const [compareModelId, setCompareModelId] = useAtom(compareWith(id))
  const comparison = useAtomValue(pendingComparison(id))
  const needsVision = hasImages || messages.some((message) => message._tag === "user" && message.attachments.some((attachment) => attachment._tag === "image"))
  const comparable = (other: InferenceModel) =>
    other.id !== modelId && (!needsVision || other.architecture.input_modalities.includes("image"))
  const compareModel = models.find((other) => other.id === compareModelId && comparable(other))
  /** The same request to another model: the chat's system prompt, and otherwise what that model starts from. */
  const requestFor = (other: InferenceModel) =>
    chatRequest({ ...chatStartingSettings(other, saved), systemPrompt: effectiveSettings.systemPrompt })

  // Files are read asynchronously one by one; capture the target draft atom up front so switching chats
  // mid-read can never attach files onto a different conversation's composer.
  const addFiles = async (list: FileList | ReadonlyArray<File>, pasted = false) => {
    const targetAtom = draftAtom
    await stageChatFiles(list, {
      pasted,
      preparingList: () => registry.get(preparationAtom),
      startPreparing: (entry) => registry.set(preparationAtom, [...registry.get(preparationAtom), entry]),
      finishPreparing: (key) =>
        registry.set(
          preparationAtom,
          registry.get(preparationAtom).filter((item) => item.key !== key),
        ),
      uploads: () => chatComposerUploads(registry.get(targetAtom), lastAssistant),
      add: (added) => {
        const latest = registry.get(targetAtom)
        registry.set(targetAtom, {
          ...latest,
          text: chatComposerText(latest, lastAssistant),
          uploads: [...chatComposerUploads(latest, lastAssistant), ...added],
          submitted: null,
        })
      },
      notice: setNotice,
    })
  }
  const removeUpload = (target: PendingUpload) => {
    revokeUploadPreviews([target])
    setDraft({
      ...draft,
      text: composerText,
      uploads: composerUploads.filter((item) => item.key !== target.key),
      submitted: null,
    })
  }

  // The one rule for what may be submitted, which the send button and Enter share: a chosen,
  // served model, valid settings, nothing running or being sent, a chat that still exists, vision
  // support when images are attached, and for a new message, text or at least one upload.
  const submittable = (replaces?: MessageId) =>
    Option.filter(
      request,
      () =>
        !active &&
        !pending &&
        settingsValid &&
        model !== undefined &&
        !(id && !chat) &&
        (replaces !== undefined || (registry.get(preparationAtom).length === 0 && !visionBlocked && (composerText.trim() !== "" || composerUploads.length > 0)))
    )
  const canSend = Option.isSome(submittable())
  const submit = async (replaces?: MessageId, another?: InferenceModel) => {
    const own = submittable(replaces)
    const ready = another ? Option.flatMap(own, () => requestFor(another)) : own
    if (Option.isNone(ready)) {
      if (replaces === undefined && visionBlocked) {
        setNotice("This model cannot view images. Choose a vision model or remove the attached image.")
        return
      }
      // Nothing is sent; say why when it is the model or its settings, which the reader can change.
      Option.match(submitBlocked({ chosen: modelId !== undefined, available: model !== undefined, settingsValid, servable: models.length > 0 }), { onNone: () => undefined, onSome: setNotice })
      return
    }
    const asked = messages.at(-2)
    const text = replaces
      ? asked?._tag === "user"
        ? asked.text
        : ""
      : composerText
    const uploads = replaces ? [] : composerUploads
    if (modelId && !another) lastModelStore.set(modelId)
    const rawUploads = uploads.map((pendingUpload) => pendingUpload.upload)
    follow.current = true
    try {
      // A new chat starts with its first message; an existing one is sent the next.
      let submitted: { readonly chatId: SessionId; readonly responseId: MessageId; readonly text: string }
      if (!id) {
        const payload = Effect.runSync(
          chatSend(Effect.runSync(generateSessionId), text, ready.value, rawUploads, folder)
        )
        await start(payload)
        submitted = payload
      } else if (replaces) {
        const payload = Effect.runSync(chatRetry(id, replaces, ready.value))
        await retry(payload)
        submitted = { chatId: id, responseId: payload.responseId, text }
      } else {
        const payload = Effect.runSync(chatSend(id, text, ready.value, rawUploads, folder))
        await send(payload)
        submitted = { chatId: id, responseId: payload.responseId, text }
      }
      const latest = registry.get(draftAtom)
      const next = completeChatSubmission(
        latest,
        submitted.text,
        submitted.responseId,
        !!replaces,
        uploads,
      )
      setDraft(next)
      // Comparing is for this one message: its second reply is asked for once the first has finished.
      if (!replaces && compareModel) {
        Option.map(requestFor(compareModel), (request) =>
          registry.set(pendingComparison(submitted.chatId), { after: submitted.responseId, request }))
        registry.set(compareWith(id), null)
      }
      if (!id) {
        registry.set(chatDraft(submitted.chatId), next)
        setNewDraft({ ...latest, text: "", uploads: [], folder: undefined, submitted: null })
        if (registry.get(selectedChat) === id) select(submitted.chatId)
      }
      input.current?.focus()
    } catch {
      /* The mutation's typed failure is rendered below; the draft stays intact. */
    }
  }
  const step = comparison ? nextComparisonStep(comparison.after, messages) : "wait"
  useEffect(() => {
    // Read from the registry, so a repeated effect asks only once.
    if (id === null || comparison === null || step === "wait" || pending || registry.get(pendingComparison(id)) === null) return
    registry.set(pendingComparison(id), null)
    if (step === "retry") {
      follow.current = true
      // A refusal is rendered below, from the mutation's typed failure.
      retry(Effect.runSync(chatRetry(id, comparison.after, comparison.request))).catch(() => {})
    }
  }, [id, comparison, step, pending])
  const keepReply = async (reply: ChatAssistantMessage) => {
    if (id === null) return
    try {
      await keep({ chatId: id, responseId: reply.id })
      // The chat goes on with the model whose reply was kept, at the thinking level it answered with.
      patch({ model: Option.some(reply.model), reasoningEffort: reply.reasoningEffort })
    } catch {
      /* The mutation's typed failure is rendered below. */
    }
  }
  const comparing = lastAssistant !== undefined && Option.isSome(comparedReply(lastAssistant))
  // Settings and models often fail for the same reason, such as the service being down; one line says it once, and
  // not again when the chat that couldn't open already says it.
  const error = composerError(pending, [startState, sendState, retryState, stopState, keepState, savedResult, modelResult], errorText(watched))
  const shownAlert = notice ?? error
  const pickerNote = (m: InferenceModel) => {
    const limit = contextLimitFor(m)
    return [
      limit === undefined ? null : `${number(contextFor(m))} of ${number(limit)} context`,
      m.id in saved ? "Your defaults" : null,
    ].filter(Boolean).join(" · ") || null
  }
  const pickerModels: readonly PickerModel[] = models.map((m) => {
    const found = localFor(m.id)
    return {
      model: m,
      name: nameOf(m),
      context: contextFor(m),
      loaded: found !== undefined && Option.exists(localModelResidency(found), (r) => r._tag === "Ready"),
      note: pickerNote(m),
    }
  })
  if (chatModelsPending({ servable: modelResult, local, defaults: savedResult, models, settled: modelsSettled.current })) {
    return <ChatSkeleton />
  }
  modelsSettled.current = true
  const loadingConversation = id !== null && Result.isInitial(watched)
  const inMemory = Result.isSuccess(local) ? Option.getOrUndefined(activeLocalModel(local.value)) : undefined
  const reading = !writing && id !== null && messages.length > 0 && Result.isSuccess(local) && inMemory === undefined
    && !active && !pending && composerText === "" && composerUploads.length === 0
  const usage = Option.getOrUndefined(contextUsage(messages))
  const usageModel = usage && models.find((m) => m.id === resolveModelId(usage.model))
  // The latest finished reply with something to check, and the message it answered.
  const latestMessage = messages.at(-1)
  const checkable = latestMessage?._tag === "assistant" && Option.isSome(latestMessage.end) && Option.isNone(comparedReply(latestMessage))
    ? {
        id: latestMessage.id,
        answer: latestMessage.content.flatMap((part) => part._tag === "text" ? [part.text] : []).join("").trim(),
        question: messages.findLast((message): message is ChatUserMessage => message._tag === "user")?.text ?? "",
      }
    : undefined
  const factCheck = () => {
    if (!checkable || checkable.answer === "") return
    setChecked(checkable.id)
    checkFacts({ question: checkable.question, answer: checkable.answer })
  }
  return (
    <section aria-label="Chat" className="flex min-h-0 flex-1 flex-col">
      <div className="mb-3 flex shrink-0 items-center justify-between gap-4">
        <div className="min-w-0 flex-1">
          {loadingConversation ? (
            <SkeletonLine className="h-9 text-[30px]" width="12rem" />
          ) : messages.length > 0 ? (
            <ChatTitle chat={chat?.chat ?? null} />
          ) : (
            <h1 className="sr-only">{chat?.chat.title ?? "Chat"}</h1>
          )}
        </div>
        {chat && messages.length > 0 && (
          <Button variant="ghost" size="icon" aria-label="Export as Markdown" title="Export as Markdown" onClick={() => saveMarkdown(chat.chat.title, transcriptMarkdown(chat.chat.title, messages))}>
            <ExportIcon />
          </Button>
        )}
        {usage && usageModel && <ContextMeter usage={usage} limit={contextFor(usageModel)} />}
        <Button variant="outline" size="default" className="shrink-0" disabled={pending} onClick={() => startNewChat()}>
          <PlusIcon />
          New chat
        </Button>
      </div>
      <div className="relative flex min-h-0 flex-1 gap-6">
        <div className="flex min-w-0 flex-1 flex-col">
          <div
            ref={scroller}
            onScroll={followScroll}
            className="chat-scroll min-h-0 flex-1 overflow-y-auto"
          >
            {loadingConversation ? (
              <ChatTranscriptSkeleton />
            ) : id && removed ? (
              <p className="py-10 text-sm text-slate-500">
                This conversation was deleted.
              </p>
            ) : Result.isFailure(watched) ? (
              <ErrorNotice
                title="Couldn’t open this chat"
                description={errorText(watched) ?? "Please try again."}
              />
            ) : !messages.length ? (
              // One column that scrolls, so on a short window the ways to start never cover the greeting.
              <div className="flex min-h-full flex-col">
                <ChatIdleFigure />
                  {id === null && composerText.length === 0 && (
                    <div className="mx-auto mb-4 grid w-full max-w-[760px] shrink-0 grid-cols-3 gap-3.5 max-md:grid-cols-1" aria-label="Suggested prompts">
                      {suggestedPrompts(model ? localFor(model.id) : undefined).map(({ icon: PromptIcon, prompt, note }) => (
                        <button
                          key={prompt}
                          type="button"
                          className="flex flex-col items-start gap-3 rounded-xl border border-slate-200 bg-card p-[18px] text-left shadow-card transition-colors hover:border-slate-300 focus-visible:outline-2 focus-visible:outline-orange-500 dark:border-slate-750 dark:hover:border-slate-700"
                          onClick={() => {
                            setDraft({ ...draft, text: prompt, submitted: null })
                            input.current?.focus()
                          }}
                        >
                          <span className="flex size-[38px] items-center justify-center rounded-[13px] bg-orange-200 text-orange-700 dark:bg-blue-800 dark:text-orange-400"><PromptIcon aria-hidden="true" className="size-[19px]" /></span>
                          <span className="text-[14.5px] font-medium leading-5">{prompt}</span>
                          <span className="text-[13px] leading-[19px] text-slate-600 dark:text-slate-400 [@media(max-height:760px)]:hidden">{note}</span>
                        </button>
                      ))}
                    </div>
                  )}
                  {id === null && (
                    <Starters
                      selected={draft.settings.systemPrompt}
                      onSelect={(systemPrompt) => {
                        const { systemPrompt: _, ...rest } = draft.settings
                        setDraft({ ...draft, settings: systemPrompt === null ? rest : { ...rest, model: effectiveSettings.model, systemPrompt } })
                        input.current?.focus()
                      }}
                    />
                  )}
              </div>
            ) : (
              <div
                ref={pinTranscript}
                className={`mx-auto w-full space-y-8 pb-8 pt-7 pr-1 ${comparing ? "max-w-[1100px]" : "max-w-[760px]"}`}
              >
                {messages.map((message, index) =>
                  message._tag === "user" ? (
                    <div key={message.id} className="chat-hover-group ml-auto flex w-fit max-w-[88%] flex-col items-end gap-2">
                      {id && message.attachments.length > 0 && (
                        <MessageAttachments chatId={id} attachments={message.attachments} notify={setNotice} />
                      )}
                      {message.text.length > 0 && (
                        <div className="max-w-full whitespace-pre-wrap break-words chat-bubble rounded-[22px] border border-slate-200 bg-slate-100 px-[18px] py-3 text-[15px] leading-[23px] dark:border-slate-750 dark:bg-slate-800">
                          {message.text}
                        </div>
                      )}
                      <span className="chat-message-actions -mt-1">
                        {message.text.length > 0 && <CopyText text={message.text} label="Copy message" notify={setNotice} />}
                        <SentAt time={DateTime.toEpochMillis(message.time)} />
                      </span>
                    </div>
                  ) : (() => {
                    const latest = index === messages.length - 1
                    const newChat = pending ? undefined : () => {
                      const asked = messages[index - 1]
                      startNewChat(asked?._tag === "user" ? { asked, responseId: message.id } : undefined)
                    }
                    const previous = comparedReply(message)
                    if (latest && Option.isSome(previous)) {
                      // Asking again here means asking the second model again, whatever the composer has chosen.
                      const second = models.find((m) => m.id === resolveModelId(message.model))
                      return (
                        <CompareResponses
                          key={message.id}
                          current={message}
                          previous={previous.value}
                          nameOf={(servingId) => {
                            const found = models.find((m) => m.id === resolveModelId(servingId))
                            return found ? nameOf(found) : servingId
                          }}
                          sources={sourcesAt.get(index)}
                          keep={(reply) => void keepReply(reply)}
                          retry={second ? () => void submit(message.id, second) : undefined}
                          newChat={newChat}
                          notify={setNotice}
                          openInPanel={setPanel}
                        />
                      )
                    }
                    const status = responseStatus(message)
                    return (
                      <ChatResponse
                        key={message.id}
                        response={message}
                        retry={latest && !active ? () => void submit(message.id) : undefined}
                        compare={latest && !pending && (status === "completed" || status === "length") ? (
                          <ComparePicker
                            models={pickerModels.filter((entry) => entry.model.id !== resolveModelId(message.model)
                              && (!needsVision || entry.model.architecture.input_modalities.includes("image")))}
                            onChoose={(other) => void submit(message.id, other)}
                            trigger={compareIcon}
                            className="chat-message-action"
                            align="start"
                          />
                        ) : undefined}
                        newChat={newChat}
                        notify={setNotice}
                        openInPanel={setPanel}
                        sources={sourcesAt.get(index)}
                      />
                    )
                  })()
                )}
                {checked !== null && checked === latestMessage?.id && <FactCheckPanel state={factState} onClose={() => setChecked(null)} />}
              </div>
            )}
          </div>
          <div className="relative mx-auto w-full max-w-[760px] shrink-0 pb-3 pt-3">
            {active && chat && (
              <ChatRequestStatus
                response={active}
                live={liveResponse(chat, active)}
              />
            )}
            {shownAlert && <ComposerAlert text={shownAlert} onDismiss={() => { setNotice(null); clearError() }} />}
            {Result.isSuccess(modelResult) && !models.length && (
              <p className="mb-3 text-xs text-slate-500">
                Download a model in{" "}
                <button type="button" onClick={() => navigate("models")} className="font-medium text-slate-700 hover:underline dark:text-slate-300">
                  Models
                </button>{" "}
                to start chatting.
              </p>
            )}
            {!settingsValid && (
              <p
                role="alert"
                className="mb-3 text-xs text-red-600 dark:text-red-400"
              >
                Check this model’s values in Settings → Chat before sending.
              </p>
            )}
            {compareModel && model && !active && (
              <CompareNotice models={[model, compareModel]} localFor={localFor} nameOf={nameOf} onOff={() => setCompareModelId(null)} />
            )}
            {visionBlocked && (
              <p role="alert" className="mb-3 text-xs text-orange-700 dark:text-orange-300">
                This model cannot view images. Choose a vision model or remove the attached image.
              </p>
            )}
            {reading ? (
              <div className="flex flex-wrap items-center justify-between gap-3 rounded-2xl border border-slate-200 bg-card px-5 py-3 shadow-card dark:border-slate-750">
                <p className="text-[13px] text-slate-600 dark:text-slate-300">No model is loaded, so this chat is just for reading.</p>
                <div className="flex items-center gap-2">
                  {checkable && checkable.answer !== "" && <Button variant="ghost" size="sm" onClick={factCheck}><GlobeIcon />Fact check</Button>}
                  <Button variant="outline" size="sm" onClick={() => setWriting(true)}>Continue chatting</Button>
                </div>
              </div>
            ) : <form
              onSubmit={(e) => {
                e.preventDefault()
                void submit()
              }}
              onDragOver={(e) => {
                if (e.dataTransfer.types.includes("Files")) {
                  e.preventDefault()
                  setDragging(true)
                }
              }}
              onDragLeave={(e) => {
                if (!e.currentTarget.contains(e.relatedTarget as Node | null)) {
                  setDragging(false)
                }
              }}
              onDrop={(e) => {
                e.preventDefault()
                setDragging(false)
                dropped(e.dataTransfer)
              }}
              data-dragging={dragging}
              className="chat-composer rounded-2xl border border-slate-300 bg-card shadow-card transition-colors dark:border-slate-700"
            >
              {Option.isSome(folder) && <ComposerFolderChip folder={folder.value} onRemove={() => chooseFolderPath(null)} />}
              <ComposerUploadChips uploads={composerUploads} preparing={preparingUploads} onRemove={removeUpload} />
              <textarea
                ref={input}
                // A chat's view mounts whenever a chat is opened or started, so its composer starts focused.
                autoFocus
                rows={2}
                maxLength={MESSAGE_CHARS}
                aria-label="Message"
                placeholder={model ? `Message ${nameOf(model)}…` : "Message…"}
                value={composerText}
                onChange={(e) => {
                  setDraft({ ...draft, text: e.target.value, uploads: composerUploads, submitted: null })
                  setNotice(noticeAfterEdit)
                }}
                onPaste={(e) => {
                  // Office copies text with a picture of it beside; text that comes with a picture is pasted as text.
                  const fileImages = [...e.clipboardData.files].filter((file) => file.type.startsWith("image/"))
                  const images = fileImages.length > 0
                    ? fileImages
                    : [...e.clipboardData.items]
                        .filter((item) => item.kind === "file" && item.type.startsWith("image/"))
                        .flatMap((item) => {
                          const file = item.getAsFile()
                          return file ? [file] : []
                        })
                  const pasted = e.clipboardData.getData("text/plain")
                  // Pasting past the limit would keep only what fits, so the sent message would lose its end unnoticed.
                  const field = e.currentTarget
                  if (pasteTooLong(field.value, field.selectionStart, field.selectionEnd, pasted)) {
                    e.preventDefault()
                    setNotice(PASTE_TOO_LONG)
                    return
                  }
                  if (pasted.length > 0) return
                  if (images.length > 0) {
                    e.preventDefault()
                    void addFiles(images, true)
                  }
                }}
                onKeyDown={(e) => {
                  if (
                    submitsChatMessage(
                      e.key,
                      e.shiftKey,
                      e.nativeEvent.isComposing,
                      e.keyCode
                    )
                  ) {
                    e.preventDefault()
                    void submit()
                  }
                }}
                className="block max-h-[40vh] min-h-[56px] w-full resize-none bg-transparent [field-sizing:content] px-[22px] pb-1 pt-[18px] text-base leading-6 outline-none dark:placeholder:text-slate-500"
              />
              <div className="flex items-center justify-between gap-3 px-[18px] pb-3.5 pt-2.5">
                <div className="flex shrink-0 items-center">
                  {checkable && checkable.answer !== "" && (
                    <button type="button" aria-label="Fact check the last reply" title="Fact check the last reply on the web (sends it to Exa)" disabled={factState.waiting} onClick={factCheck}
                      className="chat-composer-icon mr-1 disabled:opacity-50"><GlobeIcon className="size-[18px]" /></button>
                  )}
                  <AddAttachmentMenu onFiles={(files) => void addFiles(files)} onFolder={addFolder} input={input} disabled={pending} />
                </div>
                <div className="flex min-w-0 items-center justify-end gap-2">
                  {loadingConversation ? (
                    <ModelPickerSkeleton />
                  ) : (
                    <ModelPicker
                      models={pickerModels}
                      model={model}
                      name={model ? nameOf(model) : modelId ? "Model unavailable" : "Select model"}
                      selected={settings.reasoningEffort}
                      onModel={(m) => patch({ model: Option.some(ServingModelId.make(m.id)), reasoningEffort: chatStartingSettings(m, saved).reasoningEffort })}
                      onEffort={(next) => patch({ reasoningEffort: Option.some(next) })}
                      onManage={() => navigate("models")}
                    />
                  )}
                  {!loadingConversation && (
                    <ComparePicker
                      models={pickerModels.filter((entry) => comparable(entry.model))}
                      chosen={compareModel?.id}
                      onChoose={(other) => setCompareModelId(other.id)}
                      disabled={!model || Boolean(active) || pending}
                      trigger={<>{compareIcon}Compare</>}
                      className={`inline-flex h-9 shrink-0 items-center gap-1.5 rounded-[13px] border px-3 text-[13px] font-medium disabled:opacity-50 [&_svg]:size-4 ${compareModel
                        ? "border-orange-500 bg-orange-200 text-orange-700 dark:bg-blue-800 dark:text-orange-400"
                        : "border-slate-200 text-slate-600 hover:bg-slate-100 dark:border-slate-700 dark:text-slate-300 dark:hover:bg-slate-800"}`}
                    />
                  )}
                  {inMemory !== undefined && !active && !pending && (
                    <UnloadButton onUnload={() => setWriting(false)} />
                  )}
                  {active ? (
                    <Button
                      type="button"
                      size="icon-lg"
                      className="rounded-[15px]"
                      aria-label="Stop generation"
                      disabled={stopState.waiting}
                      onClick={() =>
                        id && stop({ chatId: id, responseId: active.id })
                      }
                    >
                      <SquareIcon weight="fill" />
                    </Button>
                  ) : (
                    <Button
                      type="submit"
                      size="icon-lg"
                      className="rounded-[15px]"
                      aria-label="Send message"
                      disabled={!canSend}
                    >
                      {pending ? (
                        <CircleNotchIcon className="motion-safe:animate-spin" />
                      ) : (
                        <ArrowUpIcon weight="bold" />
                      )}
                    </Button>
                  )}
                </div>
              </div>
            </form>}
            <p className="mt-3 text-center text-xs text-slate-500">Open models can make mistakes. Check anything important.</p>
          </div>
        </div>
        {panel && <ChatCanvas artifact={panel} onClose={() => setPanel(null)} notify={setNotice} />}
        <FolderPicker
          open={browsing}
          onOpenChange={setBrowsing}
          initialPath={folder}
          title="Choose a folder to search"
          description="Edge reads its text and PDF files on this computer and shows the passages each answer used."
          confirmLabel="Search this folder"
          onChoose={chooseFolderPath}
        />
      </div>
    </section>
  )
}
