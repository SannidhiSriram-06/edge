import { shortcut } from "../../lib/shortcut"
import { useEffect, useRef, useState } from "react"
import { createPortal } from "react-dom"
import { Result, useAtomSet, useAtomValue } from "@effect-atom/atom-react"
import { DateTime, Option } from "effect"
import type { ApplicationPage, MainPage } from "@magnitudedev/client-common"
import { selectedChat, useAgentClient } from "@magnitudedev/client-common"
import type { ChatSummary } from "@magnitudedev/sdk"
import { CircleNotchIcon, DotsThreeIcon, MagnifyingGlassIcon, PencilSimpleIcon, PushPinIcon, PushPinSlashIcon, TrashIcon } from "@phosphor-icons/react"
import { stored } from "../../lib/stored"
import { SentAt } from "./shared"
import { ConfirmDialog } from "../confirm-dialog"
import { CHAT_TITLE_MAX_LENGTH, renameOf } from "./rename"
import { ChatListSkeleton } from "./skeletons"

const PAGE = 30

/** Chats kept at the top of the list, in this window. */
export const pinnedStore = stored<readonly string[]>("magnitude.chat.pinned", [], value => Array.isArray(value) && value.every(id => typeof id === "string") ? value : null)

export type SidebarServiceState = "starting" | "ready" | "unavailable"

function Row({ chat, current, open }: { chat: ChatSummary; current: boolean; open: () => void }) {
  const pins = pinnedStore.use()
  const pinned = pins.includes(chat.id)
  const client = useAgentClient()
  const rename = useAtomSet(client.Chat.RenameChat)
  const remove = useAtomSet(client.Chat.RemoveChat)
  const select = useAtomSet(selectedChat)
  const selected = useAtomValue(selectedChat)
  const [menu, setMenu] = useState(false)
  const [editing, setEditing] = useState<string | null>(null)
  const [confirming, setConfirming] = useState(false)
  const menuRef = useRef<HTMLDivElement>(null)
  const popRef = useRef<HTMLDivElement>(null)
  // The menu is drawn over the whole window: inside the scrolling chat list it would be clipped below the last row.
  const [anchor, setAnchor] = useState<{ top: number; right: number } | null>(null)
  const toggle = () => {
    const rect = menuRef.current?.getBoundingClientRect()
    setAnchor(rect ? { top: rect.bottom + 2, right: window.innerWidth - rect.right } : null)
    setMenu(!menu)
  }
  useEffect(() => {
    if (!menu) return
    const close = (event: Event) => {
      const target = event.target as Node
      if (!menuRef.current?.contains(target) && !popRef.current?.contains(target)) setMenu(false)
    }
    const dismiss = () => setMenu(false)
    document.addEventListener("mousedown", close)
    window.addEventListener("resize", dismiss)
    document.addEventListener("scroll", dismiss, true)
    return () => {
      document.removeEventListener("mousedown", close)
      window.removeEventListener("resize", dismiss)
      document.removeEventListener("scroll", dismiss, true)
    }
  }, [menu])
  const save = (title: string) => {
    Option.map(renameOf({ chatId: chat.id, from: chat.title }, title), rename)
    setEditing(null)
  }
  return (
    <div className={pinned ? "chat-list-row -order-1" : "chat-list-row"} data-current={current} data-menu={menu}>
      {editing !== null ? (
        <input
          autoFocus
          aria-label="Chat name"
          maxLength={CHAT_TITLE_MAX_LENGTH}
          className="chat-list-rename"
          value={editing}
          onChange={(event) => setEditing(event.target.value)}
          onBlur={() => save(editing)}
          onKeyDown={(event) => {
            if (event.key === "Enter") save(editing)
            if (event.key === "Escape") setEditing(null)
          }}
        />
      ) : (
        <button type="button" className="chat-list-title" title={chat.title} onClick={open} aria-current={current ? "page" : undefined}>
          <span className="flex min-w-0 flex-1 flex-col">
            <span className="truncate">{chat.title}</span>
            <span className="truncate text-xs font-normal text-slate-500">{pinned && <PushPinIcon aria-label="Pinned" weight="fill" className="mr-1 inline size-3 align-[-1px]" />}<SentAt time={DateTime.toEpochMillis(chat.time.updated)} /></span>
          </span>
          <span className="chat-list-status">{chat.running && <ChatInProgress />}</span>
        </button>
      )}
      {editing === null && (
        <div className="relative" ref={menuRef}>
          <button type="button" aria-label={`Options for ${chat.title}`} aria-expanded={menu} className="chat-list-more" onClick={toggle}>
            <DotsThreeIcon weight="bold" />
          </button>
          {menu && anchor && createPortal(
            <div role="menu" ref={popRef} className="chat-list-menu" style={{ top: anchor.top, right: anchor.right }}>
              <button type="button" role="menuitem" onClick={() => { setMenu(false); pinnedStore.set(pinned ? pins.filter(id => id !== chat.id) : [...pins, chat.id]) }}>
                {pinned ? <><PushPinSlashIcon /> Unpin</> : <><PushPinIcon /> Pin</>}
              </button>
              <button type="button" role="menuitem" onClick={() => { setMenu(false); setEditing(chat.title) }}>
                <PencilSimpleIcon /> Rename
              </button>
              <button type="button" role="menuitem" className="chat-list-danger" onClick={() => { setMenu(false); setConfirming(true) }}>
                <TrashIcon /> Delete
              </button>
            </div>,
            document.body,
          )}
        </div>
      )}
      <ConfirmDialog
        open={confirming}
        onOpenChange={setConfirming}
        title="Delete this chat?"
        description={`“${chat.title}” and its messages will be deleted.`}
        confirmLabel="Delete"
        destructive
        onConfirm={() => {
          remove({ chatId: chat.id })
          if (pinned) pinnedStore.set(pins.filter(id => id !== chat.id))
          if (selected === chat.id) select(null)
          setConfirming(false)
        }}
      />
    </div>
  )
}

