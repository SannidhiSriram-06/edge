/**
 * What the chat shows before the first message: a diagram of a model at rest, the page's big number, and the marks
 * that frame it. Purely decorative, so it is hidden from assistive technology except for its caption.
 */
export function ChatIdleFigure() {
  return <div className="relative h-full min-h-72 overflow-hidden [container-type:size]">
    <div aria-hidden="true" className="pointer-events-none absolute left-0 top-2 select-none font-heading text-[clamp(120px,17vw,240px)] font-semibold leading-[0.85] tracking-[-0.05em]">03/</div>
    <div aria-hidden="true" className="pointer-events-none absolute right-0 top-0 hidden select-none font-display text-[min(96px,9.5cqh)] font-medium leading-none tracking-[-0.02em] text-transparent opacity-35 [text-orientation:mixed] [writing-mode:vertical-rl] [-webkit-text-stroke:1px_var(--magnitude-slate-950)] [transform:rotate(180deg)] lg:block dark:[-webkit-text-stroke:1px_var(--magnitude-slate-200)]">EDGE</div>
    <svg viewBox="0 0 720 560" fill="none" role="img" aria-label="Figure 1: idle chat, no messages yet" className="absolute left-1/2 top-4 hidden h-[min(560px,100%)] -translate-x-1/3 stroke-slate-950 sm:block dark:stroke-slate-200">
      <line x1="280" y1="10" x2="280" y2="550" strokeWidth="1.5" strokeDasharray="1 6" strokeLinecap="round" />
      <circle cx="280" cy="10" r="3.5" className="fill-slate-950 dark:fill-slate-200" />
      <circle cx="280" cy="550" r="3.5" className="fill-slate-950 dark:fill-slate-200" />
      <circle cx="280" cy="280" r="170" strokeWidth="1" />
      <ellipse cx="280" cy="280" rx="240" ry="70" transform="rotate(-22 280 280)" strokeWidth="1.4" strokeDasharray="2 6" strokeLinecap="round" />
      <circle cx="449" cy="169" r="8" className="fill-orange-500" stroke="none" />
      <polyline points="449,169 505,115 700,115" strokeWidth="1" />
      <text x="505" y="104" stroke="none" className="fill-slate-950 font-mono text-[11px] tracking-[0.14em] dark:fill-slate-200">NO MESSAGES YET</text>
      <line x1="110" y1="500" x2="450" y2="500" strokeWidth="1" />
      <polygon points="110,494 116,500 110,506 104,500" className="fill-slate-950 dark:fill-slate-200" />
      <polygon points="450,494 456,500 450,506 444,500" className="fill-slate-950 dark:fill-slate-200" />
      <text x="280" y="526" textAnchor="middle" stroke="none" className="fill-slate-950 font-mono text-[11px] tracking-[0.14em] dark:fill-slate-200">FIG 1 / IDLE</text>
      <g transform="translate(232 232) scale(2.4)" strokeWidth="0.9" strokeLinecap="square"><rect x="3" y="4" width="34" height="25" /><path d="M11 13l6 2M23 15l6-2M15 22q5 3 10 0M20 29v6M13 35h14" /></g>
    </svg>
    <div aria-hidden="true" className="pointer-events-none absolute bottom-0 right-[7.5rem] hidden h-[150px] w-[260px] bg-navy-600 md:block" />
    <div aria-hidden="true" className="pointer-events-none absolute bottom-[70px] right-[17.5rem] hidden h-[100px] w-[110px] bg-slate-950 md:block dark:bg-slate-200" />
    <div aria-hidden="true" className="pointer-events-none absolute bottom-6 right-[8.5rem] hidden select-none font-display text-[22px] font-bold leading-none tracking-[0.02em] text-white [writing-mode:vertical-rl] [transform:rotate(180deg)] md:block">ON DEVICE</div>
  </div>
}
