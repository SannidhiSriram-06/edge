import { Effect, Option, Stream } from "effect"
import type { ApplicationHost } from "@magnitudedev/client-common"
import type { ApplicationView } from "@magnitudedev/web/run"
import { QuickAsk, QuickAskFrame } from "@magnitudedev/web/components/quick-ask"

/**
 * The host of the quick ask panel. The main window alone answers Electron's requests and names the model in the tray.
 * The panel follows the system appearance, which Electron has already set to the person's choice, so it stays right
 * while hidden without reading the preference again.
 */
export const quickAskHost = (host: ApplicationHost): ApplicationHost => ({
  ...host,
  appearance: { ...host.appearance, read: Effect.succeed("system") },
  shell: Option.map(host.shell, shell => ({ ...shell, actions: Stream.never, presentModel: () => Effect.void })),
})

export const quickAskView: ApplicationView = {
  boot: () => <QuickAskFrame title="Edge is starting…" />,
  ready: () => <QuickAsk />,
}
