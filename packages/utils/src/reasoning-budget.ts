/**
 * Thinking levels between off and uncapped. A model with a single thinking mode offers only "none" and "high" itself;
 * these levels run that mode under a hard cap on its thinking tokens, which the engine enforces. Each is an effort
 * value of its own, carried through chats and settings like any other, and turned into the engine's request
 * (`reasoning_effort: "high"` with `thinking_budget_tokens`) only where the request is built.
 */
export const THINKING_BUDGETS = [
  { effort: "budget-1024", label: "Light", tokens: 1024 },
  { effort: "budget-4096", label: "Medium", tokens: 4096 },
  { effort: "budget-16384", label: "High", tokens: 16384 },
] as const

/** The thinking-token cap an effort value stands for, or null for an effort the engine declares itself. */
export const thinkingBudgetOf = (effort: string): number | null =>
  THINKING_BUDGETS.find((budget) => budget.effort === effort)?.tokens ?? null

/** Whether a model's declared efforts are only a thinking switch, the models these levels apply to. */
export const hasThinkingBudgets = (declared: readonly string[]): boolean =>
  declared.includes("high") && declared.every((effort) => effort === "none" || effort === "high")
