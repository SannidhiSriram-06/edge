import { ACCENTS, CHAT_SCALE, accentStore, chatScaleStore, reduceMotionStore } from "../stores/comfort-store"
import { SettingsRow } from "./settings-row"
import { Segmented, SegmentedItem } from "./ui/segmented"
import { Switch } from "./ui/switch"

const swatch = { clay: "bg-orange-500", olive: "bg-green-500", fig: "bg-rose-500" } as const

/** Accent, chat text size and motion: choices about this window alone. */
export function ComfortRows() {
  const accent = accentStore.use()
  const scale = chatScaleStore.use()
  const reduceMotion = reduceMotionStore.use()
  return <>
    <SettingsRow label="Accent" hint="The one color that marks what you can act on." control={
      <Segmented role="group" aria-label="Accent">
        {ACCENTS.map(value => <SegmentedItem key={value} aria-pressed={accent === value} selected={accent === value} onClick={() => accentStore.set(value)}>
          {/* Each swatch keeps its own color while another accent is in use. */}
          <span aria-hidden="true" data-swatch={value} className={`size-3 rounded-full ${swatch[value]}`} />{value[0]!.toUpperCase() + value.slice(1)}
        </SegmentedItem>)}
      </Segmented>} />
    <SettingsRow label="Chat text size" hint={`${Math.round(scale * 100)}%`} control={
      <input type="range" aria-label="Chat text size" min={CHAT_SCALE.min} max={CHAT_SCALE.max} step={CHAT_SCALE.step} value={scale}
        onChange={event => chatScaleStore.set(Number(event.target.value))} className="w-44 accent-orange-500" />} />
    <SettingsRow label="Reduce motion" hint="Turns off animations here, whatever your system says." control={
      <Switch aria-label="Reduce motion" checked={reduceMotion} onCheckedChange={checked => reduceMotionStore.set(checked)} />} />
  </>
}