/** A chat's response in progress, from its start to its end: a spinner, named for assistive technology. */
function ChatInProgress() {
  return <CircleNotchIcon role="img" aria-label="In progress" className="size-3 motion-safe:animate-spin" />
}

/**
 * The Chat tab's status: while another page shows, and with it no list of chats, a spinner while any recent chat has a
 * response in progress; on Chat, each chat's row shows its own. It reads the chat list's first page, which ACN tells
 * of each response's start and end, so it follows them without a timer.
 */
export function ChatTabStatus({ page }: { page: MainPage }) {
  const client = useAgentClient()
  const listed = useAtomValue(client.Chat.ListChats({ offset: 0, limit: PAGE })).result
  return page !== "chat" && Result.isSuccess(listed) && listed.value.chats.some((chat) => chat.running) ? <ChatInProgress /> : null
}

/**
 * What the sidebar shows under its Chat tab: the recent chats while Chat is the page in the main area, Settings open
 * over it or not, and nothing while Models or Connections is.
 */
export function SidebarChats({ page, navigate, onNavigate, serviceState = "ready" }: {
  page: MainPage
  navigate?: (page: ApplicationPage) => void
  onNavigate?: () => void
  serviceState?: SidebarServiceState
}) {
  if (page !== "chat") return null
  if (serviceState === "starting") return <ChatListSkeleton />
  if (serviceState !== "ready" || !navigate) return null
  return <ChatList navigate={navigate} onNavigate={onNavigate} />
}

/**
 * The recent chats, newest first after the pinned ones, a page at a time, loading the next page as the list's end comes
 * into view; the open chat is marked. ⌘F searches every chat's title.
 */
