# pjsua_companion

HTTP server that wraps the `pjsua` CLI tool to automate SIP calls during integration tests.
Integration tests use `PjsuaCompanionClient` (Dart HTTP client) to drive the server.

It is also a SIP phone to debug with: one that registers as any account, calls or answers, sends
audio and video in the codec you name, and shows its SIP messages and call statistics. See
[Calling by hand](#calling-by-hand).

## Prerequisites

### Native install

Install `pjsua` on the machine that will run the server:

```bash
# macOS
brew install pjproject

# Ubuntu / Debian
sudo apt-get install pjsip-apps
```

Verify the binary is on `PATH`:

```bash
pjsua --version
```

> **Note:** The native `pjsua` binary installed via package managers is built without video support.
> Use the Docker image (see below) if you need `play_video` functionality.

### Docker

A multi-stage `Dockerfile` is provided that compiles `pjsua` from source with full video support
(FFmpeg + SDL) and bundles it together with the Dart server:

```bash
# Build the image from phone/
docker build -t pjsua-companion packages/pjsua_companion/

# Run — exposes the server on port 7788
docker run --rm -p 7788:7788 pjsua-companion

# Custom port
docker run --rm -p 9000:7788 pjsua-companion
```

The image uses `SDL_VIDEODRIVER=offscreen` so video rendering works without a display.

What the image is built from is chosen with build arguments:

| Build argument  | Default  | Description |
|-----------------|----------|-------------|
| `PJPROJECT_REF` | `2.18`   | Tag or branch of [pjproject](https://github.com/pjsip/pjproject) to build `pjsua` from. A release, not `master`, so two builds of the image behave the same. |
| `VP8_CODEC`     | `libvpx` | What encodes and decodes VP8 and VP9: `libvpx` (PJSIP's own codec) or `ffmpeg`. H.264 and H.263 come from FFmpeg either way. |

```bash
# VP8 and VP9 through FFmpeg, on another pjproject release
docker build --build-arg VP8_CODEC=ffmpeg --build-arg PJPROJECT_REF=2.17 \
  -t pjsua-companion:ffmpeg packages/pjsua_companion/
```

Keep `libvpx` unless the FFmpeg codec itself is what you test: in pjproject 2.16 and 2.17 VP8
through FFmpeg goes out with a wrong RTP payload descriptor, so a browser receives the packets
and decodes no frame. It is fixed in 2.18.

## Starting the server

From `phone/`:

```bash
dart run packages/pjsua_companion/bin/server.dart [port]
```

Default port is **7788**. Override via the first positional argument:

```bash
dart run packages/pjsua_companion/bin/server.dart 9000
```

The `patrol_e2e_run_local_android.sh` script starts the server automatically in the background before running tests.

## HTTP API

All endpoints use `GET`. Responses are plain text. A `200` status means success; any other status carries an error message in the body.

### `GET /health`

Liveness check. Returns `ok`.

---

### `GET /call`

Spawn a `pjsua` process that registers and immediately places an outgoing call.

| Query param   | Required | Description |
|---------------|----------|-------------|
| `sip_server`  | yes | SIP registrar / proxy host |
| `sip_username`| yes | SIP account username |
| `sip_password`| yes | SIP account password |
| `calle`       | yes | Callee username (target URI becomes `sip:<calle>@<sip_server>`) |
| `duration`    | no  | Max call duration in seconds (default `60`) |
| `play_music`  | no  | `true` — stream the bundled `flying_bird.wav` audio file to the remote party |
| `play_video`  | no  | `true` — make it a video call and stream a bundled video file (requires video-capable `pjsua`; use Docker) |
| `video_file`  | no  | Which file `play_video` streams: `clip` (default) or `pattern`, see [Bundled media files](#bundled-media-files) |
| `video_codec` | no  | `h264`, `vp8`, `vp9` or `h263`: the only video codec left enabled. Makes it a video call by itself; without `play_video` pjsua sends colour bars. Default: all of them, and the other side chooses |
| `log_level`   | no  | pjsua log level, `0` to `6` (default `1`). From `4` the SIP messages with their SDP are in `/log` |

Returns the PID of the spawned process. The process exits automatically after `duration` seconds or when the call ends.
With `duration=0` there is no limit: the call lasts until `/hangup`, and a call that never connects leaves the
process running until `/close`.

```
GET /call?sip_server=sip.example.com&sip_username=alice&sip_password=secret&calle=bob&duration=30
→ 42137

# With audio and video playback
GET /call?sip_server=sip.example.com&sip_username=alice&sip_password=secret&calle=bob&play_music=true&play_video=true
→ 42138
```

---

### `GET /register_autoanswer`

Spawn a `pjsua` process that registers and auto-answers any incoming call (`--auto-answer=200`).

| Query param   | Required | Description |
|---------------|----------|-------------|
| `sip_server`  | yes | SIP registrar / proxy host |
| `sip_username`| yes | SIP account username |
| `sip_password`| yes | SIP account password |
| `duration`    | no  | Max lifetime in seconds (default `60`); `0` keeps it registered until `/close` |
| `play_music`  | no  | `true` — stream the bundled `flying_bird.wav` audio file to the caller |
| `play_video`  | no  | `true` — answer with video and stream a bundled video file to the caller (requires video-capable `pjsua`; use Docker) |
| `video_file`, `video_codec`, `log_level` | no | As for `/call`. `video_codec` decides what a video call is answered with |

Returns the PID. Audio is looped back by default (`--auto-loop`, `--null-audio`); enabling `play_music` replaces loopback with the WAV file.

---

### `GET /hold?pid=<pid>`

Send a hold command to the active call in process `<pid>`.

---

### `GET /unhold?pid=<pid>`

Resume a held call in process `<pid>`.

---

### `GET /hangup?pid=<pid>`

Hang up the active call in process `<pid>` (sends `h` to `pjsua` stdin).

---

### `GET /command?pid=<pid>&cmd=<text>`

Type `<text>` into the console of process `<pid>`, for what has no endpoint of its own. The
commands are those of the `pjsua` menu; the ones worth knowing:

| `cmd` | Does |
|-------|------|
| `dq` | Print the statistics of the call: codec, packets and bytes each way, loss, jitter |
| `vid codec list` | Print the video codecs and their priority (`0` = disabled) |
| `vid dev list` | Print the video devices; the bundled files are the `AVI` ones |
| `vid call cap 1 <id>` | Send the video of device `<id>` in the call, e.g. the other bundled file |
| `vid call tx off 1`, `vid call tx on 1` | Stop and start sending video |

pjsua prints its answer to its output, so read it with `/log` a few seconds later.

---

### `GET /log?pid=<pid>`

The last lines process `<pid>` printed (`lines=<n>`, default `200`), without the menu that the
console repeats. Kept for the 20 most recent processes, also after they exit, so it can say how a
call ended. With the default `log_level=1` it holds little; start the session with `log_level=4`
to see the SIP messages.

---

### `GET /close?pid=<pid>`

Gracefully quit the `pjsua` process `<pid>` (sends `q`, waits 5 s, then kills it).

## Bundled media files

The media that the `play_music` and `play_video` options send is under `bin/media/`:

| File | Format | Used by |
|------|--------|---------|
| `flying_bird.wav` | PCM WAV | `play_music=true` — passed to pjsua via `--play-file` + `--auto-play` |
| `vid.avi` | Uncompressed AVI, 720x480, 15 fps | `play_video=true` (`video_file=clip`): a short clip that loops. Made from `vid.mp4` |
| `pattern.avi` | Uncompressed AVI, 720x480, 15 fps | `play_video=true&video_file=pattern`: a test pattern with a frame counter and a clock, on which a frozen or skipped frame shows |

pjsua reads only uncompressed AVI (`--play-avi` + `--auto-play-avi`), tens of megabytes for a few
seconds, so the two `.avi` files are not in the repository: the Docker build makes them with
FFmpeg. Outside Docker `play_video` answers with an error that names the missing files.

The paths are resolved relative to the `bin/` directory at runtime (`Platform.script`), so they work
whether the server is launched with `dart run` or inside Docker.

## Calling by hand

Everything is a `GET`, so `curl` is enough. Start the image, then:

```bash
C=http://localhost:7788
SIP='sip_server=sip.example.com&sip_username=bob&sip_password=secret'

# Be bob and answer every call, with video in VP8, until closed. Prints the pid.
PID=$(curl -s "$C/register_autoanswer?$SIP&duration=0&play_video=true&video_codec=vp8&log_level=4")

# Or be bob and call alice with video in H.264, sending the test pattern.
PID=$(curl -s "$C/call?$SIP&calle=alice&duration=0&play_video=true&video_file=pattern&video_codec=h264&log_level=4")

# What happened: the SIP messages, the SDP, the state of the call.
curl -s "$C/log?pid=$PID"

# Is media flowing: ask for the statistics, then read them.
curl -s "$C/command?pid=$PID&cmd=dq"; sleep 3; curl -s "$C/log?pid=$PID&lines=40"

# Hold, resume, hang up; then stop the process and its registration.
curl -s "$C/hold?pid=$PID"; curl -s "$C/unhold?pid=$PID"; curl -s "$C/hangup?pid=$PID"
curl -s "$C/close?pid=$PID"
```

- **Where to call:** `calle` is the user part, the call goes to `sip:<calle>@<sip_server>`. An
  extension, a full number or an account id all work if the server routes them.
- **Audio:** the remote party hears its own voice back (`--auto-loop`), or the bundled music with
  `play_music=true`.
- **Video:** `play_video=true` or a `video_codec`. Without a codec named, pjsua offers all it has
  and, when it answers, takes the first codec of the caller's list.
- **Several phones at once:** each request starts a process of its own, so two accounts are two
  `register_autoanswer` calls and two pids.
- **Reaching the SIP server:** pjsua registers over UDP from inside the container and keeps its
  NAT binding alive, so with a SIP server that handles clients behind NAT no port has to be
  published for SIP or RTP.

For a person at a terminal the console of `pjsua` itself is quicker than the API: `m` and an
address to call, `a` to answer, `h` to hang up, the `vid ...` commands above, `q` to quit.

```bash
docker run --rm -it pjsua-companion pjsua \
  --id=sip:bob@sip.example.com --registrar=sip:sip.example.com \
  --realm='*' --username=bob --password=secret \
  --null-audio --video --play-avi=/app/bin/media/pattern.avi --auto-play-avi
```

## Dart client

`PjsuaCompanionClient` mirrors the HTTP API:

```dart
import 'package:pjsua_companion/pjsua_companion.dart';

final companion = PjsuaCompanionClient(host: 'localhost', port: 7788);

// Outgoing call — returns pid
final pid = await companion.call(
  'bob',
  sipServer: 'sip.example.com',
  sipUsername: 'alice',
  sipPassword: 'secret',
  callDuration: Duration(seconds: 30),
);

// Auto-answer incoming calls
final pid = await companion.registerAutoanswer(
  sipServer: 'sip.example.com',
  sipUsername: 'bob',
  sipPassword: 'secret',
);

// A video call in one codec, kept until closed, with the SIP messages in the log
final pid = await companion.call(
  'bob',
  sipServer: 'sip.example.com',
  sipUsername: 'alice',
  sipPassword: 'secret',
  callDuration: Duration.zero,
  playVideo: true,
  videoCodec: 'vp8',
  logLevel: 4,
);
await companion.command(pid, 'dq');
print(await companion.log(pid));

// Call control
await companion.hold(pid);
await companion.unhold(pid);
await companion.hangup(pid);
await companion.close(pid);
```

## Process lifecycle

Each spawned `pjsua` process is tracked by PID. The server applies three automatic monitors:

- **Exit monitor** — removes the PID from the registry when the process exits naturally.
- **Stale monitor** — forcibly closes the process after `duration + 10` seconds; not started with `duration=0`.
- **State ticker** — sends an empty newline to `pjsua` stdin every second to keep the interactive session alive.

For outgoing calls, an additional stdout consumer watches for `You have 0 active call` and shuts the process down as soon as the call ends.
