#import <Flutter/Flutter.h>

NS_ASSUME_NONNULL_BEGIN

/// The call audio engine's gate. The plugin tells it, on the main queue, whether call audio may
/// run now: CallKit's audio session active and a call of ours in CallKit that has not ended, held
/// or not (a cellular call or another app's call does not count). The application implements it
/// to open or shut its media engine; the plugin depends on no media engine.
@protocol WTPAudioEngineGate <NSObject>
/// Open the engine's audio when [available], shut it otherwise. Called only when the answer
/// changes; the changes must reach the engine in the order they were given.
- (void)callkeepSetAudioEngineAvailable:(BOOL)available;
@end

NS_ASSUME_NONNULL_END

@interface WebtritCallkeepPlugin : NSObject<FlutterPlugin>
- (instancetype)initWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar;
- (BOOL)isSetUp;
/// Registers the call audio engine's gate, kept for the life of the process; nil removes it.
/// Register it before the plugins come up, with the engine already shut: the plugin takes the
/// engine for shut and tells the gate only a change, the first with CallKit's first activation
/// of the session for a call of ours.
+ (void)setAudioEngineGate:(nullable id<WTPAudioEngineGate>)gate;
@end
