import { Data, Duration, Effect, Option, Schema } from "effect"
import { ApplicationUpdateAction, type ApplicationUpdateState } from "@magnitudedev/sdk/desktop-host"
import { formatStorageSize } from "@magnitudedev/client-common"
import { isValidVersion } from "@magnitudedev/release"
import { isStandaloneInstallation, updateApplication } from "../server/application"
import { commandEffect } from "./output"
import { containerUpdateNotice } from "@magnitudedev/daemon-management/application-update"
import { CLI_VERSION } from "../version"

export class UpdateCommandFailed extends Data.TaggedError("UpdateCommandFailed")<{
  readonly message: string
}> {}

const failedPhrase = { verify: "could not be verified", install: "failed to install", authorization: "was not authorized to install", startup: "failed to start" } as const

const pinnedVersionOf = (state: ApplicationUpdateState): Option.Option<string> =>
  state.preference._tag === "Known" ? state.preference.pinnedVersion : Option.none()

export type UpdateOwner = "Desktop" | "Headless" | "None"

export interface UpdateActionResult {
  readonly state: ApplicationUpdateState
  readonly owner: UpdateOwner
  readonly restarting?: boolean
}

/**
 * Resolves `edge update [actionOrVersion] [version]`:
 * - `edge update` -> `install` (latest)
 * - `edge update 0.3.23` -> `install` `0.3.23`
 * - `edge update <action> [version]` -> explicit subcommand (`install`, `check`, `status`, `download`, `discard`, `pin`, `unpin`)
 */
export const resolveUpdateArguments = (
  first?: string,
  second?: string,
): Effect.Effect<{ readonly action: ApplicationUpdateAction; readonly targetVersion: Option.Option<string> }, UpdateCommandFailed> => {
  const firstTrimmed = first?.trim()
  const secondTrimmed = second?.trim()
  if (!firstTrimmed) {
    return Effect.succeed({ action: "install", targetVersion: Option.none() })
  }
  const decoded = Schema.decodeUnknownOption(ApplicationUpdateAction)(firstTrimmed)
  if (Option.isSome(decoded)) {
    const action = decoded.value
    const targetVersion = Option.fromNullable(secondTrimmed).pipe(Option.filter(value => value.length > 0))
    if (Option.isSome(targetVersion) && action !== "install" && action !== "pin") {
      return Effect.fail(new UpdateCommandFailed({ message: `\`edge update ${action}\` does not accept a version argument.` }))
    }
    if (Option.isSome(targetVersion) && !isValidVersion(targetVersion.value)) {
      return Effect.fail(new UpdateCommandFailed({ message: `Invalid version: ${targetVersion.value}` }))
    }
    return Effect.succeed({ action, targetVersion })
  }
  if (isValidVersion(firstTrimmed)) {
    if (secondTrimmed) {
      return Effect.fail(new UpdateCommandFailed({ message: "`edge update <version>` accepts only one version argument." }))
    }
    return Effect.succeed({ action: "install", targetVersion: Option.some(firstTrimmed) })
  }
  return Effect.fail(new UpdateCommandFailed({
    message: `Unknown update action or version: ${firstTrimmed}. Run \`edge update --help\` for usage.`,
  }))
}

