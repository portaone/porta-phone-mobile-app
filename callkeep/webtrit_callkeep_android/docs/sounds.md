# Sounds: ringtone and ringback

`AudioManager` (`managers/AudioManager.kt`) plays the two sounds a call takes from the app's
Flutter assets: the ringtone of an incoming call (`CallMetadata.ringtonePath`, through
`RingtoneManager`) and the ringback of an outgoing one (`PHostSoundApi.playRingbackSound`, through
`MediaPlayer`). It runs where the call rings: `PhoneConnection` in `:callkeep_core` on the Telecom
path, `StandaloneCallService` in the main process on the standalone one, `SoundApi` in the main
process for the ringback.

## Where the file comes from

`FlutterAssetProvider` (`common/FlutterAssetProvider.kt`) serves an asset straight from the
installed APK: `FlutterAssetProvider.uriFor(context, "assets/ringtones/incoming-call-1.mp3")` is
`content://<application id>.callkeep.assets/assets/ringtones/incoming-call-1.mp3`, and the media
stack opens it through `AssetManager.openFd("flutter_assets/...")`. Nothing is copied, so an
update that replaces a sound under the same file name plays the new one at once.

- The provider is declared in the plugin manifest, `exported="false"`: only the app's processes
  open it. The ringtone plays in a local player of the calling process (`Ringtone: Successfully
  created local player`), so the system never needs to read the URI.
- `:callkeep_core` reads it from the main process, which is running while a call rings: the main
  process reports the call to Telecom and hosts `IncomingCallService` meanwhile.
- `openFd` works only for an asset the APK stores uncompressed. The Android build stores mp3 so,
  and the sounds the app passes are its own bundled mp3 files; a brand ringtone from the
  configurator is accepted only as MP3 and built in as `incoming-call-1.mp3`.

Until this provider the assets were copied into the cache directory under their file name and the
copy was reused as long as it existed, so a brand that changed its ringtone kept the old one on
phones that had rung with it before the update, until the app's cache was cleared. Those copies are
left where they are; the system clears the cache directory when it needs the space.

## Tests

`FlutterAssetProviderTest` (JVM): the URI, the bytes read through it, a stale copy in the cache
directory is not what plays.
