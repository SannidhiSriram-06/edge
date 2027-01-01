/**
 * Edge ships one executable for the background service and the `edge` command, so the app carries
 * one copy of the Bun runtime. `Resources/edge` runs it with `__cli` as the first argument.
 */
if (process.argv[2] === "__cli") {
  process.argv.splice(2, 1)
  await import("../../../cli/src/index")
} else await import("../../acn/src/binary")
export {}
