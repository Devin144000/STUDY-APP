-- ============================================================================
-- StudyBuddy - Complete PostgreSQL Schema
-- Application:  React Native (Expo) social study partner platform
-- Auth:         Clerk (Google, Apple, GitHub SSO)
-- Chat/Video:   Stream Chat + Stream Video
-- ============================================================================
-- Generated from: study-app-expo-master
-- Date:           July 2026
-- ============================================================================

-- ============================================================================
-- 1. ENUM TYPES
-- ============================================================================

CREATE TYPE channel_type_enum AS ENUM (
    'messaging',       -- 1-on-1 direct messaging
    'team',            -- Group study room
    'video'            -- Video call room
);

CREATE TYPE member_role_enum AS ENUM (
    'member',
    'moderator',
    'admin',
    'owner'
);

CREATE TYPE message_type_enum AS ENUM (
    'regular',
    'reply',
    'system',
    'ephemeral',
    'error',
    'deleted'
);

CREATE TYPE invite_status_enum AS ENUM (
    'pending',
    'accepted',
    'rejected'
);

CREATE TYPE attachment_type_enum AS ENUM (
    'image',
    'video',
    'audio',
    'file',
    'link',
    'giphy'
);

CREATE TYPE privacy_setting_enum AS ENUM (
    'public',
    'private',
    'friends_only'
);

-- ============================================================================
-- 2. CORE TABLES
-- ============================================================================