export const renderApplicationUpdate = (
  state: ApplicationUpdateState,
  owner: UpdateOwner = "Desktop",
  _standalone = false,
  runningVersion = CLI_VERSION,
): string => {
  const pinned = pinnedVersionOf(state)
  // A running check supersedes the previous check's offer or failure; only transfers in progress stay visible.
  if (state.check._tag === "Checking" && (state.transfer._tag === "Idle" || state.transfer._tag === "Failed" || state.transfer._tag === "Available" || state.transfer._tag === "ImageAvailable")) {
    return "Checking for updates.\n"
  }
  const pinnedHeader = Option.match(pinned, {
    onNone: () => "",
    onSome: version => version !== runningVersion
      ? `Pinned to Edge ${version} (currently running ${runningVersion}).\nSwitch: edge update ${version}\nUnpin: edge update unpin\n`
      : `Pinned to Edge ${version}.\n`,
  })
  switch (state.transfer._tag) {
    case "Unavailable": case "Failed": return `${state.transfer.message}\n`
    case "Available": {
      if (Option.isSome(pinned)) {
        const offer = `Edge ${state.transfer.version} is available (${formatStorageSize(state.transfer.bytes)}).`
        return `${pinnedHeader}${offer}\nUnpin to resume updates: edge update unpin\n`
      }
      const offer = `Edge ${state.transfer.version} is available (${formatStorageSize(state.transfer.bytes)})`
      return Option.match(state.transfer.failed, {
        onNone: () => `${offer}.\nUpdate: edge update\n`,
        onSome: failed => `${offer}, but it ${failedPhrase[failed]} on this machine, so it is not downloaded automatically.\n`
          + "A newer release replaces it when one is published. To try it again anyway: edge update\n",
      })
    }
    case "Downloading": return `Downloading Edge ${state.transfer.version}: ${formatStorageSize(state.transfer.completed)} of ${formatStorageSize(state.transfer.total)}.\nCheck progress: edge update status\n`
    case "Staging": return `Preparing Edge ${state.transfer.version}.\nCheck progress: edge update status\n`
    case "InstallationFailed": return `${state.transfer.message}\nRetry update: edge update\nDiscard download: edge update discard\n`
    case "Ready": return `Edge ${state.transfer.version} is ready to install.\n${owner === "Headless"
      ? "`edge serve` installs it once it is idle."
      : owner === "None" ? "Install: edge update" : "Install and restart: edge update"}\n`
    case "ImageAvailable": return `${containerUpdateNotice(state.transfer.version, state.transfer.image)}\n`
    case "Cancelling": return "Cancelling the automatic update download.\nCheck progress: edge update status\n"
    case "Closed": return "Edge is quitting.\n"
    case "Idle": {
      if (Option.isSome(pinned)) {
        if (state.check._tag === "Failed") return `${pinnedHeader}${state.check.message}\n`
        if (pinned.value !== runningVersion) return pinnedHeader
        return `${pinnedHeader}Unpin to resume updates: edge update unpin\n`
      }
      return state.check._tag === "Succeeded" ? "Edge is up to date.\n"
        : state.check._tag === "Checking" ? "Checking for updates.\n"
        : state.check._tag === "Failed" ? `${state.check.message}\n` : "No update check has completed.\nCheck now: edge update check\n"
    }
  }
}

/** The reply to an install request a running `edge serve` accepts: it installs the update at its next idle point, once the download is verified. */
export const renderIdleInstallation = (state: ApplicationUpdateState, standalone = false): string => state.transfer._tag === "Ready"
  ? `Edge ${state.transfer.version} will be installed once \`edge serve\` is idle; it restarts into the new version.\nCheck progress: edge update status\n`
  : state.transfer._tag === "Downloading" || state.transfer._tag === "Staging"
  ? `Edge ${state.transfer.version} is downloading. Once it is verified, \`edge serve\` installs it when idle and restarts into the new version.\nCheck progress: edge update status\n`
  : renderApplicationUpdate(state, "Headless", standalone)

/** Polls the update status until a check started by `update check` finishes, so its result is what is printed. */
export const awaitUpdateCheck = <A extends { readonly state: ApplicationUpdateState }, E, R>(
  started: A,
  status: Effect.Effect<A, E, R>,
  pollInterval: Duration.DurationInput = "250 millis",
) =>
  started.state.check._tag !== "Checking" ? Effect.succeed(started) : status.pipe(Effect.delay(pollInterval),
    Effect.repeat({ until: result => result.state.check._tag !== "Checking" }),
    Effect.timeout("2 minutes"), Effect.catchTag("TimeoutException", () => Effect.succeed(started)))

const isTransferInProgress = (state: ApplicationUpdateState) =>
  state.transfer._tag === "Downloading" || state.transfer._tag === "Staging"

/** Polls Desktop status while an update download or staging is in progress. */
export const awaitUpdateTransfer = <E, R>(
  started: UpdateActionResult,
  status: Effect.Effect<UpdateActionResult, E, R>,
  pollInterval: Duration.DurationInput = "500 millis",
) =>
  started.owner !== "Desktop" || !isTransferInProgress(started.state)
    ? Effect.succeed(started)
    : status.pipe(
        Effect.delay(pollInterval),
        Effect.repeat({ until: result => result.owner !== "Desktop" || !isTransferInProgress(result.state) }),
        Effect.timeout("30 minutes"),
        Effect.catchTag("TimeoutException", () => Effect.succeed(started)),
      )

