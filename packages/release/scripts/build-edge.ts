/** Builds `release/Edge.app` for Apple silicon with the inference engine inside it. */
import { mkdir, rename, rm, writeFile, copyFile, chmod } from "node:fs/promises"
import { dirname, resolve } from "node:path"
import { Schema } from "effect"
import { IcnInstallationDeclaration } from "@magnitudedev/icn-protocol"
import { ACN_COORDINATION_REVISION, MAGNITUDE_VERSION } from "@magnitudedev/version"
import { buildInferenceBinary } from "../../../inference/scripts/compile"
import { hostById } from "../src/targets"
import { runAppleBuild } from "./apple/compile-bun"
import { signDesktopApplication } from "./apple/desktop"
import { buildAcnBinary } from "./build/acn"
import { run } from "./build/common"
import { buildDesktopApplication } from "./build/desktop"
import { desktopBuildEnvironment } from "./build/desktop-distribution"
import { inferenceArchiveSources } from "./build/host"
import { Effect } from "effect"

const root = resolve(import.meta.dirname, "../../..")
const output = resolve(root, "release")
const host = hostById("darwin-arm64")

const inference = await buildInferenceBinary({ host, profile: "release", diagnostics: "errors" })
// The service doesn't carry the browser app: the desktop loads its own copy.
const service = await buildAcnBinary(host.bunTarget, { entry: "packages/release/src/edge-binary.ts", webApp: false })
const cli = resolve(root, "packages/release/resources/macos/edge-command.sh")
await chmod(service, 0o755)
await run(["bun", "run", "build"], {
  cwd: resolve(root, "desktop"),
  env: await Effect.runPromise(desktopBuildEnvironment(host.id)),
})
const [packaged] = await runAppleBuild(buildDesktopApplication({
  service, cli, outputDirectory: resolve(output, ".desktop-build"),
  version: MAGNITUDE_VERSION, revision: ACN_COORDINATION_REVISION,
  target: { platform: "darwin", arch: "arm64" },
}))
if (!packaged) throw new Error("Desktop packaging produced no application")
const app = resolve(packaged, "Edge.app")

const engine = resolve(app, "Contents/Resources/engine")
const bundle = resolve(root, "inference/target/catalog-inputs/model-planner-inputs.bundle")
for (const file of inferenceArchiveSources(host, inference, bundle)) {
  const destination = resolve(engine, file.path)
  await mkdir(dirname(destination), { recursive: true })
  await copyFile(file.source, destination)
  await chmod(destination, file.mode)
}
// Local symbols are a tenth of the engine binary and nothing reads them at run time.
await run(["/usr/bin/strip", "-S", "-x", resolve(engine, "bin/magnitude-inference")], { cwd: root })
await writeFile(resolve(engine, "installation.json"), Schema.encodeSync(Schema.parseJson(IcnInstallationDeclaration))({
  schemaVersion: 1, nativeBuild: inference.identity.native_build,
}))

await runAppleBuild(signDesktopApplication(app))
await rm(resolve(output, "Edge.app"), { recursive: true, force: true })
await rename(app, resolve(output, "Edge.app"))
await rm(resolve(output, ".desktop-build"), { recursive: true, force: true })
console.log(`Built ${resolve(output, "Edge.app")}`)
