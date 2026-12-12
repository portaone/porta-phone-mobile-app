#import <Flutter/Flutter.h>

NS_ASSUME_NONNULL_BEGIN

/// The call audio engine's gate, owned by callkeep: told synchronously, on the provider's queue,
/// whether call audio may run now - CallKit's audio session active and a call in CallKit that has
/// not ended, held or not. The app registers an adapter that opens or shuts the engine.
@protocol WTPAudioEngineGate <NSObject>
- (void)callkeepSetAudioEngineAvailable:(BOOL)available reason:(NSString *)reason;
@end

NS_ASSUME_NONNULL_END

@interface WebtritCallkeepPlugin : NSObject<FlutterPlugin>
- (instancetype)initWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar;
- (BOOL)isSetUp;
+ (void)setAudioEngineGate:(nullable id<WTPAudioEngineGate>)gate;
@end
