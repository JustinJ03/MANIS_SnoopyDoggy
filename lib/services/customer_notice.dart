import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/customer_message.dart';
import '../repositories/repositories.dart';

/// After the owner decides, asks the WhatsApp bot to tell the customer and
/// shows how it went. The decision itself is already saved: a bot problem
/// never undoes it.
///
/// [done] is what happened, e.g. "Accepted Aina's booking". Uses only
/// [messenger] and [repo], so it keeps working after the card that started it
/// has left the screen.
Future<void> notifyCustomer({
  required ScaffoldMessengerState messenger,
  required CustomerMessageRepository repo,
  required String appointmentId,
  required CustomerMessageEvent event,
  required String done,
  Duration checkEvery = const Duration(seconds: 2),
  Duration giveUpAfter = const Duration(seconds: 20),
}) async {
  void retry() => unawaited(
    notifyCustomer(
      messenger: messenger,
      repo: repo,
      appointmentId: appointmentId,
      event: event,
      done: done,
      checkEvery: checkEvery,
      giveUpAfter: giveUpAfter,
    ),
  );

  _show(messenger, '$done. Notifying the customer on WhatsApp…');
  MessageStatus status;
  try {
    final id = await repo.request(appointmentId, event);
    status = await _waitFor(repo, id, checkEvery, giveUpAfter);
  } catch (_) {
    _show(
      messenger,
      "$done, but the customer wasn't notified: the message couldn't be "
      'queued. Check your connection.',
      onRetry: retry,
    );
    return;
  }
  if (status.state == MessageState.sent) {
    _show(messenger, '$done. Customer notified on WhatsApp.');
  } else if (status.state == MessageState.failed) {
    _show(
      messenger,
      "$done, but the customer wasn't notified: ${status.reasonText}.",
      onRetry: status.canRetry ? retry : null,
    );
  } else if (status.waitsForBot) {
    _show(
      messenger,
      '$done. The message will be sent when the bot is back online.',
    );
  } else {
    _show(messenger, '$done. The message to the customer is queued.');
  }
}

/// Checks until the bot finishes, reports that it is offline, or
/// [giveUpAfter] passes; returns the last status.
Future<MessageStatus> _waitFor(
  CustomerMessageRepository repo,
  String id,
  Duration checkEvery,
  Duration giveUpAfter,
) async {
  // Counted, not timed, so it also ends under a test's fake clock.
  final waits = checkEvery == Duration.zero
      ? 0
      : giveUpAfter.inMicroseconds ~/ checkEvery.inMicroseconds;
  for (var i = 0; ; i++) {
    final status = await repo.status(id);
    if (status.isFinished || status.waitsForBot || i >= waits) return status;
    await Future<void>.delayed(checkEvery);
  }
}

void _show(
  ScaffoldMessengerState messenger,
  String text, {
  VoidCallback? onRetry,
}) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(text),
      duration: Duration(seconds: onRetry == null ? 4 : 10),
      action: onRetry == null
          ? null
          : SnackBarAction(label: 'Retry', onPressed: onRetry),
    ),
  );
