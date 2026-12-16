/** English text averages about three words for every four tokens. */
export const wordsPerSecond = (tokensPerSecond: number): number => Math.round(tokensPerSecond * 0.75)
