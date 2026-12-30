import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';

import 'package:_http_client/_http_client.dart';

import 'exceptions.dart';
import 'utils/request_utils.dart';
import 'api_request_options.dart';
import 'api_failure_rules.dart';
import 'api_response_options.dart';
import 'models/models.dart';

// TODO(Serdun): Use correct naming for request and response options
class WebtritApiClient {
  final Logger _logger;

  static const _apiBasePath = 'api';
  static const _apiBasePathSegmentsV1 = [_apiBasePath, 'v1'];

  /// The most of a body a log line carries: a contact list runs to tens of kilobytes, while the start
  /// of a body is enough to see what came back.
  @visibleForTesting
  static const loggedBodyLimit = 2048;

  /// [body] as a log line carries it: whole up to [loggedBodyLimit] characters, cut there beyond,
  /// with the full length said.
  @visibleForTesting
  static String bodyForLog(String body) =>
      body.length <= loggedBodyLimit ? body : '${body.substring(0, loggedBodyLimit)}... (${body.length} chars)';

  @visibleForTesting
  static Uri buildTenantUrl(Uri baseUrl, String tenantId) {
    if (tenantId.isEmpty) {
      return baseUrl;
    } else {
      final baseUrlPathSegments = List.of(baseUrl.pathSegments.where((segment) => segment.isNotEmpty));
      if (baseUrlPathSegments.length >= 2 && baseUrlPathSegments[baseUrlPathSegments.length - 2] == 'tenant') {
        baseUrlPathSegments.removeRange(baseUrlPathSegments.length - 2, baseUrlPathSegments.length);
      }
      return baseUrl.replace(
        pathSegments: [
          ...baseUrlPathSegments,
          ...['tenant', tenantId],
        ],
      );
    }
  }

  WebtritApiClient(
    Uri baseUrl,
    String tenantId, {
    Duration? connectionTimeout,
    TrustedCertificates certs = TrustedCertificates.empty,
    bool isDebug = false,
    String? userAgent,
  }) : this.inner(
         baseUrl,
         tenantId,
         httpClient: createHttpClient(connectionTimeout: connectionTimeout, certs: certs),
         isDebug: isDebug,
         userAgent: userAgent,
       );

  @visibleForTesting
  WebtritApiClient.inner(
    Uri baseUrl,
    String tenantId, {
    required http.Client httpClient,
    Logger? logger,
    this.isDebug = false,
    this.userAgent,
  }) : _httpClient = httpClient,
       _logger = Logger('WebtritApiClient'),
       tenantUrl = buildTenantUrl(baseUrl, tenantId);

  // Endpoint optional in the adapter contract, JSON response.
  static const _optionalEndpoint = ResponseOptions(optionalEndpoint: true);

  // The one call made without a session, so a 401 on it is about the
  // credentials just sent rather than about a session that has gone.
  static final _sessionCreateEndpoint = ResponseOptions(failures: [incorrectCredentialsOn401Rule, ...deviceLimitRules]);

  // The other calls that end in a session: the device limits of the account are
  // checked wherever one is about to be created.
  static final _loginEndpoint = ResponseOptions(failures: deviceLimitRules);

  // Completing a login left waiting by the device limit: it can meet the limits
  // again, and has two misses of its own.
  static final _sessionCompleteEndpoint = ResponseOptions(failures: [...deviceLimitRules, ...pendingLoginRules]);

  // Two endpoints report a missing account as a bare 404 with no code to read,
  // and mean the account rather than the thing being fetched.
  static final _userNotFoundOn404 = ResponseOptions(failures: [userNotFoundOn404Rule]);

  // The upload of an attachment, with the refusals only it can produce.
  static final _attachmentUploadEndpoint = ResponseOptions(failures: attachmentUploadRules);

  // The links to attachments, read raw: a successful answer is then logged by
  // its size alone, and the token in each link, which is the access itself,
  // never reaches a log.
  static const _attachmentLinksEndpoint = ResponseOptions(responseType: ResponseType.raw);

  // Forwarding: a voicemail endpoint like the others, plus the three refusals
  // that only this route can produce.
  static final _voicemailForwardEndpoint = ResponseOptions(
    optionalEndpoint: true,
    failures: [voicemailNotConfiguredRule, ...voicemailForwardRules],
  );

  // The voicemail endpoints, which are optional like the rest and are also the
  // only ones that can report the mailbox as unconfigured.
  static final _voicemailEndpoint = ResponseOptions(
    optionalEndpoint: true,
    failures: [voicemailNotConfiguredRule, voicemailMessageGoneRule],
  );

  // The details of one message, which hold the text of what the caller said.
  static final _voicemailDetailsEndpoint = ResponseOptions(
    optionalEndpoint: true,
    privateBody: true,
    failures: [voicemailNotConfiguredRule, voicemailMessageGoneRule],
  );

  // The call queue endpoints: optional like the voicemail ones, and the only
  // ones that can report a queue the caller is not an agent of. The flag and the
  // rule answer two different questions - "is this route here at all" reads the
  // ABSENCE of a code, "is this queue yours" reads a code that is present.
  static final _callQueuesEndpoint = ResponseOptions(optionalEndpoint: true, failures: [callQueueNotFoundRule]);

  // A notification acted on by id - deleted or marked seen: another device or
  // the retention cleaner may have removed it since the list was read.
  static final _systemNotificationEndpoint = ResponseOptions(failures: [systemNotificationGoneRule]);

  // Changing the idle-session period has two refusals that only this endpoint
  // can give meaning to.
  static final _sessionAutoTerminateSettingsEndpoint = ResponseOptions(failures: sessionAutoTerminateSettingsRules);

  static final _voicemailEndpointBytes = ResponseOptions(
    responseType: ResponseType.bytes,
    optionalEndpoint: true,
    failures: [voicemailNotConfiguredRule, voicemailMessageGoneRule],
  );

  // A call recording: raw bytes, and optional like the voicemail endpoints - a
  // backend without recordings answers 501.
  static final _recordingEndpointBytes = ResponseOptions(responseType: ResponseType.bytes, optionalEndpoint: true);

  final Uri tenantUrl;
  final http.Client _httpClient;
  final bool isDebug;

  /// Value sent as the `User-Agent` request header, identifying the app build
  /// and device. The backend stores it on the session it creates, so the user
  /// can recognize their devices in the active-sessions list.
  ///
  /// `null` leaves the header to the platform (browsers forbid setting it, so
  /// on web it is always the browser's own value).
  final String? userAgent;

  final _sessionRejections = StreamController<SessionRejection>.broadcast();

  /// Every [SessionRejection] this client receives, published as it is
  /// rethrown to the caller. The owner of the session listens and decides what
  /// ends it; the requests only report. Closed by [close].
  Stream<SessionRejection> get sessionRejections => _sessionRejections.stream;

  /// Maximum number of characters of an unparsed error body carried into
  /// [RequestFailure.rawBody].
  static const _rawErrorBodyLimit = 256;

