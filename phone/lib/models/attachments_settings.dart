import 'package:equatable/equatable.dart';

/// What this device chose about the files of the messages it receives: how
/// large a file is fetched ahead on each kind of network, and how long and
/// how much the cache of those files keeps. Set by the user in the app, not
/// by the server; the defaults are built in.
class AttachmentsSettings extends Equatable {
  const AttachmentsSettings({
    this.wifiLimitMb = defaultWifiLimitMb,
    this.mobileLimitMb = defaultMobileLimitMb,
    this.keepDays = defaultKeepDays,
    this.cacheLimitMb = defaultCacheLimitMb,
  });

  /// A megabyte as the app shows sizes everywhere else (`formatBytes`).
  static const megabyte = 1024 * 1024;

  static const defaultWifiLimitMb = 25;
  static const defaultMobileLimitMb = 5;

  /// A month: long enough that the files of a conversation still read come
  /// from the device, short enough that old ones do not lie there for good.
  static const defaultKeepDays = 30;

  /// The size the cache is brought under by removing what was used longest
  /// ago: what guards the phone's space.
  static const defaultCacheLimitMb = 2048;

  /// The limits a user chooses from for fetching ahead, 0 being off.
  static const downloadLimitStepsMb = [0, 1, 5, 10, 25, 50, 100];

  /// The periods a file not used is kept for: a week, a month, 3 months, 6
  /// months, a year.
  static const keepDaysSteps = [7, 30, 90, 180, 365];

  /// The limits of the cache's size, 0 being none.
  static const cacheLimitStepsMb = [1024, 2048, 5120, 10240, 0];

  /// The largest file fetched ahead on Wi-Fi (and on a wired network), in
  /// megabytes; 0 fetches nothing ahead.
  final int wifiLimitMb;

  /// The same on the mobile network, and on any network that is not known to
  /// be Wi-Fi: the stricter of the two where it cannot be told.
  final int mobileLimitMb;

  /// A file not used for longer than this many days is removed.
  final int keepDays;

  /// The cache is brought under this many megabytes; 0 sets no limit.
  final int cacheLimitMb;

  /// The largest file fetched ahead, in bytes, on Wi-Fi when [unmetered] and
  /// on the mobile network otherwise; 0 when nothing is.
  int downloadLimitBytes({required bool unmetered}) => (unmetered ? wifiLimitMb : mobileLimitMb) * megabyte;

  Duration get keepFor => Duration(days: keepDays);

  /// The most bytes the cache keeps, or null when it has no limit.
  int? get cacheLimitBytes => cacheLimitMb > 0 ? cacheLimitMb * megabyte : null;

  AttachmentsSettings copyWith({int? wifiLimitMb, int? mobileLimitMb, int? keepDays, int? cacheLimitMb}) {
    return AttachmentsSettings(
      wifiLimitMb: wifiLimitMb ?? this.wifiLimitMb,
      mobileLimitMb: mobileLimitMb ?? this.mobileLimitMb,
      keepDays: keepDays ?? this.keepDays,
      cacheLimitMb: cacheLimitMb ?? this.cacheLimitMb,
    );
  }

  @override
  List<Object?> get props => [wifiLimitMb, mobileLimitMb, keepDays, cacheLimitMb];

  @override
  bool get stringify => true;
}
