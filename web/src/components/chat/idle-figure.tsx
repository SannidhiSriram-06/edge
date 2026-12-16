/** Morning until noon, afternoon until six, evening after. */
export const dayPart = (hour: number) => hour >= 5 && hour < 12 ? "morning" : hour >= 12 && hour < 18 ? "afternoon" : "evening"

/**
 * What the chat shows before the first message: Edge's face, a greeting, and where the work happens.
 * Decorative apart from its text, so the drawing is hidden from assistive technology.
 */
export function ChatIdleFigure() {
  return <div className="flex flex-1 flex-col items-center justify-center gap-3.5 py-4 text-center [@media(max-height:760px)]:gap-2">
    <svg aria-hidden="true" viewBox="0 0 120 120" fill="none" className="size-28 shrink-0 [@media(max-height:860px)]:size-20 [@media(max-height:700px)]:hidden">
      <ellipse cx="60" cy="62" rx="54" ry="20" className="stroke-slate-300 dark:stroke-slate-700" strokeWidth="1.5" strokeDasharray="3 5" transform="rotate(-18 60 62)" />
      <rect x="26" y="26" width="68" height="68" rx="26" className="fill-card stroke-slate-300 dark:stroke-slate-700" strokeWidth="1.5" />
      <ellipse cx="48" cy="56" rx="4" ry="5.5" className="fill-slate-950 dark:fill-slate-50" />
      <ellipse cx="72" cy="56" rx="4" ry="5.5" className="fill-slate-950 dark:fill-slate-50" />
      <path d="M46 71c4.5 6 23.5 6 28 0" className="stroke-slate-950 dark:stroke-slate-50" strokeWidth="3.2" strokeLinecap="round" />
      <circle cx="41" cy="67" r="4.5" className="fill-orange-500" opacity="0.35" />
      <circle cx="79" cy="67" r="4.5" className="fill-orange-500" opacity="0.35" />
      <circle cx="102" cy="44" r="7.5" className="fill-orange-500" />
    </svg>
    <h2 className="mt-2.5 font-serif text-[58px] [@media(max-height:860px)]:mt-0 [@media(max-height:860px)]:text-[44px] font-normal leading-[1.02] tracking-[-0.015em]">Good <em className="serif-accent">{dayPart(new Date().getHours())}.</em></h2>
    <p className="text-base leading-6 text-slate-600 dark:text-slate-300">Everything here runs on this computer. Nothing leaves it.</p>
  </div>
}
