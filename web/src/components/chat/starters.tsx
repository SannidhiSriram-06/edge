import { useState } from "react"
import { PlusIcon, XIcon } from "@phosphor-icons/react"
import { stored } from "../../lib/stored"
import { Button } from "../ui/button"
import { Dialog, DialogContent, DialogTitle } from "../ui/dialog"
import { Input } from "../ui/input"
import { cn } from "@/lib/utils"

export interface Starter { readonly name: string; readonly systemPrompt: string }

export const BUILT_IN_STARTERS: readonly Starter[] = [
  { name: "Patient tutor", systemPrompt: "You are a patient tutor. Explain one step at a time in plain words, check understanding before moving on, and never make the learner feel slow." },
  { name: "Code reviewer", systemPrompt: "You are a careful code reviewer. Point out bugs first, then risks, then style. Be specific, quote the line, and suggest the smallest fix." },
]

const isStarter = (value: unknown): value is Starter =>
  typeof value === "object" && value !== null && typeof (value as Starter).name === "string" && typeof (value as Starter).systemPrompt === "string"

const savedStarters = stored<readonly Starter[]>("magnitude.starters", [], value => Array.isArray(value) && value.every(isStarter) ? value : null)

const chip = "inline-flex h-8 items-center gap-1.5 rounded-[11px] border px-3 text-[13px] focus-visible:outline-2 focus-visible:outline-orange-500"

/** Personas a new chat can start as: the built-in ones, then those saved here. No choice leaves the model's own instructions. */
export function Starters({ selected, onSelect }: { selected: string | undefined; onSelect: (systemPrompt: string | null) => void }) {
  const saved = savedStarters.use()
  const [adding, setAdding] = useState(false)
  const [name, setName] = useState("")
  const [instructions, setInstructions] = useState("")
  const valid = name.trim() !== "" && instructions.trim() !== ""
  const save = () => {
    if (!valid) return
    savedStarters.set([...saved.filter(starter => starter.name !== name.trim()), { name: name.trim(), systemPrompt: instructions.trim() }])
    onSelect(instructions.trim())
    setName(""); setInstructions(""); setAdding(false)
  }
  return <div className="mb-3 flex flex-wrap items-center justify-center gap-2" role="group" aria-label="Starters">
    {[...BUILT_IN_STARTERS, ...saved].map(starter => {
      const chosen = selected === starter.systemPrompt
      const removable = saved.includes(starter)
      return <span key={starter.name} className={cn("inline-flex items-center rounded-[11px]", chosen ? "bg-orange-200 dark:bg-blue-800" : "")}>
        <button type="button" aria-pressed={chosen} title={starter.systemPrompt} onClick={() => onSelect(chosen ? null : starter.systemPrompt)}
          className={cn(chip, chosen ? "border-orange-500 font-medium text-orange-700 dark:text-orange-400" : "border-slate-200 bg-card dark:border-slate-750")}>{starter.name}</button>
        {removable && chosen && <button type="button" aria-label={`Delete ${starter.name}`} className="px-1.5" onClick={() => { onSelect(null); savedStarters.set(saved.filter(other => other !== starter)) }}><XIcon className="size-3" /></button>}
      </span>
    })}
    <button type="button" onClick={() => setAdding(true)} className={cn(chip, "border-transparent text-slate-600 hover:bg-slate-100 dark:text-slate-300 dark:hover:bg-slate-800")}><PlusIcon className="size-3.5" />New starter</button>
    <Dialog open={adding} onOpenChange={setAdding}>
      <DialogContent>
        <DialogTitle className="font-serif text-[28px] font-normal">New starter</DialogTitle>
        <Input aria-label="Starter name" placeholder="Name" value={name} onChange={event => setName(event.target.value)} />
        <textarea aria-label="Instructions" placeholder="How should the model behave?" rows={5} value={instructions} onChange={event => setInstructions(event.target.value)}
          className="w-full resize-none rounded-md border border-slate-300 bg-card px-3.5 py-2.5 text-[13px] outline-none focus-visible:border-orange-500 dark:border-slate-700" />
        <div className="flex justify-end gap-2">
          <Button variant="ghost" onClick={() => setAdding(false)}>Cancel</Button>
          <Button disabled={!valid} onClick={save}>Save starter</Button>
        </div>
      </DialogContent>
    </Dialog>
  </div>
}
