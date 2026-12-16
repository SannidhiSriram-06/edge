import { useState } from "react"
import { Result, useAtomSet, useAtomValue } from "@effect-atom/atom-react"
import { useAgentClient } from "@magnitudedev/client-common"
import { useRemoteAccess } from "../remote-access"
import { ErrorNotice } from "./error-notice"
import { SettingsRow } from "./settings-row"
import { Button } from "./ui/button"
import { Input } from "./ui/input"

/** Settings → General: the user's own Exa key, which checking facts needs. The key stays on the computer. */
export function FactCheckRow() {
  const client = useAgentClient()
  const { remote } = useRemoteAccess()
  const status = useAtomValue(client.FactCheck.GetFactCheckStatus({})).result
  const save = useAtomSet(client.FactCheck.SetFactCheckKey)
  const saving = useAtomValue(client.FactCheck.SetFactCheckKey)
  const [key, setKey] = useState("")
  const configured = Result.isSuccess(status) && status.value.configured
  return <SettingsRow label="Fact check"
    hint={<>Searches the web with your own <a href="https://dashboard.exa.ai/api-keys" target="_blank" rel="noreferrer" className="font-medium underline">Exa API key</a>. Only when you press Fact check, that question and answer are sent to Exa.</>}
    alert={Result.isFailure(saving) && !saving.waiting ? <ErrorNotice title="Your key wasn’t saved" description="Check that Edge’s data folder is writable, then try again." /> : undefined}
    control={remote ? <span className="text-xs text-slate-500">{configured ? "Key saved" : "Set on the computer running Edge"}</span>
      : configured ? <><span className="text-xs text-slate-500">Key saved</span><Button size="sm" variant="outline" disabled={saving.waiting} onClick={() => save({ key: null })}>Remove</Button></>
      : <form className="flex items-center gap-2" onSubmit={(event) => { event.preventDefault(); if (key.trim() !== "") { save({ key: key.trim() }); setKey("") } }}>
          <Input type="password" autoComplete="off" aria-label="Exa API key" placeholder="Exa API key" value={key} onChange={(event) => setKey(event.target.value)} className="h-9 w-52" />
          <Button type="submit" size="sm" variant="outline" disabled={key.trim() === "" || saving.waiting}>Save</Button>
        </form>} />
}