/** Returns the failure message when an update action finishes in a failed check or transfer state. */
export const updateFailureMessage = (
  action: ApplicationUpdateAction,
  state: ApplicationUpdateState,
  owner: UpdateOwner = "Desktop",
  standalone = false,
  installed = false,
): Option.Option<string> => {
  if (action === "check" && state.check._tag === "Failed") {
    return Option.some(state.check.message)
  }
  if (action === "install" && state.transfer._tag === "Idle" && state.check._tag === "Failed") {
    return Option.some(state.check.message)
  }
  if (action === "check" || action === "download" || action === "install") {
    if (state.transfer._tag === "Failed") {
      return Option.some(state.transfer.message)
    }
    if (action === "install" && state.transfer._tag === "InstallationFailed" && !installed) {
      return Option.some(renderApplicationUpdate(state, owner, standalone).trimEnd())
    }
  }
  return Option.none()
}

const isDesktopRestarting = (result: UpdateActionResult) =>
  result.owner === "Desktop" && (result.restarting ?? result.state.transfer._tag === "Ready")

const isNoneInstalled = (result: UpdateActionResult) =>
  result.owner === "None"
  && result.state.transfer._tag === "Idle"
  && result.state.check._tag !== "Succeeded"
  && result.state.check._tag !== "Failed"

/**
 * Orchestrates `edge update` / `edge update install` across all owners:
 * - When Desktop is running, checks and downloads first if needed (without holding an IPC request
 *   open across slow network transfers), then triggers Desktop to restart into the verified update.
 * - When stopped (`None`) or running `edge serve` (`Headless`), delegates directly to the
 *   owner's `install` action.
 */
const runInstallAction = (
  targetVersion: Option.Option<string>,
  runAction: (action: ApplicationUpdateAction, targetVersion?: Option.Option<string>) => Effect.Effect<UpdateActionResult, unknown>,
  pollInterval: Duration.DurationInput,
): Effect.Effect<UpdateActionResult & { readonly installed: boolean }, unknown> => Effect.gen(function* () {
  const pollStatus = Effect.suspend(() => runAction("status"))
  const finishInstall = (
    result: UpdateActionResult,
    target: Option.Option<string>,
  ): Effect.Effect<UpdateActionResult & { readonly installed: boolean }, unknown> => Effect.gen(function* () {
    if (result.owner !== "Desktop") {
      return { ...result, installed: isNoneInstalled(result) }
    }
    if (isTransferInProgress(result.state)) {
      const settled = yield* awaitUpdateTransfer(result, pollStatus, pollInterval)
      if (settled.owner === "Desktop" && settled.state.transfer._tag === "Ready") {
        const installed = yield* runAction("install", target)
        return { ...installed, installed: isDesktopRestarting(installed) }
      }
      return { ...settled, installed: false }
    }
    if (result.restarting === false && result.state.transfer._tag === "Ready") {
      // A superseding or explicit download can finish staging before Desktop reads its reply state;
      // Desktop did not schedule a restart on that call, so trigger the restart now.
      const installed = yield* runAction("install", target)
      return { ...installed, installed: isDesktopRestarting(installed) }
    }
    return { ...result, installed: isDesktopRestarting(result) }
  })
  if (Option.isSome(targetVersion)) {
    return yield* finishInstall(yield* runAction("install", targetVersion), targetVersion)
  }
  const current = yield* runAction("status")
  if (current.owner !== "Desktop") {
    const result = yield* runAction("install", Option.none())
    return { ...result, installed: isNoneInstalled(result) }
  }
  const { transfer } = current.state
  if (
    transfer._tag === "Ready"
    || transfer._tag === "InstallationFailed"
    || transfer._tag === "Unavailable"
    || transfer._tag === "Closed"
    || Option.isSome(pinnedVersionOf(current.state))
  ) {
    return yield* finishInstall(yield* runAction("install", Option.none()), Option.none())
  }
  if (transfer._tag === "ImageAvailable" || transfer._tag === "Cancelling") {
    return { ...current, installed: false }
  }
  let active = current
  if (active.state.transfer._tag === "Idle" || active.state.transfer._tag === "Failed") {
    const startedCheck = yield* runAction("check")
    active = yield* awaitUpdateCheck(startedCheck, pollStatus, pollInterval)
    if (active.owner !== "Desktop") return { ...active, installed: false }
    if (active.state.check._tag === "Failed" && active.state.transfer._tag === "Idle") return { ...active, installed: false }
    if (active.state.transfer._tag === "Idle" || active.state.transfer._tag === "ImageAvailable" || active.state.transfer._tag === "Unavailable") {
      return { ...active, installed: false }
    }
  }
  if (active.state.transfer._tag === "Available") {
    active = yield* runAction("download")
  }
  if (active.owner === "Desktop" && isTransferInProgress(active.state)) {
    active = yield* awaitUpdateTransfer(active, pollStatus, pollInterval)
  }
  if (active.owner === "Desktop" && (active.state.transfer._tag === "Ready" || active.state.transfer._tag === "InstallationFailed")) {
    return yield* finishInstall(yield* runAction("install", Option.none()), Option.none())
  }
  return { ...active, installed: false }
})

