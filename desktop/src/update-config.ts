import { decodeApplicationUpdateConfiguration } from "@magnitudedev/daemon-management/application-update"

declare const __MAGNITUDE_UPDATE_CONFIGURATION__: unknown
declare const __MAGNITUDE_UPDATE_ACCEPTANCE__: boolean
export const isUpdateAcceptanceBuild = __MAGNITUDE_UPDATE_ACCEPTANCE__

/** Acceptance trust is an explicit build input, never a runtime environment override. */
export const readUpdateConfiguration = decodeApplicationUpdateConfiguration(__MAGNITUDE_UPDATE_CONFIGURATION__)

/** Edge ships without in-app application updates: the update channel is Magnitude's, not this fork's. */
export const edgeForkWithoutInAppUpdates = true
