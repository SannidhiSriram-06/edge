import { useLocalModelMutations } from "@magnitudedev/client-common"
import { EjectIcon } from "@phosphor-icons/react"

/** Frees the loaded model's memory from the chat; the next message loads it again. */
export function UnloadButton({ onUnload }: { onUnload: () => void }) {
  const { stop } = useLocalModelMutations()
  return <button type="button" aria-label="Unload model" title="Unload the model and free its memory" onClick={() => { onUnload(); stop() }}
    className="chat-composer-icon"><EjectIcon className="size-[18px]" /></button>
}
