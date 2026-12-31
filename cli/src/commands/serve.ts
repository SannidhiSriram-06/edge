import type { Command } from "@commander-js/extra-typings"

export const registerServeCommand = (program: Command): void => {
  program.command("serve").description("Run Edge in the foreground")
    .action(() => import("./serve-runtime").then(({ runServe }) => runServe()))
}
