import 'dart:io';

import 'package:http/http.dart' as http;

/// Whether [error] of an HTTP request is the connection failing under it and
/// not the server answering: the one place that says which errors those are.
/// Nothing was refused, so whoever asked may wait for the network and ask
/// again.
///
/// A request with no answer in time is not among them, although a dead
/// network ends that way too: a server that never answers looks the same, and
/// whoever retries without counting would then retry for good. A caller whose
/// tries are counted adds [TimeoutException] itself.
bool isConnectionFailure(Object error) =>
    error is SocketException || error is http.ClientException || error is HttpException || error is TlsException;
