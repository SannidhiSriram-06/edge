import { Schema } from "effect"

/** The host's memory as macOS Activity Monitor counts it: app, wired and compressed memory. */
export const SystemMemorySchema = Schema.Union(
  Schema.TaggedStruct("Unavailable", {}),
  Schema.TaggedStruct("Available", { usedBytes: Schema.NonNegativeInt, totalBytes: Schema.NonNegativeInt }),
)
export type SystemMemory = typeof SystemMemorySchema.Type
