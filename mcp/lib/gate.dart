import 'dart:io';

import 'keys.dart';
import 'usage.dart';

/// Why a request may not go on: its HTTP status, the reason in plain text, and any headers the status calls for.
class Refusal {
  const Refusal(this.status, this.reason, [this.headers = const {}]);

  final int status;
  final String reason;
  final Map<String, String> headers;
}

/// Lets only callers with a personal key in, and counts their tool calls against the key's daily limit.
///
/// A session belongs to the key that opened it, and no other key may use it.
class Gate {
  Gate(this.keys, this.usage);

  final Keys keys;
  final Usage usage;

  final Map<String, String> _owners = {};

  static const _challenge = {'WWW-Authenticate': 'Bearer realm="ent"'};

  /// The key [request] carries, or why it has none that may be used.
  ({Key? key, Refusal? refusal}) admit(HttpRequest request) {
    final header = request.headers.value(HttpHeaders.authorizationHeader);
    if (header == null) {
      return (
        key: null,
        refusal: const Refusal(
          HttpStatus.unauthorized,
          "Ent's MCP server needs a personal key, free of charge: send it as the header \"Authorization: Bearer "
          '<key>".',
          _challenge,
        ),
      );
    }

    final key = keys.find(header.replaceFirst('Bearer ', '').trim());
    if (key == null) {
      return (key: null, refusal: const Refusal(HttpStatus.unauthorized, 'This key is not known here.', _challenge));
    }

    if (key.blocked) {
      return (key: null, refusal: const Refusal(HttpStatus.forbidden, 'This key is blocked.'));
    }

    return (key: key, refusal: null);
  }

  /// Gives [session] to [key] when it is new; refuses when it is another key's.
  Refusal? own(String session, Key key) {
    if (_owners.putIfAbsent(session, () => key.id) != key.id) {
      return const Refusal(HttpStatus.forbidden, 'This session belongs to another key.');
    }

    return null;
  }

  /// Forgets a session that has closed.
  void close(String session) => _owners.remove(session);

  /// Counts a tool call of [key]; refuses, with the seconds until the count starts again, past its daily limit.
  Refusal? charge(Key key) {
    if (usage.spend(key.id, key.limit)) {
      return null;
    }

    final now = DateTime.now().toUtc();
    return Refusal(
      HttpStatus.tooManyRequests,
      'This key has made its ${key.limit} calls for today; the count starts again at midnight UTC.',
      {'Retry-After': '${DateTime.utc(now.year, now.month, now.day + 1).difference(now).inSeconds}'},
    );
  }
}