  void close() {
    _httpClient.close();
    _sessionRejections.close();
  }

  Future<dynamic> _httpClientExecute(
    String method,
    List<String> pathSegments,
    String? token,
    Object? requestDataJson, {
    String? requestId,
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    RequestOptions requestOptions = const RequestOptions(),
    ResponseOptions responseOptions = const ResponseOptions(),
  }) async {
    // The call's own parameters are merged into whatever the configured base URL
    // already carries rather than replacing it: `replace` swaps the whole query,
    // so a deployment whose URL carries something of its own would keep it on
    // every call that asks for nothing and lose it on every call that does - the
    // same endpoint behaving two ways depending on a flag.
    final mergedQueryParameters = {...tenantUrl.queryParameters, ...?queryParameters};

    final url = tenantUrl.replace(
      pathSegments: [...tenantUrl.pathSegments.where((segment) => segment.isNotEmpty), ...pathSegments],
      queryParameters: mergedQueryParameters.isEmpty ? null : mergedQueryParameters,
    );

    final xRequestId = requestId ?? RequestUtil.generate();

    final requestHeaders = {
      'content-type': 'application/json; charset=utf-8',
      'accept': 'application/json',
      'x-request-id': xRequestId,
      'user-agent': ?userAgent,
      if (token != null) 'authorization': 'Bearer $token',
    };

    final requestData = requestDataJson != null ? jsonEncode(requestDataJson) : null;

    int requestAttempt = 0;

    while (true) {
      try {
        // Create a new `http.Request` instance for each iteration.
        // Once sent, a request is finalized and cannot be reused.
        // A fresh instance prevents "Can't finalize a finalized Request" errors.
        final httpRequest = http.Request(method, url);

        httpRequest.headers.addAll(requestHeaders);

        if (headers != null) httpRequest.headers.addAll(headers);

        if (requestData != null) httpRequest.body = requestData;

        _logger.fine(
          ' ${method.toUpperCase()} request($requestAttempt) to $url with requestId: $xRequestId'
          '${isDebug ? ' headers: ${jsonEncode(httpRequest.headers)}' : ''}'
          '${isDebug && requestData != null ? ', request body: ${bodyForLog(requestData)}' : ''}',
        );

        final httpResponse = await http.Response.fromStream(await _httpClient.send(httpRequest));

        final responseData = httpResponse.body;

        // A successful non-JSON response (binary download, raw access) must not
        // be JSON-decoded or logged as text; only json responses and error
        // bodies (which the backend serves as JSON) go through jsonDecode.
        final logBody =
            responseOptions.responseType == ResponseType.json ||
            !(httpResponse.statusCode == 200 ||
                httpResponse.statusCode == 201 ||
                httpResponse.statusCode == 204 ||
                httpResponse.statusCode == 304);
        // A read that succeeded is routine (polls and refreshes); a change or
        // a failure is what an investigation looks for.
        final succeeded = const {200, 201, 204, 304}.contains(httpResponse.statusCode);
        final responseLevel = succeeded && method.toUpperCase() == 'GET' ? Level.FINE : Level.INFO;
        _logger.log(
          responseLevel,
          '${method.toUpperCase()} ${url.path} response with status code: ${httpResponse.statusCode} for requestId: $xRequestId'
          ', response bytes: ${httpResponse.bodyBytes.length}',
        );
        // The body is detail, in a record of its own at the detail level. It
        // never rides the record above: a sign-in is answered with the session
        // token and a refused one with the token of the waiting login, and a
        // record from INFO up leaves the device with every crash report.
        if (logBody && !(succeeded && responseOptions.privateBody)) {
          _logger.fine(
            () =>
                '${method.toUpperCase()} ${url.path} response for requestId: $xRequestId'
                ', response body: ${bodyForLog(responseData)}',
          );
        }

        // 201 belongs here with the rest: it is how a backend says it created
        // something, and voicemail forwarding is the first call in this client to
        // be answered that way. Without it a created resource arrives as a
        // RequestFailure carrying a 2xx, which reads as a server fault.
        if (httpResponse.statusCode == 200 ||
            httpResponse.statusCode == 201 ||
            httpResponse.statusCode == 204 ||
            httpResponse.statusCode == 304) {
          // Return response in the requested format depending on the response type:
          // - JSON-decoded map for API data responses (a malformed body still
          //   throws FormatException: the endpoint promised JSON and broke it)
          // - Raw bytes for binary downloads (e.g., files)
          // - Full http.Response object for advanced access (headers, status, etc.)
          return switch (responseOptions.responseType) {
            ResponseType.json => responseData.isEmpty ? {} : jsonDecode(responseData),
            ResponseType.bytes => httpResponse.bodyBytes,
            ResponseType.raw => httpResponse,
          };
        } else {
          throw _failureOf(httpResponse.statusCode, responseData, xRequestId, token, responseOptions);
        }
      } catch (e) {
        if (e is! VoicemailNotConfiguredException && e is! EndpointNotSupportedException) {
          final message = '${method.toUpperCase()} failed for requestId: $xRequestId with error: $e';
          // A client error (4xx) is a rejection of this particular request;
          // severe is reserved for server-side and transport failures.
          if (e is RequestFailure && e.isClientError) {
            _logger.warning(message);
          } else {
            _logger.severe(message);
          }
        }

        if (e is SessionRejection && !_sessionRejections.isClosed) _sessionRejections.add(e);

        // Do not retry for valid server responses with a defined HTTP status code.
        if (e is RequestFailure || requestAttempt >= requestOptions.retries) rethrow;

        requestAttempt++;
        await Future.delayed(requestOptions.retryDelay);
      }
    }
  }

  /// What an error status with [responseData] as its body is thrown as: the
  /// failure of an optional endpoint, of a rule of the endpoint or of every
  /// call, else a plain [RequestFailure].
  Object _failureOf(
    int statusCode,
    String responseData,
    String xRequestId,
    String? token,
    ResponseOptions responseOptions, {
    Duration? retryAfter,
  }) {
    // An error status with a non-JSON body (e.g. a bare "404 page not found"
    // from an ingress in front of a dead backend) is still a definitive
    // server response: it must surface as RequestFailure with the real
    // status code, not as a FormatException the retry loop below would
    // treat as a transport error and pointlessly retry.
    ErrorResponse? error;
    String? rawErrorBody;
    Map<String, dynamic>? errorBody;
    try {
      final responseDataJson = responseData.isEmpty ? {} : jsonDecode(responseData);
      if (responseDataJson is Map<String, dynamic>) errorBody = responseDataJson;
      error = switch (responseDataJson) {
        Map(isEmpty: true) => null,
        {'errors': {'detail': _}} => null,
        _ => ErrorResponse.fromJson(responseDataJson),
      };
      // Anything at all: a body in a shape this does not know must not
      // take the failure with it. The status code is the part the caller
      // acts on, and it is already known here - throwing instead hands
      // them a cast error from inside a parse and no status at all.
    } catch (_) {
      rawErrorBody = responseData.length > _rawErrorBodyLimit
          ? '${responseData.substring(0, _rawErrorBodyLimit)}...'
          : responseData;
    }

    final failure = FailureContext(
      url: tenantUrl,
      requestId: xRequestId,
      statusCode: statusCode,
      token: token,
      error: error,
      rawBody: rawErrorBody,
      body: errorBody,
      retryAfter: retryAfter,
    );

    // For endpoints declared optional in the adapter contract, "not
    // implemented" is a 501 or a 404 without a backend error code (absent
    // route); a 404 carrying an error code is a domain rejection produced
    // by a live endpoint. This reads the absence of a code rather than a
    // code, which is why it is a flag rather than one of the rules below.
    if (responseOptions.optionalEndpoint && (statusCode == 501 || (statusCode == 404 && error?.code == null))) {
      return EndpointNotSupportedException(
        url: tenantUrl,
        requestId: xRequestId,
        statusCode: statusCode,
        recognizedNotSupportedCodes: ['404', '501'],
      );
    }

    // What this one endpoint knows about first, then what holds for every
    // call. The order is the point: a rule about one endpoint is declared
    // on it and wins there, instead of being added to a chain that every
    // other request also walks.
    for (final rule in [...responseOptions.failures, ...defaultFailureRules]) {
      if (rule.matches(failure)) return rule.build(failure);
    }

    return failure.unrecognised;
  }

