part of 'attachments_settings_cubit.dart';

/// What the screen of the attachments' settings shows: this device's choice,
/// and the size of the cache of attachments as last measured.
@freezed
class AttachmentsSettingsState with _$AttachmentsSettingsState {
  const AttachmentsSettingsState({
    required this.settings,
    this.cacheUsage,
    this.measuring = true,
    this.measureFailed = false,
    this.clearing = false,
  });

  final AttachmentsSettings settings;

  /// What the cache holds, by what the files are, as last measured; null
  /// before the first measure, after one that failed and while it is
  /// cleared. Kept while it is measured again ([measuring]), so that what is
  /// shown of it stays in place.
  final AttachmentsCacheUsage? cacheUsage;

  int? get cacheBytes => cacheUsage?.total;

  /// The cache is being measured; [cacheUsage] is the last measure meanwhile.
  final bool measuring;

  final bool measureFailed;

  /// The cache is being emptied; Clear is not offered meanwhile.
  final bool clearing;
}
