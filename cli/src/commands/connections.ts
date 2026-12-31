import type { Command } from "@commander-js/extra-typings"

const loadRuntime = () => import("./connections-runtime")

export const registerConnectionsCommand = (program: Command): void => {
  const connections = program.command("connections")
    .description("Connect Edge models to agent harnesses")

  connections.command("list")
    .description("List supported harnesses and their Edge status")
    .action(() => loadRuntime().then(({ listConnections }) => listConnections()))

  connections.command("connect")
    .description("Connect a harness on this computer, for you, to Edge's models")
    .argument("<harness>", "Harness ID")
    .option("--set-model <model-id>", "Also select this Edge model in the harness")
    .option("--install-skill", "Install or refresh the Edge skill (automatic for Pi)")
    .action((harness, options) => loadRuntime().then(({ connectConnection }) =>
      connectConnection(harness, options.setModel, options.installSkill === true)))

  connections.command("sync")
    .description("Refresh configured harnesses with installed Edge models")
    .argument("[harness]", "Harness ID")
    .action((harness) => loadRuntime().then(({ syncConnections }) =>
      syncConnections(harness)))

  connections.command("remove")
    .description("Disconnect Edge from a harness")
    .argument("<harness>", "Harness ID")
    .action((harness) => loadRuntime().then(({ removeConnection }) =>
      removeConnection(harness)))
}
