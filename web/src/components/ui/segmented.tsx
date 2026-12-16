import type { ComponentProps, ReactNode } from "react"
import { cn } from "@/lib/utils"

/** A row of mutually exclusive choices in one well, the chosen one raised. Callers give each choice its own semantics. */
export function Segmented({ className, children, ...props }: ComponentProps<"div"> & { children: ReactNode }) {
  return <div className={cn("inline-flex gap-0.5 rounded-lg border border-slate-200 bg-slate-150 p-1 dark:border-slate-750 dark:bg-slate-900", className)} {...props}>{children}</div>
}

export function SegmentedItem({ selected, className, children, ...props }: ComponentProps<"button"> & { selected: boolean }) {
  return <button type="button"
    className={cn("inline-flex h-9 cursor-pointer items-center gap-2 rounded-[13px] px-3.5 text-[13.5px] whitespace-nowrap focus-visible:outline-2 focus-visible:outline-orange-500 disabled:opacity-50 [&_svg]:size-4",
      selected ? "bg-card font-medium text-slate-950 shadow-card dark:text-slate-50" : "text-slate-600 hover:text-slate-950 dark:text-slate-300 dark:hover:text-slate-50", className)}
    {...props}>{children}</button>
}
