import { FactCheck as Rpcs } from "@magnitudedev/sdk";
import { Group, QueryClient } from "@magnitudedev/effect-query";
import { mutation, query } from "./bind";

/** Checking an answer against the web with the user's own Exa key, which only the service holds. */
const GetFactCheckStatus = query(Rpcs.status, (client) => client.factCheck.status);
const SetFactCheckKey = mutation(Rpcs.setKey, (client) => client.factCheck.setKey, {
  synchronize: () => QueryClient.invalidate(GetFactCheckStatus.match({})),
});
const CheckAnswerFacts = mutation(Rpcs.check, (client) => client.factCheck.check);

export const FactCheck = Group.make({
  GetFactCheckStatus,
  SetFactCheckKey,
  CheckAnswerFacts,
});