export const updateCommand = (
  input?: string,
  dependencies: {
    readonly isStandalone: Effect.Effect<boolean>
    readonly runAction: (action: ApplicationUpdateAction, targetVersion?: Option.Option<string>) => Effect.Effect<UpdateActionResult, unknown>
    readonly runningVersion?: string
    readonly pollInterval?: Duration.DurationInput
  } = {
    isStandalone: isStandaloneInstallation,
    runAction: updateApplication,
  },
  versionInput?: string,
) => commandEffect({
  effect: resolveUpdateArguments(input, versionInput).pipe(Effect.flatMap(({ action, targetVersion }) => {
    const pollInterval = dependencies.pollInterval ?? "250 millis"
    const run = action === "install"
      ? runInstallAction(targetVersion, dependencies.runAction, pollInterval)
      : dependencies.runAction(action, targetVersion).pipe(
          Effect.flatMap(result => action === "check" ? awaitUpdateCheck(result, Effect.suspend(() => dependencies.runAction("status")), pollInterval) : Effect.succeed(result)),
          Effect.map(result => ({ ...result, installed: false })),
        )
    return Effect.all({
      standalone: dependencies.isStandalone,
      result: run,
    }).pipe(Effect.flatMap(({ standalone, result }) => Option.match(
      updateFailureMessage(action, result.state, result.owner, standalone, result.installed),
      {
        onNone: () => Effect.succeed({ action, targetVersion, standalone, ...result }),
        onSome: (message) => Effect.fail(new UpdateCommandFailed({ message })),
      },
    )))
  })),
  render: ({ action, targetVersion, standalone, state, owner, installed }) => {
    const runningVersion = dependencies.runningVersion ?? CLI_VERSION
    if (action === "pin") {
      const pinned = Option.getOrElse(pinnedVersionOf(state), () => Option.getOrElse(targetVersion, () => runningVersion))
      return `Pinned to Edge ${pinned}. Automatic updates are paused.\nUnpin: edge update unpin\n`
    }
    if (action === "unpin") {
      return "Unpinned Edge. Updates will follow the release channel again.\n"
    }
    if (action === "install") {
      if (Option.isSome(targetVersion) && targetVersion.value === runningVersion) {
        return `Edge ${runningVersion} is already installed and pinned. Automatic updates are paused.\nUnpin: edge update unpin\n`
      }
      if (state.transfer._tag === "Idle" && state.check._tag === "Succeeded") {
        return "Edge is up to date.\n"
      }
      if (state.transfer._tag === "ImageAvailable") {
        return `${containerUpdateNotice(state.transfer.version, state.transfer.image)}\n`
      }
      if (owner === "None") {
        if (!installed) return renderApplicationUpdate(state, owner, standalone, runningVersion)
        return Option.isSome(targetVersion)
          ? `Edge ${targetVersion.value} was installed and pinned.\n`
          : "The Edge update was installed.\n"
      }
      if (owner === "Headless") return renderIdleInstallation(state, standalone)
      if (state.transfer._tag === "Downloading" || state.transfer._tag === "Staging") {
        return Option.isSome(targetVersion)
          ? `Downloading Edge ${state.transfer.version} and pinning to it.\nOnce ready, click Restart in the app or run \`edge update\`.\nCheck progress: edge update status\n`
          : `Downloading Edge ${state.transfer.version}.\nOnce ready, click Restart in the app or run \`edge update\`.\nCheck progress: edge update status\n`
      }
      if (installed) {
        return "Edge is stopping its model and service to install the update and restart.\n"
      }
      return renderApplicationUpdate(state, owner, standalone, runningVersion)
    }
    if (action === "discard") return "The prepared update was discarded.\n"
    return renderApplicationUpdate(state, owner, standalone, runningVersion)
  },
})

export const runUpdate = (input?: string, version?: string) => Effect.runPromise(updateCommand(input, undefined, version))
