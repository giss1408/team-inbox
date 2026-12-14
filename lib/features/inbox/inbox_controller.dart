import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/messages.dart';
import '../../core/providers.dart';
import '../../core/sent_link.dart';

export '../../core/sent_link.dart';

class InboxState {
  const InboxState({this.rows, this.message, this.busy = const {}});

  /// Null while loading, or when the list could not be read.
  final List<QueueItem>? rows;
  final String? message;
  final Set<int> busy;

  InboxState copy({List<QueueItem>? Function()? rows, String? Function()? message, Set<int>? busy}) => InboxState(
        rows: rows == null ? this.rows : rows(),
        message: message == null ? this.message : message(),
        busy: busy ?? this.busy,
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
      // what the action said matters more than why the list could not be read again
      final kept = keepMessage ? state.message : null;
      state = state.copy(rows: () => null, message: () => kept ?? errorSentence(e.code));
    }
  }

  Future<void> send(QueueItem item, Guard<Uri> guard) => _onRow(item, () async {
        final links = ref.read(sentLinkProvider.notifier);
        final session = ref.read(sessionProvider.notifier);
        final epoch = links.epoch;
        final uri = await guard(() => _api.send(item.id));
        if (uri == null || links.epoch != epoch) return false;
        final who = item.displayName ?? item.phoneMasked ?? 'this person';
        links.keep(SentLink(who: who, uri: uri, opened: false));
        // never opened behind the lock: the card offers it after the fingerprint
        if (!session.isOpen) return false;
        await openAgain();
        return true;
      });

  Future<void> reject(QueueItem item, Guard<bool> guard) => _onRow(item, () async {
        final done = await guard(() async {
          await _api.reject(item.id);
          return true;
        });
        return done ?? false;
      });

  Future<void> openAgain() async {
    final links = ref.read(sentLinkProvider.notifier);
    final sent = ref.read(sentLinkProvider);
    if (sent == null) return;
    final opened = await ref.read(linkOpenerProvider)(sent.uri);
    if (ref.read(sentLinkProvider)?.uri != sent.uri) return;
    links.keep(SentLink(who: sent.who, uri: sent.uri, opened: opened));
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
      // the server resets the password before it answers, so a lost answer is not "nothing happened"
      final lostReset = e.code == 'offline' && item.purpose == 'password_reset';
      state = state.copy(
          message: () => lostReset
              ? 'No connection. The password may already have been reset: if the request is gone, they must ask again.'
              : errorSentence(e.code));
    }
    if (generation != _generation) return;
    state = state.copy(busy: {...state.busy}..remove(item.id));
    if (changed) await load(keepMessage: true);
  }
}

final inboxProvider = NotifierProvider<InboxController, InboxState>(InboxController.new);
