import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/messages.dart';
import '../../core/providers.dart';

/// The last link sent, kept in memory only so WhatsApp can be opened again. It holds a code: never shown.
class SentLink {
  const SentLink({required this.who, required this.uri, required this.opened});

  final String who;
  final Uri uri;
  final bool opened;
}

class InboxState {
  const InboxState({this.rows, this.message, this.busy = const {}, this.sent});

  /// Null while loading, or when the list could not be read.
  final List<QueueItem>? rows;
  final String? message;
  final Set<int> busy;
  final SentLink? sent;

  InboxState copy({List<QueueItem>? Function()? rows, String? Function()? message, Set<int>? busy, SentLink? Function()? sent}) => InboxState(
        rows: rows == null ? this.rows : rows(),
        message: message == null ? this.message : message(),
        busy: busy ?? this.busy,
        sent: sent == null ? this.sent : sent(),
      );
}

/// Runs a call that may ask for a fresh password and code; null when the person cancels.
typedef Guard<T> = Future<T?> Function(Future<T> Function() action);

class InboxController extends Notifier<InboxState> {
  /// Moves on every lock, unlock or sign-out, so an answer that arrives afterwards is dropped.
  int _generation = 0;

  @override
  InboxState build() {
    ref.watch(sessionProvider);
    _generation++;
    return const InboxState();
  }

  AuthApi get _api => ref.read(apiProvider);

  Future<void> load({bool keepMessage = false}) async {
    if (ref.read(sessionProvider) != SessionState.open) return;
    final generation = _generation;
    if (!keepMessage) state = state.copy(message: () => null);
    try {
      final rows = await _api.queue();
      if (generation != _generation) return;
      rows.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      state = state.copy(rows: () => rows);
    } on ApiError catch (e) {
      if (generation != _generation) return;
      state = state.copy(rows: () => null, message: () => errorSentence(e.code));
    }
  }

  Future<void> send(QueueItem item, Guard<Uri> guard) => _onRow(item, () async {
        final generation = _generation;
        final uri = await guard(() => _api.send(item.id));
        if (uri == null || generation != _generation) return false;
        final who = item.displayName ?? item.phoneMasked ?? 'this person';
        state = state.copy(sent: () => SentLink(who: who, uri: uri, opened: true));
        await _open(who, uri, generation);
        return true;
      });

  Future<void> reject(QueueItem item) => _onRow(item, () async {
        await _api.reject(item.id);
        return true;
      });

  Future<void> openAgain() async {
    final sent = state.sent;
    if (sent != null) await _open(sent.who, sent.uri, _generation);
  }

  void done() => state = state.copy(sent: () => null);

  Future<void> _open(String who, Uri uri, int generation) async {
    final opened = await ref.read(linkOpenerProvider)(uri);
    if (generation != _generation || state.sent?.uri != uri) return;
    state = state.copy(sent: () => SentLink(who: who, uri: uri, opened: opened));
  }

  /// One action at a time per row; the list is read again when something changed.
  Future<void> _onRow(QueueItem item, Future<bool> Function() action) async {
    if (state.busy.contains(item.id)) return;
    final generation = _generation;
    state = state.copy(busy: {...state.busy, item.id}, message: () => null);
    var changed = false;
    try {
      changed = await action();
    } on ApiError catch (e) {
      if (generation != _generation) return;
      changed = true;
      state = state.copy(message: () => errorSentence(e.code));
    }
    if (generation != _generation) return;
    state = state.copy(busy: {...state.busy}..remove(item.id));
    if (changed) await load(keepMessage: true);
  }
}

final inboxProvider = NotifierProvider<InboxController, InboxState>(InboxController.new);
