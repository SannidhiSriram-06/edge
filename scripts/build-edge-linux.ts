/**
 * Packages this checkout as Edge's `.deb` and `.rpm` for this machine's architecture: the desktop from `desktop/out`,
 * the service and CLI built here, and the engine installation from `bun run icn:build:release`. Run on Linux after
 * `bun packages/version/scripts/generate-version.ts --dev`, the engine build and `bun run build` in desktop/.
 */
import { cp, readFile } from "node:fs/promises"
import { resolve } from "node:path"
import { BunContext } from "@effect/platform-bun"
import { Effect } from "effect"
import { ACN_COORDINATION_REVISION, MAGNITUDE_VERSION } from "@magnitudedev/version"
import { currentHost, hostById } from "@magnitudedev/release/targets"
import { buildAcnBinary } from "../packages/release/scripts/build/acn"
import { buildCliBinary } from "../packages/release/scripts/build/cli"
import { buildDesktopApplication } from "../packages/release/scripts/build/desktop"
import { buildLinuxDesktopInstaller } from "../packages/release/scripts/build/desktop-linux"

// Only a development identity runs the engine bundled beside the service; a release identity downloads upstream's.
if (!MAGNITUDE_VERSION.includes("+dev.")) {
  throw new Error(`MAGNITUDE_VERSION is ${MAGNITUDE_VERSION}, not a development identity`)
}
if (process.platform !== "linux") throw new Error("Edge's Linux packages are built on Linux")

const root = resolve(import.meta.dir, "..")
const arch = process.arch === "arm64" ? "arm64" : "x64"
const output = resolve(root, "dist-linux")
// The Mac app's version file is Edge's version on every platform.
const version = (await readFile(resolve(root, "mac/VERSION"), "utf8")).trim()
const { bunTarget } = hostById(currentHost())
const cli = await buildCliBinary(bunTarget)
const service = await buildAcnBinary(bunTarget)

await Effect.runPromise(Effect.gen(function* () {
  const [app] = yield* buildDesktopApplication({
    service, cli, outputDirectory: resolve(output, "app"),
    version: MAGNITUDE_VERSION, revision: ACN_COORDINATION_REVISION, target: { platform: "linux", arch },
  })
  yield* Effect.promise(() => cp(resolve(root, "inference/target/development"), resolve(app!, "resources/inference"), { recursive: true }))
  for (const format of ["deb", "rpm"] as const) {
    const built = yield* buildLinuxDesktopInstaller({
      app: app!, output, arch, format, version, revision: ACN_COORDINATION_REVISION,
    })
    console.log(`Packaged: ${built.output}`)
  }
}).pipe(Effect.provide(BunContext.layer)))