  Future<dynamic> _httpClientExecuteGet(
    List<String> pathSegments,
    Map<String, String>? headers,
    String? token, {
    Map<String, String>? queryParameters,
    RequestOptions requestOptions = const RequestOptions(),
    ResponseOptions responseOptions = const ResponseOptions(),
  }) {
    return _httpClientExecute(
      'get',
      pathSegments,
      token,
      null,
      headers: headers,
      queryParameters: queryParameters,
      requestOptions: requestOptions,
      responseOptions: responseOptions,
    );
  }

  Future<dynamic> _httpClientExecutePost(
    List<String> pathSegments,
    Map<String, String>? headers,
    String? token,
    Object? requestDataJson, {
    Map<String, String>? queryParameters,
    RequestOptions requestOptions = const RequestOptions(),
    ResponseOptions responseOptions = const ResponseOptions(),
  }) {
    return _httpClientExecute(
      'post',
      pathSegments,
      token,
      requestDataJson,
      headers: headers,
      queryParameters: queryParameters,
      requestOptions: requestOptions,
      responseOptions: responseOptions,
    );
  }

  Future<dynamic> _httpClientExecutePatch(
    List<String> pathSegments,
    Map<String, String>? headers,
    String? token,
    Object? requestDataJson, {
    RequestOptions requestOptions = const RequestOptions(),
    ResponseOptions responseOptions = const ResponseOptions(),
  }) {
    return _httpClientExecute(
      'patch',
      pathSegments,
      token,
      requestDataJson,
      headers: headers,
      requestOptions: requestOptions,
      responseOptions: responseOptions,
    );
  }

  Future<dynamic> _httpClientExecutePut(
    List<String> pathSegments,
    Map<String, String>? headers,
    String? token,
    Object? requestDataJson, {
    RequestOptions requestOptions = const RequestOptions(),
    ResponseOptions responseOptions = const ResponseOptions(),
  }) {
    return _httpClientExecute(
      'put',
      pathSegments,
      token,
      requestDataJson,
      headers: headers,
      requestOptions: requestOptions,
      responseOptions: responseOptions,
    );
  }

  Future<dynamic> _httpClientExecuteDelete(
    List<String> pathSegments,
    Map<String, String>? headers,
    String? token, {
    Object? requestDataJson,
    Map<String, String>? queryParameters,
    RequestOptions requestOptions = const RequestOptions(),
    ResponseOptions responseOptions = const ResponseOptions(),
  }) {
    return _httpClientExecute(
      'delete',
      pathSegments,
      token,
      requestDataJson,
      headers: headers,
      queryParameters: queryParameters,
      requestOptions: requestOptions,
      responseOptions: responseOptions,
    );
  }

  Future<bool> healthCheck({RequestOptions options = const RequestOptions()}) async {
    try {
      await _httpClientExecuteGet([_apiBasePath, 'health-check'], null, null, requestOptions: options);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<SystemInfo> getSystemInfo({RequestOptions options = const RequestOptions()}) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'system-info'],
      null,
      null,
      requestOptions: options,
    );

