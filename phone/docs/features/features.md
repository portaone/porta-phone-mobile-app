# Feature docs

Index of the per-feature docs under `docs/features/`. How to author and split these
docs (the file pattern and conventions) is in [`../../AGENTS.md`](../../AGENTS.md)
under "Writing docs".

## Index

| Feature                            | Docs                                            | Status                                           |
|------------------------------------|-------------------------------------------------|--------------------------------------------------|
| App bar picture                    | [Overview](app_bar_picture.md)                  | Active - vector pictures only                    |
| App update / version compatibility | [Overview](app-update.md)                       | Active - iOS soft update pending                 |
| Call                               | [UX](call_ux.md) / [Architecture](call_arch.md) | Active - forked-call ringback open               |
| Call history                       | [Overview](call_history.md)                     | Active - reached by walking back in date slices  |
| Call refusal causes                | [Overview](call_refusal_causes.md)              | Active - the server names the cause in the hangup  |
| Call center                        | [Overview](call_center.md)                      | Active - queues behind a capability and an agent check |
| Conference                         | [Overview](call_conference.md)                  | Active - the room, its legs, and what a call outside it does to it |
| Conversation mute                  | [Overview](conversation_mute.md)                | Active - per capability, expiry derived locally  |
| Feature access / runtime config    | [Overview](feature_access.md)                   | Active - session pin semantics                   |
| Group MMS                          | [Overview](group_mms.md)                        | Active - in the SMS tab, offered per `core.messaging.group_mms` |
| Message attachments                | [Overview](message_attachments.md)              | In progress - chats, SMS and groups, per `attachments` of each kind in `core.messaging` |
| Presence                           | [Overview](presence.md)                         | Active                                           |
| Push delivery check                | [Overview](push-delivery-check.md)              | Active - Android; the test push needs Core with its endpoint |
| Remote logging                     | [Overview](remote_logging.md)                   | Active - switched by WebTrit Core system info    |
| Session tracking                   | [Overview](session_tracking.md)                 | Active - requires core >=0.35.0                  |
| System notifications               | [Overview](system_notifications.md)             | Active - both directions on the polling service  |
| Voicemail                          | [Overview](voicemail.md)                        | Active - save, trash and forward per capability  |
