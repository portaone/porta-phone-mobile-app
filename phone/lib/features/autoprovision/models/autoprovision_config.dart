class AutoprovisionConfig {
  const AutoprovisionConfig({
    required this.configToken,
    this.oldToken,
    required this.tenantId,
    required this.oldTenantId,
    required this.defaultCoreUrl,
    this.coreUrl,
    this.oldCoreUrl,
    required this.coreVersionConstraint,
  });

  final String configToken;
  final String? oldToken;
  final String tenantId;
  final String oldTenantId;
  final String defaultCoreUrl;
  final String? coreUrl;
  final String? oldCoreUrl;
  final String coreVersionConstraint;

  /// The text of this config for a log line.
  ///
  /// Both tokens are sign-in credentials: the config token creates a session
  /// and the old token is the session the user is signed in with. A log line
  /// leaves the device with every crash report and with the logs a user
  /// sends, so the text says only whether a session is being replaced.
  @override
  String toString() {
    return 'replacesSession: ${oldToken != null}, tenantId: $tenantId, oldTenantId: $oldTenantId, defaultCoreUrl: $defaultCoreUrl, coreUrl: $coreUrl, oldCoreUrl: $oldCoreUrl, coreVersionConstraint: $coreVersionConstraint';
  }
}
