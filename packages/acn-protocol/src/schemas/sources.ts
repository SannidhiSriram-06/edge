import { Schema } from "effect"
import { tagged } from "./codec"

// The passages of a folder's files given to the model with a message. They are part of the stored
// message, so a citation opens what the model was shown even after the file changes.

/** Where in its file a passage is. */
export const PassageLocator = Schema.Union(
  tagged("lines", { start: Schema.Positive, end: Schema.Positive }),
  tagged("page", { page: Schema.Positive }),
)
export type PassageLocator = typeof PassageLocator.Type

export const SourcePassage = Schema.Struct({
  /** What the answer cites it by: unique within its chat. */
  number: Schema.Positive,
  /** Relative to the folder, with `/` separators. */
  path: Schema.String,
  locator: PassageLocator,
  text: Schema.String,
})
export type SourcePassage = typeof SourcePassage.Type

export const SkippedFile = Schema.Struct({
  path: Schema.String,
  reason: Schema.Literal("unreadable", "too_large", "not_text", "no_text_layer", "limit"),
})
export type SkippedFile = typeof SkippedFile.Type

/** What a search of a folder gave one message. */
export const MessageSources = Schema.Struct({
  /** The folder's absolute path on the service's computer. */
  folder: Schema.String,
  passages: Schema.Array(SourcePassage),
  /** How many of its files were searched. */
  files: Schema.NonNegativeInt,
  /** How many files could not be searched, and the first of them. */
  skippedCount: Schema.NonNegativeInt,
  skipped: Schema.Array(SkippedFile),
})
export type MessageSources = typeof MessageSources.Type