-- 2.1 users
-- Maps to: Stream Chat UserResponse + Clerk user identity
CREATE TABLE users (
    id                          TEXT PRIMARY KEY,                  -- Stream Chat user ID (same as Clerk user ID)
    clerk_id                    TEXT UNIQUE,                       -- Clerk user ID (if different from Stream ID)
    username                    TEXT UNIQUE,
    name                        TEXT NOT NULL DEFAULT 'Guest',
    email                       TEXT,
    image                       TEXT,                              -- Avatar URL
    language                    TEXT DEFAULT 'en',
    role                        TEXT DEFAULT 'user',               -- Stream role: 'user', 'admin', etc.
    online                      BOOLEAN NOT NULL DEFAULT FALSE,
    banned                      BOOLEAN NOT NULL DEFAULT FALSE,
    shadow_banned               BOOLEAN NOT NULL DEFAULT FALSE,
    deactivated_at              TIMESTAMPTZ,
    deleted_at                  TIMESTAMPTZ,
    last_active                 TIMESTAMPTZ,
    privacy_settings            JSONB DEFAULT '{}',                -- PrivacySettings object
    push_notification_settings  JSONB DEFAULT '{}',                -- PushNotificationSettings
    teams                       TEXT[] DEFAULT '{}',
    extra_data                  JSONB DEFAULT '{}',                -- Custom user fields from CustomUserData
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_users_username ON users (username);
CREATE INDEX idx_users_email ON users (email);
CREATE INDEX idx_users_role ON users (role);
CREATE INDEX idx_users_last_active ON users (last_active DESC);
CREATE INDEX idx_users_online ON users (online) WHERE online = TRUE;

-- 2.2 channel_types (reference table for channel configuration)
CREATE TABLE channel_types (
    name                        TEXT PRIMARY KEY,                  -- 'messaging', 'team', 'video'
    description                 TEXT,
    max_members                 INTEGER NOT NULL DEFAULT 2,
    auto_translation_enabled    BOOLEAN NOT NULL DEFAULT FALSE,
    typing_indicators_enabled   BOOLEAN NOT NULL DEFAULT TRUE,
    reactions_enabled           BOOLEAN NOT NULL DEFAULT TRUE,
    replies_enabled             BOOLEAN NOT NULL DEFAULT TRUE,
    quotes_enabled              BOOLEAN NOT NULL DEFAULT TRUE,
    polls_enabled               BOOLEAN NOT NULL DEFAULT TRUE,
    file_uploads_enabled        BOOLEAN NOT NULL DEFAULT TRUE,
    image_uploads_enabled       BOOLEAN NOT NULL DEFAULT TRUE,
    audio_uploads_enabled       BOOLEAN NOT NULL DEFAULT TRUE,
    video_uploads_enabled       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Seed default channel types
INSERT INTO channel_types (name, description, max_members) VALUES
    ('messaging', 'Direct 1-on-1 messaging', 2),
    ('team', 'Group study room', 100),
    ('video', 'Video call room', 16);

-- 2.3 channels
-- Maps to: Stream Chat ChannelResponse
CREATE TABLE channels (
    id                          TEXT NOT NULL,                     -- Channel ID (unique per type)
    type                        channel_type_enum NOT NULL DEFAULT 'messaging',
    cid                         TEXT GENERATED ALWAYS AS (type || ':' || id) STORED UNIQUE,  -- Channel CID
    name                        TEXT,
    image                       TEXT,
    team                        TEXT,                              -- Team/organization scope
    created_by_id               TEXT REFERENCES users(id) ON DELETE SET NULL,
    config_overrides            JSONB DEFAULT '{}',                -- Overrides for channel type config
    frozen                      BOOLEAN NOT NULL DEFAULT FALSE,
    disabled                    BOOLEAN NOT NULL DEFAULT FALSE,
    hidden                      BOOLEAN NOT NULL DEFAULT FALSE,
    blocked                     BOOLEAN NOT NULL DEFAULT FALSE,
    auto_translation_enabled    BOOLEAN NOT NULL DEFAULT FALSE,
    auto_translation_language   TEXT,
    cooldown                    INTEGER DEFAULT 0,                 -- Cooldown between messages (seconds)
    hide_messages_before        TIMESTAMPTZ,
    filter_tags                 TEXT[] DEFAULT '{}',
    member_count                INTEGER NOT NULL DEFAULT 0,
    message_count               INTEGER NOT NULL DEFAULT 0,
    last_message_at             TIMESTAMPTZ,
    truncated_at                TIMESTAMPTZ,
    truncated_by_id             TEXT REFERENCES users(id) ON DELETE SET NULL,
    muted                       BOOLEAN NOT NULL DEFAULT FALSE,
    mute_expires_at             TIMESTAMPTZ,
    extra_data                  JSONB DEFAULT '{}',                -- Custom channel fields from CustomChannelData
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at                  TIMESTAMPTZ,

    PRIMARY KEY (type, id)
);

CREATE INDEX idx_channels_type ON channels (type);
CREATE INDEX idx_channels_created_by ON channels (created_by_id);
CREATE INDEX idx_channels_last_message ON channels (last_message_at DESC);
CREATE INDEX idx_channels_deleted ON channels (deleted_at) WHERE deleted_at IS NULL;

-- 2.4 channel_members
-- Maps to: Stream Chat ChannelMemberResponse
CREATE TABLE channel_members (
    channel_type                channel_type_enum NOT NULL,
    channel_id                  TEXT NOT NULL,
    user_id                     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    role                        member_role_enum NOT NULL DEFAULT 'member',
    channel_role                TEXT,                              -- Additional role label
    invited                     BOOLEAN NOT NULL DEFAULT FALSE,
    invite_accepted_at          TIMESTAMPTZ,
    invite_rejected_at          TIMESTAMPTZ,
    status                      invite_status_enum DEFAULT 'accepted',
    banned                      BOOLEAN NOT NULL DEFAULT FALSE,
    shadow_banned               BOOLEAN NOT NULL DEFAULT FALSE,
    ban_expires                 TIMESTAMPTZ,
    is_moderator                BOOLEAN NOT NULL DEFAULT FALSE,
    notifications_muted         BOOLEAN NOT NULL DEFAULT FALSE,
    archived_at                 TIMESTAMPTZ,
    pinned_at                   TIMESTAMPTZ,
    extra_data                  JSONB DEFAULT '{}',                -- Custom member fields from CustomMemberData
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY (channel_type, channel_id, user_id),
    FOREIGN KEY (channel_type, channel_id) REFERENCES channels(type, id) ON DELETE CASCADE
);

CREATE INDEX idx_channel_members_user ON channel_members (user_id);
CREATE INDEX idx_channel_members_role ON channel_members (channel_type, channel_id, role);

-- 2.5 messages
-- Maps to: Stream Chat MessageResponseBase
CREATE TABLE messages (
    id                          TEXT PRIMARY KEY,                  -- Stream Chat message ID
    channel_type                channel_type_enum NOT NULL,
    channel_id                  TEXT NOT NULL,
    cid                         TEXT NOT NULL,                     -- Denormalized for fast lookup: type:id
    user_id                     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    parent_id                   TEXT REFERENCES messages(id) ON DELETE SET NULL,  -- Thread parent
    quoted_message_id           TEXT REFERENCES messages(id) ON DELETE SET NULL,
    poll_id                     TEXT,                              -- Associated poll
    type                        message_type_enum NOT NULL DEFAULT 'regular',
    text                        TEXT,
    html                        TEXT,
    mml                         TEXT,                              -- Mathematical markup
    command                     TEXT,                              -- Slash command used
    args                        TEXT,                              -- Command arguments
    silent                      BOOLEAN NOT NULL DEFAULT FALSE,
    shadowed                    BOOLEAN NOT NULL DEFAULT FALSE,
    pinned                      BOOLEAN NOT NULL DEFAULT FALSE,
    pinned_at                   TIMESTAMPTZ,
    pinned_by_id                TEXT REFERENCES users(id) ON DELETE SET NULL,
    pin_expires                 TIMESTAMPTZ,
    show_in_channel             BOOLEAN DEFAULT TRUE,              -- For thread replies shown in main channel
    restricted_visibility       TEXT[] DEFAULT '{}',               -- Roles/groups that can see this message
    reply_count                 INTEGER NOT NULL DEFAULT 0,
    deleted_reply_count         INTEGER NOT NULL DEFAULT 0,
    mentioned_user_ids          TEXT[] DEFAULT '{}',               -- IDs of mentioned users
    reaction_counts             JSONB DEFAULT '{}',                -- { "like": 3, "love": 1 }
    reaction_scores             JSONB DEFAULT '{}',                -- { "like": 3, "love": 1 }
    before_message_send_failed  BOOLEAN NOT NULL DEFAULT FALSE,
    status                      TEXT,                              -- 'received', 'sent', 'failed'
    extra_data                  JSONB DEFAULT '{}',                -- Custom message fields from CustomMessageData
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at                  TIMESTAMPTZ,

    FOREIGN KEY (channel_type, channel_id) REFERENCES channels(type, id) ON DELETE CASCADE
);

CREATE INDEX idx_messages_channel ON messages (channel_type, channel_id, created_at DESC);
CREATE INDEX idx_messages_user ON messages (user_id);
CREATE INDEX idx_messages_parent ON messages (parent_id) WHERE parent_id IS NOT NULL;
CREATE INDEX idx_messages_pinned ON messages (pinned) WHERE pinned = TRUE;
CREATE INDEX idx_messages_deleted ON messages (deleted_at) WHERE deleted_at IS NULL;

-- 2.6 message_attachments
-- Maps to: Stream Chat Attachment
CREATE TABLE message_attachments (
    id                          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    message_id                  TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
    type                        attachment_type_enum NOT NULL,
    title                       TEXT,
    description                 TEXT,
    image_url                   TEXT,
    thumb_url                   TEXT,
    file_url                    TEXT,
    file_size                   INTEGER,                          -- Bytes
    mime_type                   TEXT,
    author_name                 TEXT,
    author_link                 TEXT,
    og_scrape_url               TEXT,                              -- Open Graph scraped URL
    text                        TEXT,                              -- For link attachments, the excerpt
    giphy_id                    TEXT,                              -- GIPHY GIF ID
    audio_duration              REAL,                              -- Seconds
    video_duration              REAL,                              -- Seconds
    extra_data                  JSONB DEFAULT '{}',                -- Custom attachment fields
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_attachments_message ON message_attachments (message_id);
CREATE INDEX idx_attachments_type ON message_attachments (type);

-- 2.7 reactions
-- Maps to: Stream Chat ReactionResponse
CREATE TABLE reactions (
    id                          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    message_id                  TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
    user_id                     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    type                        TEXT NOT NULL,                     -- Emoji type: 'like', 'love', 'lol', etc.
    emoji_code                  TEXT,                              -- Custom emoji code
    score                       INTEGER NOT NULL DEFAULT 1,
    extra_data                  JSONB DEFAULT '{}',                -- Custom reaction fields from CustomReactionData
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at                  TIMESTAMPTZ,

    UNIQUE (message_id, user_id, type)  -- One reaction of each type per user per message
);

CREATE INDEX idx_reactions_message ON reactions (message_id);
CREATE INDEX idx_reactions_user ON reactions (user_id);

-- 2.8 thread_participants
-- Tracks which users participated in a thread
CREATE TABLE thread_participants (
    message_id                  TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,  -- Parent message ID
    user_id                     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    last_read_at                TIMESTAMPTZ,
    reply_count                 INTEGER NOT NULL DEFAULT 0,
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY (message_id, user_id)
);

-- 2.9 polls
-- Maps to: Stream Chat PollResponse
CREATE TABLE polls (
    id                          TEXT PRIMARY KEY,                  -- Stream Chat poll ID
    channel_type                channel_type_enum NOT NULL,
    channel_id                  TEXT NOT NULL,
    name                        TEXT NOT NULL,
    description                 TEXT,
    enforce_unique_vote         BOOLEAN NOT NULL DEFAULT TRUE,
    max_votes_allowed           INTEGER NOT NULL DEFAULT 1,
    voting_visibility           TEXT NOT NULL DEFAULT 'public',    -- 'public', 'anonymous'
    allow_user_suggested_options BOOLEAN NOT NULL DEFAULT FALSE,
    status                      TEXT NOT NULL DEFAULT 'active',   -- 'active', 'closed', 'deleted'
    extra_data                  JSONB DEFAULT '{}',                -- Custom poll fields from CustomPollData
    created_by_id               TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    closed_at                   TIMESTAMPTZ,
    deleted_at                  TIMESTAMPTZ,

    FOREIGN KEY (channel_type, channel_id) REFERENCES channels(type, id) ON DELETE CASCADE
);

CREATE INDEX idx_polls_channel ON polls (channel_type, channel_id);

-- 2.10 poll_options
-- Maps to: Stream Chat PollOption
CREATE TABLE poll_options (
    id                          TEXT PRIMARY KEY,                  -- Stream Chat option ID
    poll_id                     TEXT NOT NULL REFERENCES polls(id) ON DELETE CASCADE,
    text                        TEXT NOT NULL,
    vote_count                  INTEGER NOT NULL DEFAULT 0,
    position                    INTEGER NOT NULL DEFAULT 0,
    extra_data                  JSONB DEFAULT '{}',                -- Custom poll option fields
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_poll_options_poll ON poll_options (poll_id);
CREATE INDEX idx_poll_options_position ON poll_options (poll_id, position);

-- 2.11 poll_votes
-- Maps to: Stream Chat PollVote
CREATE TABLE poll_votes (
    id                          TEXT PRIMARY KEY,                  -- Stream Chat vote ID
    poll_id                     TEXT NOT NULL REFERENCES polls(id) ON DELETE CASCADE,
    option_id                   TEXT NOT NULL REFERENCES poll_options(id) ON DELETE CASCADE,
    user_id                     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    is_removed                  BOOLEAN NOT NULL DEFAULT FALSE,
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE (poll_id, option_id, user_id)  -- One vote per user per option
);

CREATE INDEX idx_poll_votes_poll ON poll_votes (poll_id);
CREATE INDEX idx_poll_votes_user ON poll_votes (user_id);
CREATE INDEX idx_poll_votes_option ON poll_votes (option_id);

-- ============================================================================
-- 3. USER-RELATED TABLES
-- ============================================================================

-- 3.1 user_reads (read state tracking per user per channel)
-- Maps to: Stream Chat ReadResponse
CREATE TABLE user_reads (
    user_id                     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    channel_type                channel_type_enum NOT NULL,
    channel_id                  TEXT NOT NULL,
    last_read_at                TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    unread_messages             INTEGER NOT NULL DEFAULT 0,
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY (user_id, channel_type, channel_id),
    FOREIGN KEY (channel_type, channel_id) REFERENCES channels(type, id) ON DELETE CASCADE
);

CREATE INDEX idx_user_reads_channel ON user_reads (channel_type, channel_id);

-- 3.2 user_blocks
-- Tracks blocked users
CREATE TABLE user_blocks (
    user_id                     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    blocked_user_id             TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY (user_id, blocked_user_id),
    CHECK (user_id <> blocked_user_id)
);

CREATE INDEX idx_user_blocks_blocked ON user_blocks (blocked_user_id);

-- 3.3 user_devices (push notification devices)
CREATE TABLE user_devices (
    id                          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id                     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_token                TEXT NOT NULL,
    device_type                 TEXT NOT NULL,                     -- 'apn', 'firebase', 'web'
    platform                    TEXT,                              -- 'ios', 'android', 'web'
    enabled                     BOOLEAN NOT NULL DEFAULT TRUE,
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE (user_id, device_token)
);

CREATE INDEX idx_user_devices_user ON user_devices (user_id);

-- ============================================================================
-- 4. STUDY-SPECIFIC TABLES (application domain)
-- ============================================================================

-- 4.1 study_sessions
-- Tracks user study sessions (referenced in profile stats)
CREATE TABLE study_sessions (
    id                          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id                     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    channel_type                channel_type_enum,
    channel_id                  TEXT,
    duration_minutes            INTEGER NOT NULL DEFAULT 0,
    note                        TEXT,
    started_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    ended_at                    TIMESTAMPTZ,
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    FOREIGN KEY (channel_type, channel_id) REFERENCES channels(type, id) ON DELETE SET NULL
);

CREATE INDEX idx_study_sessions_user ON study_sessions (user_id);
CREATE INDEX idx_study_sessions_date ON study_sessions (user_id, started_at DESC);

-- 4.2 study_partners
-- Tracks study partner relationships (referenced in profile stats)
CREATE TABLE study_partners (
    user_id                     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    partner_id                  TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    channel_type                channel_type_enum NOT NULL,
    channel_id                  TEXT NOT NULL,
    sessions_count              INTEGER NOT NULL DEFAULT 0,
    total_duration_minutes      INTEGER NOT NULL DEFAULT 0,
    last_study_at               TIMESTAMPTZ,
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY (user_id, partner_id),
    CHECK (user_id <> partner_id),
    FOREIGN KEY (channel_type, channel_id) REFERENCES channels(type, id) ON DELETE CASCADE
);

CREATE INDEX idx_study_partners_partner ON study_partners (partner_id);

-- 4.3 study_streaks
-- Tracks daily study streaks for users
CREATE TABLE study_streaks (
    id                          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id                     TEXT NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    current_streak              INTEGER NOT NULL DEFAULT 0,
    longest_streak              INTEGER NOT NULL DEFAULT 0,
    last_study_date             DATE,
    updated_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================================
-- 5. EVENTS & COMMANDS
-- ============================================================================

-- 5.1 events
-- Maps to: Stream Chat Event (command & system events)
CREATE TABLE events (
    id                          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    channel_type                channel_type_enum,
    channel_id                  TEXT,
    user_id                     TEXT REFERENCES users(id) ON DELETE SET NULL,
    type                        TEXT NOT NULL,                     -- 'user.watching.start', 'message.new', etc.
    extra_data                  JSONB DEFAULT '{}',                -- Custom event fields from CustomEventData
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_events_channel ON events (channel_type, channel_id);
CREATE INDEX idx_events_type ON events (type);
CREATE INDEX idx_events_created ON events (created_at DESC);

-- 5.2 commands (slash commands)
-- Maps to: Stream Chat Command
CREATE TABLE commands (
    name                        TEXT PRIMARY KEY,                  -- '/giphy', '/poll', etc.
    description                 TEXT,
    args                         TEXT,
    set                          TEXT,                              -- Command set
    extra_data                  JSONB DEFAULT '{}',                -- Custom command fields from CustomCommandData
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Seed default commands
INSERT INTO commands (name, description) VALUES
    ('giphy', 'Send a GIF from GIPHY'),
    ('poll', 'Create a poll'),
    ('shrug', '¯\\_(ツ)_/¯'),
    ('tableflip', '(╯°□°）╯︵ ┻━┻');

-- ============================================================================
-- 6. AUDIT LOGGING
-- ============================================================================

-- 6.1 audit_log
-- Tracks all significant actions for moderation and debugging
CREATE TABLE audit_log (
    id                          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    actor_id                    TEXT REFERENCES users(id) ON DELETE SET NULL,
    action                      TEXT NOT NULL,                     -- 'user.banned', 'channel.deleted', etc.
    entity_type                 TEXT NOT NULL,                     -- 'user', 'channel', 'message', etc.
    entity_id                   TEXT NOT NULL,
    old_value                   JSONB,
    new_value                   JSONB,
    ip_address                  TEXT,
    user_agent                  TEXT,
    created_at                  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_audit_log_actor ON audit_log (actor_id);
CREATE INDEX idx_audit_log_action ON audit_log (action);
CREATE INDEX idx_audit_log_entity ON audit_log (entity_type, entity_id);
CREATE INDEX idx_audit_log_created ON audit_log (created_at DESC);

-- ============================================================================
-- 7. FUNCTIONS & TRIGGERS
-- ============================================================================

-- Auto-update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_users_updated_at
    BEFORE UPDATE ON users
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_channels_updated_at
    BEFORE UPDATE ON channels
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_channel_members_updated_at
    BEFORE UPDATE ON channel_members
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_messages_updated_at
    BEFORE UPDATE ON messages
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_polls_updated_at
    BEFORE UPDATE ON polls
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_poll_votes_updated_at
    BEFORE UPDATE ON poll_votes
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_user_devices_updated_at
    BEFORE UPDATE ON user_devices
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_study_streaks_updated_at
    BEFORE UPDATE ON study_streaks
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Auto-update member_count on channels when members change
CREATE OR REPLACE FUNCTION update_channel_member_count()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        UPDATE channels
        SET member_count = (
            SELECT COUNT(*) FROM channel_members
            WHERE channel_type = NEW.channel_type AND channel_id = NEW.channel_id
        )
        WHERE type = NEW.channel_type AND id = NEW.channel_id;
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        UPDATE channels
        SET member_count = (
            SELECT COUNT(*) FROM channel_members
            WHERE channel_type = OLD.channel_type AND channel_id = OLD.channel_id
        )
        WHERE type = OLD.channel_type AND id = OLD.channel_id;
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_channel_member_count_insert
    AFTER INSERT ON channel_members
    FOR EACH ROW EXECUTE FUNCTION update_channel_member_count();

CREATE TRIGGER trg_channel_member_count_delete
    AFTER DELETE ON channel_members
    FOR EACH ROW EXECUTE FUNCTION update_channel_member_count();

-- Auto-update message_count on channels when messages change
CREATE OR REPLACE FUNCTION update_channel_message_count()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        UPDATE channels
        SET message_count = (
            SELECT COUNT(*) FROM messages
            WHERE channel_type = NEW.channel_type
              AND channel_id = NEW.channel_id
              AND deleted_at IS NULL
        )
        WHERE type = NEW.channel_type AND id = NEW.channel_id;
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' OR (TG_OP = 'UPDATE' AND OLD.deleted_at IS DISTINCT FROM NEW.deleted_at) THEN
        UPDATE channels
        SET message_count = (
            SELECT COUNT(*) FROM messages
            WHERE channel_type = COALESCE(NEW.channel_type, OLD.channel_type)
              AND channel_id = COALESCE(NEW.channel_id, OLD.channel_id)
              AND deleted_at IS NULL
        )
        WHERE type = COALESCE(NEW.channel_type, OLD.channel_type)
          AND id = COALESCE(NEW.channel_id, OLD.channel_id);
        RETURN COALESCE(NEW, OLD);
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_channel_message_count_insert
    AFTER INSERT ON messages
    FOR EACH ROW EXECUTE FUNCTION update_channel_message_count();

CREATE TRIGGER trg_channel_message_count_update
    AFTER UPDATE OF deleted_at ON messages
    FOR EACH ROW EXECUTE FUNCTION update_channel_message_count();

CREATE TRIGGER trg_channel_message_count_delete
    AFTER DELETE ON messages
    FOR EACH ROW EXECUTE FUNCTION update_channel_message_count();

-- Update last_message_at on channels
CREATE OR REPLACE FUNCTION update_channel_last_message_at()
RETURNS TRIGGER AS $$
BEGIN
    UPDATE channels
    SET last_message_at = NEW.created_at
    WHERE type = NEW.channel_type AND id = NEW.channel_id;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_channel_last_message_at
    AFTER INSERT ON messages
    FOR EACH ROW
    WHEN (NEW.type = 'regular' OR NEW.type = 'reply')
    EXECUTE FUNCTION update_channel_last_message_at();

-- Update reply_count on parent message
CREATE OR REPLACE FUNCTION update_message_reply_count()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' AND NEW.parent_id IS NOT NULL THEN
        UPDATE messages
        SET reply_count = (
            SELECT COUNT(*) FROM messages
            WHERE parent_id = NEW.parent_id AND deleted_at IS NULL
        )
        WHERE id = NEW.parent_id;
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' AND OLD.parent_id IS NOT NULL AND (OLD.deleted_at IS DISTINCT FROM NEW.deleted_at) THEN
        UPDATE messages
        SET reply_count = (
            SELECT COUNT(*) FROM messages
            WHERE parent_id = OLD.parent_id AND deleted_at IS NULL
        ),
        deleted_reply_count = (
            SELECT COUNT(*) FROM messages
            WHERE parent_id = OLD.parent_id AND deleted_at IS NOT NULL
        )
        WHERE id = OLD.parent_id;
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' AND OLD.parent_id IS NOT NULL THEN
        UPDATE messages
        SET reply_count = (
            SELECT COUNT(*) FROM messages
            WHERE parent_id = OLD.parent_id AND deleted_at IS NULL
        ),
        deleted_reply_count = (
            SELECT COUNT(*) FROM messages
            WHERE parent_id = OLD.parent_id AND deleted_at IS NOT NULL
        )
        WHERE id = OLD.parent_id;
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_message_reply_count_insert
    AFTER INSERT ON messages
    FOR EACH ROW
    WHEN (NEW.parent_id IS NOT NULL)
    EXECUTE FUNCTION update_message_reply_count();

CREATE TRIGGER trg_message_reply_count_update
    AFTER UPDATE OF deleted_at ON messages
    FOR EACH ROW
    WHEN (OLD.parent_id IS NOT NULL)
    EXECUTE FUNCTION update_message_reply_count();

CREATE TRIGGER trg_message_reply_count_delete
    AFTER DELETE ON messages
    FOR EACH ROW
    WHEN (OLD.parent_id IS NOT NULL)
    EXECUTE FUNCTION update_message_reply_count();

-- Update poll vote counts
CREATE OR REPLACE FUNCTION update_poll_vote_count()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' AND NOT NEW.is_removed THEN
        UPDATE poll_options
        SET vote_count = (
            SELECT COUNT(*) FROM poll_votes
            WHERE option_id = NEW.option_id AND is_removed = FALSE
        )
        WHERE id = NEW.option_id;
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' AND OLD.is_removed IS DISTINCT FROM NEW.is_removed THEN
        UPDATE poll_options
        SET vote_count = (
            SELECT COUNT(*) FROM poll_votes
            WHERE option_id = NEW.option_id AND is_removed = FALSE
        )
        WHERE id = NEW.option_id;
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' AND NOT OLD.is_removed THEN
        UPDATE poll_options
        SET vote_count = (
            SELECT COUNT(*) FROM poll_votes
            WHERE option_id = OLD.option_id AND is_removed = FALSE
        )
        WHERE id = OLD.option_id;
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_poll_vote_count_insert
    AFTER INSERT ON poll_votes
    FOR EACH ROW
    WHEN (NOT NEW.is_removed)
    EXECUTE FUNCTION update_poll_vote_count();

CREATE TRIGGER trg_poll_vote_count_update
    AFTER UPDATE OF is_removed ON poll_votes
    FOR EACH ROW
    EXECUTE FUNCTION update_poll_vote_count();

CREATE TRIGGER trg_poll_vote_count_delete
    AFTER DELETE ON poll_votes
    FOR EACH ROW
    WHEN (NOT OLD.is_removed)
    EXECUTE FUNCTION update_poll_vote_count();

-- ============================================================================
-- 8. VIEWS (for analytics & common queries)
-- ============================================================================

-- Active channels with their last message preview
CREATE VIEW active_channels_view AS
SELECT
    c.cid,
    c.type,
    c.name,
    c.image,
    c.member_count,
    c.message_count,
    c.last_message_at,
    c.created_at,
    m.text AS last_message_preview,
    u.name AS last_message_author,
    u.id AS last_message_author_id
FROM channels c
LEFT JOIN LATERAL (
    SELECT text, user_id
    FROM messages
    WHERE channel_type = c.type AND channel_id = c.id AND deleted_at IS NULL
    ORDER BY created_at DESC
    LIMIT 1
) m ON TRUE
LEFT JOIN users u ON u.id = m.user_id
WHERE c.deleted_at IS NULL
ORDER BY c.last_message_at DESC NULLS LAST;

-- User online status feed (for explore screen)
CREATE VIEW online_users_view AS
SELECT
    id,
    name,
    username,
    image,
    online,
    last_active,
    language
FROM users
WHERE deleted_at IS NULL AND banned = FALSE
ORDER BY online DESC, last_active DESC;

-- Study stats per user (for profile screen)
CREATE VIEW user_study_stats_view AS
SELECT
    u.id,
    u.name,
    u.username,
    u.image,
    COUNT(DISTINCT ss.id) AS session_count,
    COUNT(DISTINCT sp.partner_id) AS partner_count,
    COALESCE(SUM(ss.duration_minutes), 0) AS total_study_minutes,
    COALESCE(AVG(ss.duration_minutes), 0) AS avg_session_minutes,
    COALESCE(sk.current_streak, 0) AS current_streak,
    COALESCE(sk.longest_streak, 0) AS longest_streak
FROM users u
LEFT JOIN study_sessions ss ON ss.user_id = u.id
LEFT JOIN study_partners sp ON sp.user_id = u.id
LEFT JOIN study_streaks sk ON sk.user_id = u.id
WHERE u.deleted_at IS NULL
GROUP BY u.id, u.name, u.username, u.image, sk.current_streak, sk.longest_streak;

-- Channel member summary view
CREATE VIEW channel_member_summary_view AS
SELECT
    cm.channel_type,
    cm.channel_id,
    c.name AS channel_name,
    COUNT(cm.user_id) AS total_members,
    COUNT(cm.user_id) FILTER (WHERE cm.online = TRUE) AS online_members,
    MAX(cm.last_active) AS last_active_at
FROM channel_members cm
JOIN channels c ON c.type = cm.channel_type AND c.id = cm.channel_id
LEFT JOIN users u ON u.id = cm.user_id
GROUP BY cm.channel_type, cm.channel_id, c.name;

-- ============================================================================
-- 9. ROW-LEVEL SECURITY (optional, for multi-tenant setups)
-- ============================================================================

-- Enable RLS on all tables (uncomment and configure policies as needed)
-- ALTER TABLE users ENABLE ROW LEVEL SECURITY;
-- ALTER TABLE channels ENABLE ROW LEVEL SECURITY;
-- ALTER TABLE channel_members ENABLE ROW LEVEL SECURITY;
-- ALTER TABLE messages ENABLE ROW LEVEL SECURITY;
-- etc.

-- ============================================================================
-- END OF SCHEMA
-- ============================================================================
