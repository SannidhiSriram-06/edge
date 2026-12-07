import { Button as ButtonPrimitive } from "@base-ui/react/button"
import { cva, type VariantProps } from "class-variance-authority"

import { cn } from "@/lib/utils"

const buttonVariants = cva(
  "group/button inline-flex shrink-0 items-center justify-center rounded-md border border-transparent bg-clip-padding label-mono text-[11px] font-medium whitespace-nowrap transition-colors outline-none select-none focus-visible:border-slate-950 focus-visible:ring-2 focus-visible:ring-slate-950/20 active:not-aria-[haspopup]:translate-y-px disabled:pointer-events-none disabled:opacity-50 aria-invalid:border-red-600 aria-invalid:ring-1 aria-invalid:ring-red-600/20 [&_svg]:pointer-events-none [&_svg]:shrink-0 [&_svg:not([class*='size-'])]:size-4 dark:focus-visible:border-navy-600 dark:focus-visible:ring-navy-600/30 dark:aria-invalid:border-red-400 dark:aria-invalid:ring-red-400/30",
  {
    variants: {
      variant: {
        default:
          "bg-slate-950 text-slate-50 hover:bg-orange-500 hover:text-slate-950 dark:bg-navy-600 dark:text-white dark:hover:bg-orange-500",
        outline:
          "border-slate-950 bg-transparent text-slate-950 hover:bg-navy-600 hover:text-white aria-expanded:bg-navy-600 aria-expanded:text-white dark:border-slate-300 dark:bg-transparent dark:text-slate-100 dark:hover:bg-navy-600 dark:hover:text-white dark:aria-expanded:bg-navy-600 dark:aria-expanded:text-white",
        secondary:
          "bg-slate-150 text-slate-950 hover:bg-navy-600 hover:text-white aria-expanded:bg-navy-600 aria-expanded:text-white dark:bg-slate-800 dark:text-slate-200 dark:hover:bg-navy-600 dark:hover:text-white dark:aria-expanded:bg-navy-600 dark:aria-expanded:text-white",
        ghost:
          "text-slate-950 hover:bg-navy-600 hover:text-white aria-expanded:bg-navy-600 aria-expanded:text-white dark:text-slate-300 dark:hover:bg-navy-600 dark:hover:text-white dark:aria-expanded:bg-navy-600 dark:aria-expanded:text-white",
        destructive:
          "bg-red-600 text-white hover:bg-red-700 focus-visible:border-red-600 focus-visible:ring-red-600/30 dark:bg-red-500 dark:text-slate-925 dark:hover:bg-red-400 dark:focus-visible:border-red-400 dark:focus-visible:ring-red-400/30",
        link: "text-slate-850 underline-offset-4 hover:underline dark:text-slate-200",
        unstyled: "",
      },
      size: {
        default:
          "h-9 gap-2 px-3.5 has-data-[icon=inline-end]:pr-2 has-data-[icon=inline-start]:pl-2",
        xs: "h-6 gap-1 rounded-md px-2 text-xs has-data-[icon=inline-end]:pr-1.5 has-data-[icon=inline-start]:pl-1.5 [&_svg:not([class*='size-'])]:size-3",
        sm: "h-8 gap-1.5 px-3 has-data-[icon=inline-end]:pr-1.5 has-data-[icon=inline-start]:pl-1.5 [&_svg:not([class*='size-'])]:size-3.5",
        lg: "h-11 gap-2 px-5 has-data-[icon=inline-end]:pr-2 has-data-[icon=inline-start]:pl-2",
        icon: "size-9",
        "icon-xs": "size-6 rounded-md [&_svg:not([class*='size-'])]:size-3",
        "icon-sm": "size-7 rounded-md",
        "icon-lg": "size-11",
        unstyled: "",
      },
    },
    defaultVariants: {
      variant: "default",
      size: "default",
    },
  }
)

function Button({
  className,
  variant = "default",
  size = "default",
  ...props
}: ButtonPrimitive.Props & VariantProps<typeof buttonVariants>) {
  return (
    <ButtonPrimitive
      data-slot="button"
      className={
        variant === "unstyled"
          ? cn(
              "disabled:pointer-events-none disabled:opacity-50",
              className
            )
          : cn(buttonVariants({ variant, size, className }))
      }
      {...props}
    />
  )
}

export { Button, buttonVariants }
