import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The last link sent, kept in memory only so WhatsApp can be opened again. It holds a code: never shown.
class SentLink {
  const SentLink({required this.who, required this.uri, required this.opened});

  final String who;
  final Uri uri;
  final bool opened;
}

/// Outlives a lock, because a password reset cannot be sent twice. Signing out drops it.
class SentLinkController extends Notifier<SentLink?> {
  int _epoch = 0;

  /// Moves when a session ends, so a link asked for by an earlier session is never kept.
  int get epoch => _epoch;

  @override
  SentLink? build() => null;

  void keep(SentLink link) => state = link;

  void done() => state = null;

  void drop() {
    _epoch++;
    state = null;
  }
}

final sentLinkProvider = NotifierProvider<SentLinkController, SentLink?>(SentLinkController.new);
