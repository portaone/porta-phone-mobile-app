# pjsua_companion

A test tool, not app code: an HTTP server (`bin/server.dart`, port 7788 by default) that drives
the `pjsua` CLI to place, auto-answer, hold and hang up SIP calls, and `PjsuaCompanionClient`
(`lib/src/client.dart`) that `patrol_test/` uses to call it. `tool/scripts/patrol_e2e_run_local_android.sh`
starts the server. Install, Docker, the HTTP API and the client: [README.md](README.md). The host,
port and SIP variables the tests read: [integration_test_variables.md](../../docs/reference/integration_test_variables.md).

- A route changed in `bin/server.dart` changes `lib/src/client.dart` and the README's API section
  in the same change.
- It doubles as a SIP phone for debugging a call by hand, with video in a chosen codec, the SIP
  messages and the call statistics: README, "Calling by hand". Reach for it before installing a
  softphone.
- `pjsua` is built from a pinned pjproject release (`PJPROJECT_REF` in the `Dockerfile`), never
  from `master`: releases 2.16 and 2.17 send VP8 through FFmpeg with a wrong RTP payload
  descriptor, which looks like a black picture on the other side and no error anywhere. Raise the
  version on purpose and check a VP8 video call against a browser after it.
- A video codec is named without its payload type (`VP8`, not `VP8/102`): the number differs
  between builds. It can be changed only before a call, through the console, which is why
  `/call` with `video_codec` dials from the console and not from the command line.
- pjsua buffers its output when it is not a terminal: a line shows up in `/log` seconds late, and
  a redirect to a file looks like a hang. Nothing is lost.
- `vid.avi` and `pattern.avi` exist only in the image; do not commit them (tens of megabytes).
- Known gaps: `/transfer` answers 501; a call placed with `video_codec` and `duration=0` that
  never connects stays until `/close`.

No tests of its own; it is exercised by the `patrol_test/` call tests on a device.