    return SystemInfo.fromJson(responseJson);
  }

  Future<SessionResult> createUser(
    SessionUserCredential sessionUserCredential, {
    Map<String, dynamic>? extraPayload,
    RequestOptions options = const RequestOptions(),
  }) async {
    final requestPayload = {...sessionUserCredential.toJson(), if (extraPayload?.isNotEmpty == true) ...extraPayload!};

    final responseJson = await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'user'],
      null,
      null,
      requestPayload,
      requestOptions: options,
      responseOptions: _loginEndpoint,
    );

    return SessionResult.fromJson(responseJson);
  }

  Future<SessionOtpProvisional> createSessionOtp(
    SessionOtpCredential sessionOtpCredential, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final requestJson = sessionOtpCredential.toJson();

    final responseJson = await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'session', 'otp-create'],
      null,
      null,
      requestJson,
      requestOptions: options,
      responseOptions: _userNotFoundOn404,
    );

    return SessionOtpProvisional.fromJson(responseJson);
  }

  Future<SessionToken> verifySessionOtp(
    SessionOtpProvisional sessionOtpProvisional,
    String code, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final requestJson = {'otp_id': sessionOtpProvisional.otpId, 'code': code};

    final responseJson = await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'session', 'otp-verify'],
      null,
      null,
      requestJson,
      requestOptions: options,
      responseOptions: _loginEndpoint,
    );
    return SessionToken.fromJson(responseJson);
  }

  Future<SessionToken> createSession(
    SessionLoginCredential sessionLoginCredential, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final requestJson = sessionLoginCredential.toJson();

    final responseJson = await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'session'],
      null,
      null,
      requestJson,
      requestOptions: options,
      responseOptions: _sessionCreateEndpoint,
    );

    return SessionToken.fromJson(responseJson);
  }

  Future<SessionToken> createSessionAutoProvision(
    SessionAutoProvisionCredential sessionAutoProvisionCredential, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final requestJson = sessionAutoProvisionCredential.toJson();

    final responseJson = await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'session', 'auto-provision'],
      null,
      null,
      requestJson,
      requestOptions: options,
      responseOptions: _loginEndpoint,
    );

    return SessionToken.fromJson(responseJson);
  }

  /// Finishes a login that was refused with [DeviceLimitReachedException], by
  /// revoking one of the sessions that refusal listed.
  ///
  /// Answers like a login. While the account is still over its limits it is
  /// refused the same way again and the token stays good for another try;
  /// [PendingLoginSessionNotFoundException] means only that the session picked
  /// is already gone, and [PendingLoginNotFoundException] that the login has to
  /// start over.
  Future<SessionToken> completeSession({
    required String pendingLoginToken,
    required String revokeSessionId,
    RequestOptions options = const RequestOptions(),
  }) async {
    final requestJson = {'pending_login_token': pendingLoginToken, 'revoke_session_id': revokeSessionId};

    final responseJson = await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'session', 'complete'],
      null,
      null,
      requestJson,
      requestOptions: options,
      responseOptions: _sessionCompleteEndpoint,
    );

    return SessionToken.fromJson(responseJson);
  }

  Future<void> deleteSession(String token, {RequestOptions options = const RequestOptions()}) async {
    await _httpClientExecuteDelete([..._apiBasePathSegmentsV1, 'session'], null, token, requestOptions: options);
  }

  Future<UserInfo> getUserInfo(String token, {RequestOptions options = const RequestOptions()}) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'user'],
      null,
      token,
      requestOptions: options,
      responseOptions: _userNotFoundOn404,
    );

    return UserInfo.fromJson(responseJson);
  }

  /// Retrieves the deployment's own STUN/TURN configuration.
  ///
  /// Declared as an optional endpoint: a core that does not bundle ICE servers
  /// answers 501 (or 404 without a backend error code), which surfaces as
  /// [EndpointNotSupportedException] rather than a generic failure.
  Future<IceServersResponse> getUserIceServers(String token, {RequestOptions options = const RequestOptions()}) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'user', 'ice-servers'],
      null,
      token,
      requestOptions: options,
      responseOptions: _optionalEndpoint,
    );

    // A core may still serve certificates to trust for its TURN server. The
    // media library no longer takes them: it verifies against the platform
    // trust store, so a `turns:` certificate the system does not trust is
    // refused with nothing else reporting it. Say so where support looks.
    final trustedCertificates = responseJson['trusted_certificates'];
    if (trustedCertificates is List && trustedCertificates.isNotEmpty) {
      _logger.warning(
        'ice-servers: ignoring ${trustedCertificates.length} trusted certificate(s); a turns: server is '
        'verified against the platform trust store only',
      );
    }

    return IceServersResponse.fromJson(responseJson);
  }

  Future<List<UserContact>> getUserContactList(String token, {RequestOptions options = const RequestOptions()}) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'user', 'contacts'],
      null,
      token,
      requestOptions: options,
    );

    return (responseJson['items'] as List<dynamic>).map((e) {
      return UserContact.fromJson(e as Map<String, dynamic>);
    }).toList();
  }

  Future<UserContact> getUserContact(
    String userId,
    String token, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'user', 'contacts', userId],
      null,
      token,
      requestOptions: options,
    );
    return UserContact.fromJson(responseJson as Map<String, dynamic>);
  }

  Future<List<UserSession>> getUserSessions(String token, {RequestOptions options = const RequestOptions()}) async {
    return (await getUserSessionList(token, options: options)).items;
  }

  /// The sessions together with when idle ones end, when the core sends both
  /// in the same answer.
  Future<UserSessionList> getUserSessionList(String token, {RequestOptions options = const RequestOptions()}) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'user', 'sessions'],
      null,
      token,
      requestOptions: options,
    );

    return UserSessionList.fromJson(responseJson as Map<String, dynamic>);
  }

  /// Sets after how many idle days the user's sessions end; null returns to the
  /// installation's timeout. Answers with what the core now holds.
  ///
  /// The core refuses with 422 `exceeds_installation_limit` past the
  /// installation's limit, 501 `functionality_not_implemented` when the adapter
  /// lacks `sessionAutoTerminate` and 503 `external_api_issue` when it cannot
  /// tell.
  Future<UserSessionsAutoTerminate> updateUserSessionsSettings(
    String token, {
    required int? inactivityTimeoutDays,
    RequestOptions options = const RequestOptions(),
  }) async {
    final responseJson = await _httpClientExecutePut(
      [..._apiBasePathSegmentsV1, 'user', 'sessions', 'settings'],
      null,
      token,
      // The key is required: a null value is the request to return to the
      // installation's timeout, not an absent field.
      {'inactivity_timeout_days': inactivityTimeoutDays},
      requestOptions: options,
      responseOptions: _sessionAutoTerminateSettingsEndpoint,
    );

    return UserSessionsAutoTerminate.fromJson(responseJson as Map<String, dynamic>);
  }

  Future<void> deleteUserSession(
    String token,
    String sessionId, {
    RequestOptions options = const RequestOptions(),
  }) async {
    await _httpClientExecuteDelete(
      [..._apiBasePathSegmentsV1, 'user', 'sessions', sessionId],
      null,
      token,
      requestOptions: options,
    );
  }

  Future<void> deleteUserInfo(String token, {RequestOptions options = const RequestOptions()}) async {
    await _httpClientExecuteDelete(
      [..._apiBasePathSegmentsV1, 'user'],
      null,
      token,
      requestOptions: options,
      responseOptions: _optionalEndpoint,
    );
  }

  Future<AppStatus> getAppStatus(String token, {RequestOptions options = const RequestOptions()}) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'app', 'status'],
      null,
      token,
      requestOptions: options,
    );

    return AppStatus.fromJson(responseJson);
  }

  Future<void> updateAppStatus(
    String token,
    AppStatus appStatus, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final requestJson = appStatus.toJson();

    await _httpClientExecutePatch(
      [..._apiBasePathSegmentsV1, 'app', 'status'],
      null,
      token,
      requestJson,
      requestOptions: options,
    );
  }

  Future<void> createAppContact(
    String token,
    List<AppContact> appContacts, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final requestJson = appContacts.map((e) => e.toJson()).toList();

    await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'app', 'contacts'],
      null,
      token,
      requestJson,
      requestOptions: options,
    );
  }

  Future<List<AppSmartContact>> getAppSmartContactList(
    String token, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'app', 'contacts', 'smart'],
      null,
      token,
      requestOptions: options,
    );

    return (responseJson as List<dynamic>).map((e) => AppSmartContact.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> createAppPushToken(
    String token,
    AppPushToken appPushToken, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final requestJson = appPushToken.toJson();

    await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'app', 'push-tokens'],
      null,
      token,
      requestJson,
      requestOptions: options,
    );
  }

  /// Asks Core to send an invisible test push to the FCM token of this app,
  /// carrying [nonce] back under `push_test_id` in its data
  /// (`POST /app/push-tokens/test`).
  ///
  /// Completing means Core handed the push to FCM, not that it arrived. A Core
  /// without the endpoint answers [EndpointNotSupportedException].
  Future<void> createAppPushTest(String token, String nonce, {RequestOptions options = const RequestOptions()}) async {
    await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'app', 'push-tokens', 'test'],
      null,
      token,
      {'nonce': nonce},
      requestOptions: options,
      responseOptions: const ResponseOptions(optionalEndpoint: true),
    );
  }

  Future<DemoCallToActionsResponse> getCallToActions(
    String token,
    String locale,
    DemoCallToActionsParam callToActionsParam, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final requestJson = callToActionsParam.toJson();

    final responseJson = await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'custom', 'private', 'call-to-actions'],
      {'Accept-Language': locale},
      token,
      requestJson,
      requestOptions: options,
    );

    return DemoCallToActionsResponse.fromJson(responseJson);
  }

  Future<SelfConfigResponse> getSelfConfig(String token, {RequestOptions options = const RequestOptions()}) async {
    final responseJson = await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'custom', 'private', 'self-config-portal-url'],
      null,
      token,
      {},
      requestOptions: options,
    );

    return SelfConfigResponse.fromJson(responseJson);
  }

  Future<ExternalPageAccessToken> getExternalPageAccessToken(
    String token, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final responseJson = await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'custom', 'private', 'external-page-access-token'],
      null,
      token,
      {},
      requestOptions: options,
      responseOptions: _optionalEndpoint,
    );

    return ExternalPageAccessToken.fromJson(responseJson);
  }

  /// The user's voicemail messages: the mailbox merged with everything other
  /// users forwarded to them, newest first.
  ///
  /// [folder] picks which side of the trash to list and defaults to the inbox.
  /// `has_new_messages` is computed over what the answer actually contains, so a
  /// trash listing never reports new messages.
  Future<UserVoicemailListResponse> getUserVoicemailList(
    String token, {
    VoicemailFolder folder = VoicemailFolder.inbox,
    String? locale,
    RequestOptions options = const RequestOptions(),
  }) async {
    final folderValue = folder.queryValue;

    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'user', 'voicemails'],
      locale != null ? {'Accept-Language': locale} : null,
      token,
      queryParameters: folderValue != null ? {'folder': folderValue} : null,
      requestOptions: options,
      responseOptions: _voicemailEndpoint,
    );

    return UserVoicemailListResponse.fromJson(responseJson);
  }

  Future<UserVoicemail> getUserVoicemail(
    String token,
    String messageId, {
    String? locale,
    RequestOptions options = const RequestOptions(),
  }) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'user', 'voicemails', messageId],
      locale != null ? {'Accept-Language': locale} : null,
      token,
      requestOptions: options,
      responseOptions: _voicemailDetailsEndpoint,
    );

    return UserVoicemail.fromJson(responseJson);
  }

  /// Moves a voicemail message to the trash, or deletes it outright when
  /// [permanent] is set.
  ///
  /// Space is freed only by a permanent delete or by emptying the trash;
  /// nothing in there expires on its own.
  ///
  /// The wire reads the other way round from the names here: a plain `DELETE`
  /// is the permanent one, and `trash=true` is what asks for the reversible
  /// move. So [permanent] sends no parameter at all - there is none to send,
  /// and a backend refuses `permanent=true` as an unexpected field.
  ///
  /// The trash is opt-in so that a client offering no trash controls deletes
  /// by default, rather than filling a mailbox it gives its user no way into
  /// and no way to empty.
  Future<void> deleteUserVoicemail(
    String token,
    String messageId, {
    bool permanent = false,
    String? locale,
    RequestOptions options = const RequestOptions(),
  }) async {
    await _httpClientExecuteDelete(
      [..._apiBasePathSegmentsV1, 'user', 'voicemails', messageId],
      locale != null ? {'Accept-Language': locale} : null,
      token,
      queryParameters: permanent ? null : const {'trash': 'true'},
      requestOptions: options,
      responseOptions: _voicemailEndpoint,
    );
  }

  /// Puts a trashed voicemail message back in the inbox.
  ///
  /// Answers 404 when nothing with that id is in this user's trash, including a
  /// message that exists but was never trashed. That is worth treating as
  /// "already restored" rather than as a failure, but the decision is the
  /// caller's: this call reports it as an ordinary [RequestFailure] like any
  /// other rejection. A backend with no trash at all has no such route and
  /// answers 404 without an error code, which surfaces as
  /// [EndpointNotSupportedException] instead.
  Future<void> restoreUserVoicemail(
    String token,
    String messageId, {
    String? locale,
    RequestOptions options = const RequestOptions(),
  }) async {
    await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'user', 'voicemails', messageId, 'restore'],
      locale != null ? {'Accept-Language': locale} : null,
      token,
      null,
      requestOptions: options,
      responseOptions: _voicemailEndpoint,
    );
  }

  /// Passes a voicemail message on to another user of the same backend, and
  /// answers with the id the message now has in the RECIPIENT's list.
  ///
  /// That id is of little use to the sender: the forwarded message does not
  /// appear in their own list, and their copy of the original is untouched.
  ///
  /// [toUserId] is a user id as the contacts endpoint reports it, not a phone
  /// number - the backend checks it against that endpoint, and the check is what
  /// authorises writing a recording into someone else's storage.
  ///
  /// [idempotencyKey] is required here even though the backend treats it as
  /// optional, because this client retries a request that failed below the HTTP
  /// layer. A forward that timed out may well have been delivered, so retrying
  /// without a key is how one message becomes several; retrying with the same
  /// key returns the original result instead. Use a fresh key for each
  /// deliberate forward and reuse it when retrying that one.
  Future<String> forwardUserVoicemail(
    String token,
    String messageId, {
    required String toUserId,
    required String idempotencyKey,
    String? locale,
    RequestOptions options = const RequestOptions(),
  }) async {
    final responseJson = await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'user', 'voicemails', messageId, 'forward'],
      locale != null ? {'Accept-Language': locale} : null,
      token,
      {'to_user_id': toUserId, 'idempotency_key': idempotencyKey},
      requestOptions: options,
      responseOptions: _voicemailForwardEndpoint,
    );

    return responseJson['id'] as String;
  }

  /// Deletes every message in the user's trash for good.
  ///
  /// This is the operation that frees mailbox space; a message sitting in the
  /// trash still occupies it. Emptying is resumable: whatever could be deleted
  /// stays deleted, so a retry repeats only what is left.
  ///
  /// Unlike [restoreUserVoicemail], a backend without a trash does not report
  /// this call as an absent route: `voicemails/trash` is shaped like a message
  /// id, so the plain delete route answers it, and the refusal comes back as an
  /// ordinary message-not-found rejection. There is nothing to read from that,
  /// which is why the caller must gate this call on the trash being advertised
  /// rather than probe for it.
  Future<void> emptyUserVoicemailTrash(
    String token, {
    String? locale,
    RequestOptions options = const RequestOptions(),
  }) async {
    await _httpClientExecuteDelete(
      [..._apiBasePathSegmentsV1, 'user', 'voicemails', 'trash'],
      locale != null ? {'Accept-Language': locale} : null,
      token,
      requestOptions: options,
      responseOptions: _voicemailEndpoint,
    );
  }

  /// Changes attributes of a voicemail message.
  ///
  /// Only the attributes given are sent, and only those are changed: `seen` and
  /// `saved` are independent flags set by separate calls, so saving a message
  /// does not mark it read and marking it read does not unsave it. An attribute
  /// left out is not sent at all rather than sent as null, which the backend
  /// would read as "not given" anyway but which would put a value in the body
  /// that nobody asked to change.
  ///
  /// Passing neither is refused rather than sent. The backend answers such a
  /// patch without doing anything, so a call that reaches here with nothing to
  /// change is a mistake at the call site and is worth hearing about there.
  Future<void> updateUserVoicemail(
    String token,
    String messageId, {
    bool? seen,
    bool? saved,
    String? locale,
    RequestOptions options = const RequestOptions(),
  }) async {
    final requestJson = {'seen': ?seen, 'saved': ?saved};
    if (requestJson.isEmpty) {
      throw ArgumentError('updateUserVoicemail needs at least one of seen or saved to change');
    }

    await _httpClientExecutePatch(
      [..._apiBasePathSegmentsV1, 'user', 'voicemails', messageId],
      locale != null ? {'Accept-Language': locale} : null,
      token,
      requestJson,
      requestOptions: options,
      responseOptions: _voicemailEndpoint,
    );
  }

  Future<Uint8List> getUserVoicemailAttachment(
    String token,
    String messageId, {
    String? locale,
    String? fileFormat,
    RequestOptions options = const RequestOptions(),
  }) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'user', 'voicemails', messageId, 'attachment'],
      locale != null ? {'Accept-Language': locale} : null,
      token,
      queryParameters: fileFormat != null && fileFormat.isNotEmpty ? {'file_format': fileFormat} : null,
      requestOptions: options,
      responseOptions: _voicemailEndpointBytes,
    );

    return responseJson;
  }

  /// The recording of a call, by the `recording_id` its record in the call
  /// history carries: one MP3, or a ZIP of one MP3 per audio stream when the
  /// call had two - each a full copy of the call. Which of the two the bytes
  /// are is read from them.
  Future<Uint8List> getUserRecording(
    String token,
    String recordingId, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final response = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'user', 'recordings', recordingId],
      null,
      token,
      requestOptions: options,
      responseOptions: _recordingEndpointBytes,
    );
    return response;
  }

  String getVoicemailAttachmentUrl(String voicemailId, {String fileFormat = 'mp3'}) {
    final url = tenantUrl.replace(
      pathSegments: [
        ...tenantUrl.pathSegments.where((segment) => segment.isNotEmpty),
        ..._apiBasePathSegmentsV1,
        ...['user', 'voicemails', voicemailId, 'attachment'],
      ],
      queryParameters: fileFormat.isNotEmpty ? {'file_format': fileFormat} : null,
    );
    return url.toString();
  }

  /// The call queues the current user serves as an agent, with their load.
  ///
  /// An empty list is the per-user gate rather than an error: the deployment
  /// offers the feature, this user is not a call center agent. A deployment
  /// that does not offer it at all answers 501, which arrives as
  /// [EndpointNotSupportedException].
  ///
  /// There is no push channel behind any of this, so a screen showing the
  /// counters asks again on a timer while it is visible.
  Future<CallQueueListResponse> getUserCallQueues(
    String token, {
    String? locale,
    RequestOptions options = const RequestOptions(),
  }) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'user', 'queues'],
      locale != null ? {'Accept-Language': locale} : null,
      token,
      requestOptions: options,
      responseOptions: _callQueuesEndpoint,
    );

    return CallQueueListResponse.fromJson(responseJson);
  }

  /// Logs the user in to every one of their queues, or out of every one.
  ///
  /// One request to the PBX rather than one per queue, and the answer carries
  /// the whole list in its new state - including the agent counts, which will
  /// have moved meanwhile on a busy queue. Render that rather than the switch
  /// that was tapped: the same flag is changed by the dial codes and by
  /// self-care, so the client never owns it.
  Future<CallQueueListResponse> updateUserCallQueues(
    String token, {
    required bool loggedIn,
    String? locale,
    RequestOptions options = const RequestOptions(),
  }) async {
    final responseJson = await _httpClientExecutePatch(
      [..._apiBasePathSegmentsV1, 'user', 'queues'],
      locale != null ? {'Accept-Language': locale} : null,
      token,
      {'logged_in': loggedIn},
      requestOptions: options,
      responseOptions: _callQueuesEndpoint,
    );

    return CallQueueListResponse.fromJson(responseJson);
  }

  /// Logs the user in to one queue, or out of it.
  ///
  /// [queueId] is the queue's number, the same string the list reports as its
  /// id. Answers with that queue alone in its new state; a queue the user is
  /// not an agent of is refused with [CallQueueNotFoundException], which means
  /// the list on screen is stale rather than that the write failed.
  Future<CallQueue> updateUserCallQueue(
    String token,
    String queueId, {
    required bool loggedIn,
    String? locale,
    RequestOptions options = const RequestOptions(),
  }) async {
    final responseJson = await _httpClientExecutePatch(
      [..._apiBasePathSegmentsV1, 'user', 'queues', queueId],
      locale != null ? {'Accept-Language': locale} : null,
      token,
      {'logged_in': loggedIn},
      requestOptions: options,
      responseOptions: _callQueuesEndpoint,
    );

    return CallQueue.fromJson(responseJson);
  }

  Future<SystemNotificationResponce> getSystemNotificationsHistory(
    String token, {
    DateTime? since,
    int? limit,
    String? locale,
    RequestOptions options = const RequestOptions(),
  }) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'user', 'notifications'],
      locale != null ? {'Accept-Language': locale} : null,
      token,
      requestOptions: options,
      queryParameters: {
        if (since != null) 'created_before': since.toUtc().toIso8601String(),
        if (limit != null) 'limit': limit.toString(),
      },
    );

    return SystemNotificationResponce.fromJson(responseJson as Map<String, dynamic>);
  }

  /// The notifications changed after [since], oldest change first.
  ///
  /// With [includeDeleted] the deleted ones are asked for as well and come with
  /// `deletedAt` set: that is the only way a delete made on another device, or
  /// by the backend's retention, is heard of. A backend that predates the
  /// parameter refuses the request as invalid, so it is for the caller to know
  /// that the backend takes it.
  ///
  /// A page can be longer than [limit]: the backend does not split
  /// notifications changed at the same instant between two pages.
  Future<SystemNotificationResponce> getSystemNotificationsUpdates(
    String token, {
    required DateTime since,
    int? limit,
    bool includeDeleted = false,
    String? locale,
    RequestOptions options = const RequestOptions(),
  }) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'user', 'notifications', 'updates'],
      locale != null ? {'Accept-Language': locale} : null,
      token,
      requestOptions: options,
      queryParameters: {
        'updated_after': since.toUtc().toIso8601String(),
        if (limit != null) 'limit': limit.toString(),
        if (includeDeleted) 'include_deleted': 'true',
      },
    );
    print('Response JSON: $responseJson');

    return SystemNotificationResponce.fromJson(responseJson as Map<String, dynamic>);
  }

  Future<void> markSystemNotificationAsSeen(
    String token,
    int notificationId, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final requestJson = {'seen': true};

    await _httpClientExecutePatch(
      [..._apiBasePathSegmentsV1, 'user', 'notifications', notificationId.toString()],
      {},
      token,
      requestJson,
      requestOptions: options,
      responseOptions: _systemNotificationEndpoint,
    );
  }

  Future<void> deleteSystemNotification(
    String token,
    int notificationId, {
    RequestOptions options = const RequestOptions(),
  }) async {
    await _httpClientExecuteDelete(
      [..._apiBasePathSegmentsV1, 'user', 'notifications', notificationId.toString()],
      null,
      token,
      requestOptions: options,
      responseOptions: _systemNotificationEndpoint,
    );
  }

  /// Deletes the notifications with [notificationIds] in one request.
  ///
  /// Ids the backend does not have, or that belong to someone else, are skipped
  /// rather than refused, so only [SystemNotificationsDeleteResponse.deletedIds]
  /// says what is gone.
  ///
  /// Optional: a Core older than the bulk route answers it with a bare 404,
  /// which arrives as [EndpointNotSupportedException].
  Future<SystemNotificationsDeleteResponse> deleteSystemNotifications(
    String token,
    List<int> notificationIds, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final responseJson = await _httpClientExecuteDelete(
      [..._apiBasePathSegmentsV1, 'user', 'notifications'],
      null,
      token,
      requestDataJson: {'ids': notificationIds},
      requestOptions: options,
      responseOptions: _optionalEndpoint,
    );

    return SystemNotificationsDeleteResponse.fromJson(responseJson as Map<String, dynamic>);
  }

  Future<CdrHistoryResponse> getCdrHistory(
    String token, {
    DateTime? timeFrom,
    DateTime? timeTo,
    int? page,
    int? limit,
    String? locale,
    RequestOptions options = const RequestOptions(),
  }) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'user', 'history'],
      locale != null ? {'Accept-Language': locale} : null,
      token,
      requestOptions: options,
      queryParameters: {
        if (timeFrom != null) 'time_from': timeFrom.toUtc().toIso8601String(),
        if (timeTo != null) 'time_to': timeTo.toUtc().toIso8601String(),
        if (page != null) 'page': page.toString(),
        if (limit != null) 'items_per_page': limit.toString(),
      },
    );

    return CdrHistoryResponse.fromJson(responseJson as Map<String, dynamic>);
  }

  /// Clears the user's call history on every device of the account.
  ///
  /// Nothing is deleted on the switch: the backend remembers the moment and
  /// from then on [getCdrHistory] returns no record that connected earlier,
  /// whatever range is asked for. Records of calls made afterwards come back
  /// as usual, so a client only has to drop what it keeps locally.
  ///
  /// Optional: a backend older than the route answers it with a bare 404,
  /// which arrives as [EndpointNotSupportedException].
  Future<void> clearCdrHistory(String token, {RequestOptions options = const RequestOptions()}) async {
    await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'user', 'history', 'clear'],
      null,
      token,
      null,
      requestOptions: options,
      responseOptions: _optionalEndpoint,
    );
  }

  Future<CallerIdSettings> getCallerIdSettings(String token, {RequestOptions options = const RequestOptions()}) async {
    final responseJson = await _httpClientExecuteGet(
      [..._apiBasePathSegmentsV1, 'user', 'preferences', 'caller-id'],
      null,
      token,
      requestOptions: options,
    );

    return CallerIdSettings.fromJson(responseJson as Map<String, dynamic>);
  }

  Future<CallerIdSettings> updateCallerIdSettings(
    String token,
    CallerIdSettings settings, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final requestJson = settings.toJson();

    final responseJson = await _httpClientExecutePost(
      [..._apiBasePathSegmentsV1, 'user', 'preferences', 'caller-id'],
      null,
      token,
      requestJson,
      requestOptions: options,
    );
    return CallerIdSettings.fromJson(responseJson as Map<String, dynamic>);
  }

  Future<FavoritesGetResult> getFavorites(
    String token, {
    String? ifNoneMatch,
    RequestOptions options = const RequestOptions(),
  }) async {
    final response =
        await _httpClientExecuteGet(
              [..._apiBasePathSegmentsV1, 'user', 'favorites'],
              ifNoneMatch != null ? {'If-None-Match': ifNoneMatch} : null,
              token,
              requestOptions: options,
              responseOptions: ResponseOptions(responseType: ResponseType.raw),
            )
            as http.Response;

    if (response.statusCode == 304) {
      return FavoritesGetResult(notModified: true, etag: response.headers['etag'] ?? '0');
    }

    final responseJson = jsonDecode(response.body) as Map<String, dynamic>;
    return FavoritesGetResult(
      notModified: false,
      etag: response.headers['etag'] ?? '0',
      data: FavoritesListResponse.fromJson(responseJson),
    );
  }

  Future<FavoriteBatchSyncResult> batchSyncFavorites(
    String token,
    List<FavoriteBatchAction> actions, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final response =
        await _httpClientExecutePost(
              [..._apiBasePathSegmentsV1, 'user', 'favorites', 'batch_sync'],
              null,
              token,
              {'actions': actions.map((a) => a.toJson()).toList()},
              requestOptions: options,
              responseOptions: ResponseOptions(responseType: ResponseType.raw),
            )
            as http.Response;

    final responseJson = jsonDecode(response.body) as Map<String, dynamic>;

    return FavoriteBatchSyncResult(
      data: FavoriteBatchSyncResponse.fromJson(responseJson),
      etag: response.headers['etag'] ?? '0',
    );
  }

  Future<SipSubscriptionsGetResult> getSipSubscriptions(
    String token, {
    String? ifNoneMatch,
    RequestOptions options = const RequestOptions(),
  }) async {
    final response =
        await _httpClientExecuteGet(
              [..._apiBasePathSegmentsV1, 'user', 'sip_subscriptions'],
              ifNoneMatch != null ? {'If-None-Match': ifNoneMatch} : null,
              token,
              requestOptions: options,
              responseOptions: ResponseOptions(responseType: ResponseType.raw),
            )
            as http.Response;

    if (response.statusCode == 304) {
      return SipSubscriptionsGetResult(notModified: true, etag: response.headers['etag'] ?? '0');
    }

    final responseJson = jsonDecode(response.body) as Map<String, dynamic>;
    return SipSubscriptionsGetResult(
      notModified: false,
      etag: response.headers['etag'] ?? '0',
      data: SipSubscriptionsListResponse.fromJson(responseJson),
    );
  }

  Future<SipSubscriptionBatchSyncResult> batchSyncSipSubscriptions(
    String token,
    List<SipSubscriptionBatchAction> actions, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final response =
        await _httpClientExecutePost(
              [..._apiBasePathSegmentsV1, 'user', 'sip_subscriptions', 'batch_sync'],
              null,
              token,
              {'actions': actions.map((a) => a.toJson()).toList()},
              requestOptions: options,
              responseOptions: ResponseOptions(responseType: ResponseType.raw),
            )
            as http.Response;

    final responseJson = jsonDecode(response.body) as Map<String, dynamic>;

    return SipSubscriptionBatchSyncResult(
      data: SipSubscriptionBatchSyncResponse.fromJson(responseJson),
      etag: response.headers['etag'] ?? '0',
    );
  }

  /// Uploads a file as an attachment of no message yet and answers it as the
  /// core stored it; a message then names it by its id.
  ///
  /// The file is streamed from [openFile], never read whole. [onProgress] is
  /// told the bytes of the file that have gone out so far and its length.
  /// Completing [cancel] ends the upload with
  /// [AttachmentUploadCancelledException].
  ///
  /// An upload that stands still is ended with a [TimeoutException]: when no
  /// part of the file is taken by the connection for [idleTimeout], or when
  /// the answer does not come within [answerTimeout] of the last part. A
  /// connection that went dead under an upload - the network changed, the
  /// answer was lost - reports nothing by itself, and would hold the caller,
  /// and every file behind this one, for as long as the system lets it.
  ///
  /// Not retried here: a caller that sends files keeps its own count.
  Future<Attachment> uploadAttachment(
    String token, {
    required Stream<List<int>> Function() openFile,
    required int fileLength,
    required String fileName,
    String? contentType,
    String? kind,
    AttachmentUploadThumbnail? thumbnail,
    Map<String, Object?>? metadata,
    void Function(int sent, int total)? onProgress,
    Future<void>? cancel,
    Duration idleTimeout = uploadIdleTimeout,
    Duration answerTimeout = uploadAnswerTimeout,
  }) async {
    final url = tenantUrl.replace(
      pathSegments: [
        ...tenantUrl.pathSegments.where((segment) => segment.isNotEmpty),
        ..._apiBasePathSegmentsV1,
        'user',
        'attachments',
      ],
    );
    final xRequestId = RequestUtil.generate();

    // Completed when the upload has stood still for too long: each part the
    // connection takes puts the moment off, and the last one changes the wait
    // to the one for the answer.
    final stalled = Completer<void>();
    Timer? stallTimer;
    void expectWithin(Duration limit) {
      stallTimer?.cancel();
      stallTimer = Timer(limit, () {
        if (!stalled.isCompleted) stalled.complete();
      });
    }

    final request = http.AbortableMultipartRequest('POST', url, abortTrigger: Future.any([?cancel, stalled.future]));
    request.headers.addAll({
      'accept': 'application/json',
      'x-request-id': xRequestId,
      'user-agent': ?userAgent,
      'authorization': 'Bearer $token',
    });
    request.fields.addAll({
      'kind': ?kind,
      'file_name': fileName,
      if (metadata != null) 'metadata': jsonEncode(metadata),
      if (thumbnail != null) 'thumbnail_width': '${thumbnail.width}',
      if (thumbnail != null) 'thumbnail_height': '${thumbnail.height}',
    });
    if (thumbnail != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'thumbnail',
          thumbnail.bytes,
          filename: 'thumbnail.jpg',
          contentType: http.MediaType('image', 'jpeg'),
        ),
      );
    }

    var sent = 0;
    final counted = openFile().map((chunk) {
      sent += chunk.length;
      expectWithin(sent >= fileLength ? answerTimeout : idleTimeout);
      onProgress?.call(sent, fileLength);
      return chunk;
    });
    request.files.add(
      http.MultipartFile(
        'file',
        counted,
        fileLength,
        filename: fileName,
        contentType: contentType != null ? http.MediaType.parse(contentType) : null,
      ),
    );

    _logger.info('POST request to ${url.path} with requestId: $xRequestId, file bytes: $fileLength');

    TimeoutException stoodStill() => TimeoutException('The upload stood still, requestId: $xRequestId');

    expectWithin(idleTimeout);
    try {
      // The trigger ends the request of a client that knows it; the race ends
      // the wait whatever the client, so a caller that left is not kept.
      final answered = _httpClient.send(request).then(http.Response.fromStream);
      final httpResponse = await Future.any<http.Response>([
        answered,
        ?cancel?.then((_) => throw const AttachmentUploadCancelledException()),
        stalled.future.then((_) => throw stoodStill()),
      ]);
      _logger.info('POST ${url.path} response with status code: ${httpResponse.statusCode} for requestId: $xRequestId');
      if (httpResponse.statusCode == 200 || httpResponse.statusCode == 201) {
        return Attachment.fromJson(jsonDecode(httpResponse.body) as Map<String, Object?>);
      }
      throw _failureOf(
        httpResponse.statusCode,
        httpResponse.body,
        xRequestId,
        token,
        _attachmentUploadEndpoint,
        retryAfter: _retryAfterOf(httpResponse.headers),
      );
    } on http.RequestAbortedException {
      // The abort of a request that stood still reaches here too.
      if (stalled.isCompleted) {
        _logger.severe('POST to ${url.path} stood still for requestId: $xRequestId');
        throw stoodStill();
      }
      throw const AttachmentUploadCancelledException();
    } on AttachmentUploadCancelledException {
      // The caller's own doing, not a failure of the request.
      _logger.fine('POST to ${url.path} was called off for requestId: $xRequestId');
      rethrow;
    } catch (e) {
      final message = 'POST failed for requestId: $xRequestId with error: $e';
      if (e is RequestFailure && e.isClientError) {
        _logger.warning(message);
      } else {
        _logger.severe(message);
      }
      if (e is SessionRejection && !_sessionRejections.isClosed) _sessionRejections.add(e);
      rethrow;
    } finally {
      stallTimer?.cancel();
    }
  }

  /// How long without a part of the file taken by the connection ends an
  /// upload. Well over what the slowest upload the core still takes needs
  /// for one part.
  static const uploadIdleTimeout = Duration(seconds: 60);

  /// How long after the last part of the file an upload waits for the answer:
  /// what is still on its way to the core, and the core storing the file.
  static const uploadAnswerTimeout = Duration(minutes: 2);

  /// The wait a `Retry-After` header asks for, when it gives seconds.
  static Duration? _retryAfterOf(Map<String, String> headers) {
    final seconds = int.tryParse(headers['retry-after']?.trim() ?? '');
    return seconds != null && seconds >= 0 ? Duration(seconds: seconds) : null;
  }

  /// Asks for links to the files and thumbnails of the attachments [ids], at
  /// most 100 of them. An id the user may not read, or that names nothing, is
  /// left out of the answer.
  Future<List<AttachmentLink>> getAttachmentLinks(
    String token,
    List<String> ids, {
    RequestOptions options = const RequestOptions(),
  }) async {
    final response =
        await _httpClientExecutePost(
              [..._apiBasePathSegmentsV1, 'user', 'attachments', 'links'],
              null,
              token,
              {'ids': ids},
              requestOptions: options,
              responseOptions: _attachmentLinksEndpoint,
            )
            as http.Response;
    final responseJson = jsonDecode(response.body) as Map<String, dynamic>;

    return [
      for (final link in responseJson['links'] as List<dynamic>) AttachmentLink.fromJson(link as Map<String, Object?>),
    ];
  }
}
