import { studyBuddyTheme } from "@/lib/theme";
import { useUser } from "@clerk/clerk-expo";
import type { UserResource } from "@clerk/types";
import { useEffect, useRef } from "react";
import { Chat, OverlayProvider, useCreateChatClient } from "stream-chat-expo";
import { FullScreenLoader } from "./FullScreenLoader";
import { getStreamToken, syncUserToBackend } from "@/lib/api";

import * as Sentry from "@sentry/react-native";

const STREAM_API_KEY = process.env.EXPO_PUBLIC_STREAM_API_KEY!;

const ChatClient = ({ children, user }: { children: React.ReactNode; user: UserResource }) => {
  const syncedRef = useRef(false);

  useEffect(() => {
    if (!syncedRef.current) {
      syncedRef.current = true;
      syncUserToBackend(
        user.id,
        user.fullName ?? user.username ?? user.emailAddresses[0].emailAddress.split("@")[0],
        user.imageUrl,
      ).catch((error) => {
        console.error("Failed to sync user to Stream", error);
      });
    }
  }, [user]);

  const tokenProvider = async () => {
    try {
      return await getStreamToken(user.id);
    } catch (error) {
      Sentry.logger.error("Failed to get Stream chat token", {
        userId: user.id,
        message: error instanceof Error ? error.message : String(error),
      });
      Sentry.captureException(error, { extra: { userId: user.id, hook: "tokenProvider" } });
    }
  };

  const chatClient = useCreateChatClient({
    apiKey: STREAM_API_KEY,
    userData: {
      id: user.id,
      name: user.fullName ?? user.username ?? user.emailAddresses[0].emailAddress.split("@")[0],
      image: user.imageUrl,
    },
    tokenOrProvider: tokenProvider,
  });

  if (!chatClient) return <FullScreenLoader message="Loading chat..." />;

  return (
    <OverlayProvider value={{ style: studyBuddyTheme }}>
      <Chat client={chatClient} style={studyBuddyTheme}>
        {children}
      </Chat>
    </OverlayProvider>
  );
};

const ChatWrapper = ({ children }: { children: React.ReactNode }) => {
  const { user, isLoaded } = useUser();

  if (!isLoaded) return <FullScreenLoader message="Loading chat..." />;

  // not signed in — render children directly (auth screens)
  if (!user) return <>{children}</>;

  return <ChatClient user={user}>{children}</ChatClient>;
};
export default ChatWrapper;

// TODO: ADD sentry logs link in the video