export function ChatList({ navigate, onNavigate }: { navigate: (page: ApplicationPage) => void; onNavigate?: () => void }) {
  const [pages, setPages] = useState(1)
  const [search, setSearch] = useState<string | null>(null)
  const pins = pinnedStore.use()
  const client = useAgentClient()
  // Nothing to search until the first page is in, so the loading list stays inert.
  const loaded = Result.isSuccess(useAtomValue(client.Chat.ListChats({ offset: 0, limit: PAGE })).result)
  const field = useRef<HTMLInputElement>(null)
  useEffect(() => {
    const listener = (event: KeyboardEvent) => {
      if (!(event.metaKey || event.ctrlKey) || event.altKey || event.shiftKey || event.key !== "f") return
      event.preventDefault()
      setSearch(current => current ?? "")
      field.current?.focus()
    }
    window.addEventListener("keydown", listener)
    return () => window.removeEventListener("keydown", listener)
  }, [])
  const query = search?.trim().toLowerCase() ?? ""
  return <>
    {loaded && <div className="flex shrink-0 items-center justify-between pb-2 pl-3 pr-1 pt-[22px]">
      <span className="font-mono text-[11px] uppercase tracking-[0.12em] text-slate-500 dark:text-slate-400">Recent</span>
      <button type="button" aria-label="Search chats" aria-expanded={search !== null} title={`Search chats (${shortcut("F")})`} onClick={() => setSearch(current => current === null ? "" : null)}
        className="inline-flex size-6 items-center justify-center rounded-xs text-slate-500 hover:bg-slate-150 focus-visible:outline-2 focus-visible:outline-orange-500 dark:hover:bg-slate-800">
        <MagnifyingGlassIcon aria-hidden="true" className="size-4" />
      </button>
    </div>}
    {search !== null && <input ref={field} autoFocus aria-label="Search chat titles" placeholder="Search chats…" value={search}
      onChange={event => setSearch(event.target.value)} onKeyDown={event => { if (event.key === "Escape") setSearch(null) }}
      className="mb-2 h-9 w-full shrink-0 rounded-md border border-slate-300 bg-card px-3 text-[13px] outline-none focus-visible:border-orange-500 dark:border-slate-700" />}
    <div className="chat-list">
      {Array.from({ length: pages }, (_, index) => (
        // Searching, or keeping pinned chats on top, needs every page rather than only those scrolled to.
        <ChatListPage key={index} offset={index * PAGE} last={index === pages - 1} more={() => setPages(index + 2)} query={query} all={query !== "" || pins.length > 0} navigate={navigate} onNavigate={onNavigate} />
      ))}
      {query !== "" && <p className="chat-list-empty hidden only:block">No chats match.</p>}
    </div>
  </>
}

function ChatListPage({ offset, last, more, query, all, navigate, onNavigate }: {
  offset: number
  last: boolean
  more: () => void
  query: string
  all: boolean
  navigate: (page: ApplicationPage) => void
  onNavigate: (() => void) | undefined
}) {
  const client = useAgentClient()
  const listed = useAtomValue(client.Chat.ListChats({ offset, limit: PAGE })).result
  const selected = useAtomValue(selectedChat)
  const select = useAtomSet(selectedChat)
  const end = useRef<HTMLDivElement>(null)
  const hasMore = Result.isSuccess(listed) && listed.value.hasMore
  useEffect(() => {
    const node = end.current
    if (!last || !hasMore || node === null) return
    const observer = new IntersectionObserver((entries) => { if (entries.some((entry) => entry.isIntersecting)) more() })
    observer.observe(node)
    return () => observer.disconnect()
  }, [last, hasMore])
  useEffect(() => { if (all && last && hasMore) more() }, [all, last, hasMore])
  if (Result.isInitial(listed)) return offset === 0 ? <ChatListSkeleton /> : <ChatListSkeleton rows={2} />
  if (Result.isFailure(listed)) return offset === 0 ? <p className="chat-list-empty">Couldn’t load chats.</p> : null
  if (!Result.isSuccess(listed)) return null
  if (offset === 0 && listed.value.chats.length === 0) return <p className="chat-list-empty">No chats yet.</p>
  return <>
    {listed.value.chats.filter((chat) => chat.title.toLowerCase().includes(query)).map((chat) => (
      <Row
        key={chat.id}
        chat={chat}
        current={selected === chat.id}
        open={() => {
          select(chat.id)
          navigate("chat")
          onNavigate?.()
        }}
      />
    ))}
    {last && hasMore && <div ref={end} aria-hidden="true" className="h-px" />}
  </>
}
