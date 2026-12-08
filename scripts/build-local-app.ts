/**
 * Packages this worktree as an ad-hoc signed macOS app for personal use: the desktop from `desktop/out`, the service and
 * CLI built here. Not a release: no Developer ID, no notarization, no updates. Run `bun run build` in desktop/ first.
 */
import { cp, rename, rm } from "node:fs/promises"
import { $ } from "bun"
import { resolve } from "node:path"
import { buildAcnBinary } from "../packages/release/scripts/build/acn"
import { buildCliBinary } from "../packages/release/scripts/build/cli"
import { buildDesktopApplication } from "../packages/release/scripts/build/desktop"
import { runAppleBuild } from "../packages/release/scripts/apple/compile-bun"
import { ACN_COORDINATION_REVISION, MAGNITUDE_VERSION } from "@magnitudedev/version"

// The service runs the engine installation bundled below only under a development identity ("+dev."); under a release
// identity it downloads and runs the published engine instead, so this app would never run the engine built here.
// `bun packages/version/scripts/generate-version.ts --dev` writes that identity; run it before the desktop build.
if (!MAGNITUDE_VERSION.includes("+dev.")) {
  throw new Error(
    `MAGNITUDE_VERSION is ${MAGNITUDE_VERSION}, not a development identity: run \`bun packages/version/scripts/generate-version.ts --dev\`, then \`bun run build\` in desktop/, then this script`,
  )
}
const root = resolve(import.meta.dir, "..")
const target = process.arch === "arm64" ? "bun-darwin-arm64" : "bun-darwin-x64"
const cli = await buildCliBinary(target)
const acn = await buildAcnBinary(target)
const packages = await runAppleBuild(buildDesktopApplication({
  service: acn, cli, outputDirectory: resolve(root, process.env.MAGNITUDE_APP_OUT ?? "dist-app"),
  version: MAGNITUDE_VERSION, revision: ACN_COORDINATION_REVISION, target: { platform: "darwin", arch: process.arch === "arm64" ? "arm64" : "x64" },
}))
// An engine installation (bin/, catalog/, installation.json) beside the service executable: MAGNITUDE_ENGINE, else the
// one built by `bun run icn:build:release`.
const engine = process.env.MAGNITUDE_ENGINE ?? resolve(root, "inference/target/development")
const appName = "Edge"
const brand = resolve(root, "assets/brand/edge")
const bundles: string[] = []
for (const directory of packages) {
  const original = resolve(directory, "Magnitude.app")
  await cp(engine, resolve(original, "Contents/Resources/inference"), { recursive: true })
  // Brand the bundle: name, icon (Finder/Dock icon plus the in-app window icon). The executable keeps its internal name.
  const plist = resolve(original, "Contents/Info.plist")
  // Its own bundle identifier, so macOS never treats Edge and an installed Magnitude as one app. CFBundleName stays
  // "Magnitude": Electron finds its helper apps ("Magnitude Helper.app") by it, and the app does not start without them.
  await $`/usr/libexec/PlistBuddy -c ${"Set :CFBundleName Magnitude"} -c ${"Set :CFBundleIdentifier dev.edge.desktop"} -c ${`Set :CFBundleDisplayName ${appName}`} ${plist}`
  await cp(resolve(brand, "Edge.icns"), resolve(original, "Contents/Resources/electron.icns"))
  await cp(resolve(brand, "application-icon.png"), resolve(original, "Contents/Resources/application-icon.png"))
  const renamed = resolve(directory, `${appName}.app`)
  await rm(renamed, { recursive: true, force: true })
  await rename(original, renamed)
  await $`codesign --force --deep --sign - ${renamed}`
  bundles.push(renamed)
}
console.log(`Packaged: ${bundles.join(", ")}`)
