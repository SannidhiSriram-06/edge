/** How a shortcut with the command key reads on the computer showing the page: ⌘K on Apple's, Ctrl+K elsewhere. */
export const shortcut = (key: string) => /Mac|iPhone|iPad/.test(navigator.userAgent) ? `⌘${key}` : `Ctrl+${key}`
