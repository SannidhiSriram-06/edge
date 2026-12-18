import { Option, Schema } from "effect"
import { Result, useAtomValue } from "@effect-atom/atom-react"
import { canonicalLocalModelId, findLocalModelById, RequestedResponseSettings, ServingModelId, type ChatMessage, type InferenceModel, type LocalModelsState, type ProviderModelId } from "@magnitudedev/sdk"
import {
  activeLocalModel,
  chatRequest,
  chatRequestSettings,
  chatStartingSettings,
  reasoningEffortFor,
  type ChatRequestSettings,
  formatLocalModelDisplayName,
  localModelContextLimit,
  localModelProviderModelId,
  localModelServingProfile,
  readyToChat,
  useAgentClient,
  useLocalModels,
} from "@magnitudedev/client-common"
import { stored } from "../../lib/stored"

export const lastModelStore = stored<string | null>("magnitude.chat.last-model", null, value => typeof value === "string" ? value : null)

/**
 * Whether Chat's startup model and settings data is still arriving: before servable models, local
 * model discovery, installed model assessment, or saved per-model defaults have settled. Failures
 * settle immediately so errors never stay behind a skeleton.
 */
export const chatModelsPending = ({
  servable,
  local,
  defaults,
  models,
  settled = false,
}: {
  readonly servable: Result.Result<unknown, unknown>
  readonly local: Result.Result<LocalModelsState, unknown>
  readonly defaults: Result.Result<unknown, unknown>
  readonly models: readonly InferenceModel[]
  readonly settled?: boolean
}): boolean => {
  if (Result.isFailure(servable) || Result.isFailure(defaults)) return false
  if (Result.isInitial(servable) || Result.isInitial(defaults) || Result.isInitial(local)) return true
  if (!Result.isSuccess(local)) return false
  if (local.value.preparation?.discovery?.complete === false) return true
  const installedReady = local.value.models.filter(readyToChat)
  if (installedReady.length === 0) return false
  const installedAssessing = installedReady.some((model) => model.servingState._tag === "Assessing")
  if (installedAssessing && (models.length === 0 || !settled)) return true
  const installedFitting = installedReady.filter((model) => model.servingState._tag === "Assessed").length
  return (
    Result.isSuccess(servable) &&
    servable.waiting &&
    (models.length === 0 || (!settled && models.length < installedFitting))
  )
}

/**
 * The models chats can use: every served model that reads and writes text, with what this computer knows about the
 * ones it runs: their names with quant, the context it serves them at, and the model's own when that is more. A new
 * chat starts on the model loaded here, so its first message doesn't swap that model out, else on the first.
 */
export function useChatModels() {
  const client = useAgentClient()
  const result = useAtomValue(client.Models.ListServableModels({})).result
  const local = useLocalModels()
  const models: readonly InferenceModel[] = Result.isSuccess(result)
    ? result.value.data.filter((model) =>
        model.architecture.input_modalities.includes("text") && model.architecture.output_modalities.includes("text"))
    : []
  const allLocal = Result.isSuccess(local) ? [...local.value.models, ...local.value.hidden] : []
  const resolveModelId = (id: string): string => Result.isSuccess(local)
    ? canonicalLocalModelId(allLocal, id as ProviderModelId)
    : id
  const localFor = (id: string) => Result.isSuccess(local)
    ? Option.getOrUndefined(findLocalModelById(allLocal, id as ProviderModelId))
    : undefined
  const nameOf = (model: InferenceModel) => {
    const found = localFor(model.id)
    return found ? formatLocalModelDisplayName(found) : model.name
  }
  const contextFor = (model: InferenceModel) => {
    const found = localFor(model.id)
    return found
      ? Option.getOrElse(Option.map(localModelServingProfile(found), (profile) => profile.contextLength), () => model.context_length)
      : model.context_length
  }
  /** The model's own context when this computer serves it at less. */
  const contextLimitFor = (model: InferenceModel) => {
    const found = localFor(model.id)
    const limit = found ? Option.getOrUndefined(localModelContextLimit(found))?.contextLength : undefined
    return limit !== undefined && limit > contextFor(model) ? limit : undefined
  }
  const active = Result.isSuccess(local) ? Option.flatMap(activeLocalModel(local.value), ({ model }) => localModelProviderModelId(model)) : Option.none<string>()
  const last = lastModelStore.use()
  const served = (id: string) => models.some((model) => model.id === id)
  // With nothing loaded, offer the model last chatted with: sending loads it.
  const preferred = Option.getOrUndefined(Option.filter(active, served)) ?? (last !== null && served(last) ? last : models[0]?.id)
  return { result, local, models, preferred, resolveModelId, localFor, nameOf, contextFor, contextLimitFor }
}

/**
 * The model and settings a chat's next message asks for: those chosen for it, over its latest response's, over the
 * model's saved defaults.
 */
export function useChatSelection(messages: ReadonlyArray<ChatMessage>, chosen: Partial<ChatRequestSettings>) {
  const client = useAgentClient()
  const chatModels = useChatModels()
  const { models, preferred, resolveModelId } = chatModels
  const savedResult = useAtomValue(client.Chat.ListChatModelDefaults({})).result
  const saved = Result.isSuccess(savedResult) ? savedResult.value : {}
  const transcript = chatRequestSettings(messages)
  const rawModelId = Option.getOrUndefined(chosen.model ?? transcript.model) ?? preferred
  const modelId = rawModelId ? resolveModelId(rawModelId) : undefined
  const model = models.find((m) => m.id === modelId)
  // Each model's settings live in Settings → Chat; a chat chooses its model and thinking level, keeping the level
  // its latest response used until it chooses another.
  const continued = Option.isSome(transcript.model) && resolveModelId(transcript.model.value) === modelId
  const settings: ChatRequestSettings = {
    ...(model ? chatStartingSettings(model, saved) : transcript),
    ...(continued ? { reasoningEffort: transcript.reasoningEffort } : {}),
    ...chosen,
  }
  const effectiveSettings: ChatRequestSettings = {
    ...settings,
    model: modelId ? Option.some(ServingModelId.make(modelId)) : Option.none(),
    reasoningEffort: reasoningEffortFor(model, settings.reasoningEffort),
  }
  const request = chatRequest(effectiveSettings)
  const settingsValid = Schema.is(Schema.typeSchema(RequestedResponseSettings))(effectiveSettings)
  return { ...chatModels, savedResult, saved, modelId, model, settings, effectiveSettings, request, settingsValid }
}
