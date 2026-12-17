/// What MANIS asks the WhatsApp bot to tell a customer, as stored in
/// `customer_message_requests.event`. The bot sends it only while the
/// booking's status still matches.
enum CustomerMessageEvent {
  confirmed('confirmed'),
  rejected('rejected'),
  cancelled('cancelled'),
  cancellationApproved('cancellation_approved'),
  cancellationDeclined('cancellation_declined'),
  rescheduleApproved('reschedule_approved'),
  rescheduleDeclined('reschedule_declined');

  const CustomerMessageEvent(this.value);

  /// The `event` column value.
  final String value;
}

/// `customer_message_requests.status`.
enum MessageState {
  waiting,
  sending,
  sent,
  failed;

  static MessageState parse(Object? raw) => switch (raw?.toString()) {
    'sending' => sending,
    'sent' => sent,
    'failed' => failed,
    _ => waiting,
  };
}

/// One check of a message request.
class MessageStatus {
  const MessageStatus(this.state, [this.reason]);

  final MessageState state;

  /// Why it is waiting or failed, in the bot's words (e.g. `bot_off`).
  final String? reason;

  bool get isFinished =>
      state == MessageState.sent || state == MessageState.failed;

  /// The bot is off or WhatsApp is disconnected: it sends once it is back.
  bool get waitsForBot =>
      state == MessageState.waiting &&
      (reason == 'bot_off' || reason == 'whatsapp_offline');

  /// Sending again could work. Not when the booking changed or the
  /// appointment has started.
  bool get canRetry =>
      state == MessageState.failed &&
      reason != 'expired' &&
      reason != 'outdated';

  /// The failure reason for the owner.
  String get reasonText => switch (reason) {
    'no_contact' => 'there is no WhatsApp number for this customer',
    'not_owner' =>
      "this login isn't in the bot's OWNER_EMAILS setting, so it won't send "
          'for it',
    'unsure' =>
      "the bot couldn't confirm it was delivered. Check WhatsApp before "
          'trying again',
    'expired' => 'the appointment has started or the request was too old',
    'outdated' => 'the booking changed again before it was sent',
    'bot_off' => 'the bot is switched off',
    'whatsapp_offline' => 'WhatsApp is disconnected',
    'bad_receipt' => 'the receipt picture was unreadable',
    null || '' => 'the bot reported a problem',
    final other => 'the bot reported "$other"',
  };
}
