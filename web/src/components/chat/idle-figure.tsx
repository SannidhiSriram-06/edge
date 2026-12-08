/**
 * What the chat shows before the first message: a small orbit, one line of what this is, and where the work happens.
 * Decorative apart from its text, so the drawing is hidden from assistive technology.
 */
export function ChatIdleFigure() {
  return <div className="flex h-full min-h-72 flex-col items-center justify-center gap-5 text-center">
    <svg aria-hidden="true" viewBox="0 0 120 120" fill="none" className="size-24 stroke-slate-950 dark:stroke-slate-200">
      <circle cx="60" cy="60" r="34" strokeWidth="1" />
      <ellipse cx="60" cy="60" rx="52" ry="16" transform="rotate(-22 60 60)" strokeWidth="1" strokeDasharray="2 4" />
      <rect x="48" y="50" width="24" height="20" strokeWidth="1.2" />
      <path d="M54 58h2M64 58h2M55 64q5 3 10 0" strokeWidth="1.2" />
      <rect x="92" y="34" width="8" height="8" className="fill-orange-500" stroke="none" />
    </svg>
    <div>
      <p className="font-heading text-[22px] font-semibold leading-7 tracking-[-0.015em]">Ask your machine anything.</p>
      <p className="mt-1 text-[13px] text-slate-600 dark:text-slate-400">Runs on this computer. Nothing leaves it.</p>
    </div>
  </div>
}
