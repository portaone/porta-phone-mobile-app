/// What stands in a text for the values that were taken out of it.
const sqlValuesRemoved = '<removed>';

/// The arguments of a request the database client prints with its error:
/// `StatementMethod.insert: INSERT ... VALUES (?, ?) with [1, Jane Doe]`.
final _requestArguments = RegExp(r'(StatementMethod\.\w+: .*? with )\[.+\]', dotAll: true);

/// The parameters SQLite prints after the statement that failed:
/// `Causing statement: INSERT ... VALUES (?, ?), parameters: 1, Jane Doe`.
/// They run to the end of the text, so this is for the text of one error or one
/// message, never for a whole record with a stack trace behind it.
final _statementParameters = RegExp(r'(Causing statement.*?, parameters: ).+', dotAll: true);

/// [text] without the values an SQL statement was run with.
///
/// A database error prints the statement that failed together with what was
/// bound to it, and that is a row of the user's data: a contact's name and
/// number, the text of a message. The statement says what failed; the values
/// do not, and they must not leave the device in a crash report or a log.
///
/// The text is what is cleaned, not the error: the same words arrive as a
/// `SqliteException`, as the error of the database isolate wrapped by the
/// client, and as a `StateError` of the client itself.
String withoutSqlValues(String text) {
  if (!text.contains(' with [') && !text.contains(', parameters: ')) return text;

  return text
      .replaceFirstMapped(_requestArguments, (match) => '${match[1]}[$sqlValuesRemoved]')
      .replaceFirstMapped(_statementParameters, (match) => '${match[1]}$sqlValuesRemoved');
}
