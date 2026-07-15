import { StreamChat } from "stream-chat";
import { env } from "../config/env";

let _streamClient: StreamChat | null = null;

export function getStreamClient(): StreamChat {
  if (!_streamClient) {
    _streamClient = StreamChat.getInstance(env.STREAM_API_KEY, env.STREAM_SECRET_KEY);
  }
  return _streamClient;
}

export function generateToken(userId: string): string {
  return getStreamClient().createToken(userId);
}

export async function upsertStreamUser(userId: string, name: string, image?: string) {
  return getStreamClient().upsertUser({ id: userId, name, image });
}

export async function queryStreamUsers(params: {
  userIds?: string[];
  limit?: number;
  offset?: number;
  excludeRoles?: string[];
}) {
  const { userIds, limit = 50, offset = 0, excludeRoles = ["admin"] } = params;

  const filters: Record<string, unknown> = {};
  if (userIds) filters.id = { $in: userIds };
  if (excludeRoles.length) filters.role = { $nin: excludeRoles };

  return getStreamClient().queryUsers(
    filters as any,
    { last_active: -1 },
    { limit, offset },
  );
}

export async function createStreamChannel(
  type: string,
  channelId: string,
  members: string[],
  extraData?: Record<string, unknown>,
) {
  const channel = getStreamClient().channel(type, channelId, {
    members,
    ...extraData,
  });
  await channel.create();
  return channel;
}
