import type { ReactNode } from "react"
import type { MainPage } from "@magnitudedev/client-common"

/** The ink and navy bars across the top of each page, cut to a different length per page so each has its own mark. */
const BARS: Record<MainPage, readonly [string, string]> = {
  models: ["w-[30%] bg-navy-600", "left-[30%] w-[6%] bg-slate-950 dark:bg-slate-200"],
  connections: ["w-[22%] bg-slate-950 dark:bg-slate-200", "left-[22%] w-[36%] bg-navy-600"],
  chat: ["w-[42%] bg-navy-600", "left-[42%] w-[8%] bg-slate-950 dark:bg-slate-200"],
}

export function AccentBars({ page }: { page: MainPage }) {
  const [first, second] = BARS[page]
  return <div aria-hidden="true" className="pointer-events-none absolute inset-x-0 top-0 z-10 h-2.5">
    <div className={`absolute left-0 top-0 h-full ${first}`} />
    <div className={`absolute top-0 h-full ${second}`} />
  </div>
}

/** The small caps line above a page's title: where you are, and which of the three pages this is. */
export function PageEyebrow({ children, number }: { children: ReactNode; number: string }) {
  return <span className="label-mono">EDGE &nbsp; {children} &nbsp; {number}/03</span>
}
