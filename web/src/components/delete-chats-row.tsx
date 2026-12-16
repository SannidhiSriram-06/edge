import { useState } from "react"
import { Result, useAtomSet, useAtomValue } from "@effect-atom/atom-react"
import { selectedChat, useAgentClient } from "@magnitudedev/client-common"
import { TrashIcon } from "@phosphor-icons/react"
import { pinnedStore } from "./chat/sidebar-list"
import { ConfirmDialog } from "./confirm-dialog"
import { ErrorNotice } from "./error-notice"
import { SettingsRow } from "./settings-row"
import { Button } from "./ui/button"

/** Settings → Storage: deletes every chat, after asking. */
export function DeleteChatsRow() {
  const client = useAgentClient()
  const remove = useAtomSet(client.Chat.RemoveAllChats)
  const removing = useAtomValue(client.Chat.RemoveAllChats)
  const select = useAtomSet(selectedChat)
  const [confirming, setConfirming] = useState(false)
  return <SettingsRow label="Chat history" hint="Every chat on this computer, with its messages and attached files. Models stay."
    alert={Result.isFailure(removing) && !removing.waiting ? <ErrorNotice title="Some chats weren’t deleted" description="Try again. Chats that were deleted stay deleted." /> : undefined}
    control={<Button size="sm" variant="destructive" disabled={removing.waiting} onClick={() => setConfirming(true)}><TrashIcon />{removing.waiting ? "Deleting…" : "Delete all chats…"}</Button>}>
    <ConfirmDialog open={confirming} onOpenChange={setConfirming} title="Delete all chats?" description="This permanently deletes every chat, including pinned ones. It can’t be undone."
      confirmLabel="Delete all" destructive onConfirm={() => { setConfirming(false); select(null); pinnedStore.set([]); remove({}) }} />
  </SettingsRow>
}
