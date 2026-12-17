enum AppointmentStatus {
  pending('Pending'),
  confirmed('Confirmed'),
  completed('Completed'),
  cancelled('Cancelled'),

  /// The customer asked the WhatsApp bot to cancel a confirmed booking; the
  /// owner approves (→ Cancelled) or keeps it (→ Confirmed). Not in the
  /// `appointment_status` enum: `appointments.status` is `text`.
  cancellationRequested('Cancellation Requested'),

  /// The customer asked to move a confirmed booking to
  /// [Appointment.requestedStartAt]; the owner confirms (moves it, stays
  /// Confirmed) or rejects (→ Confirmed at the old time). UI only until
  /// backend #47 stores reschedule requests.
  rescheduleRequested('Reschedule Requested');

  const AppointmentStatus(this.label);

  /// Also the value stored in `appointments.status` (`appointment_status`).
  final String label;

  /// Parses `appointments.status`, case-insensitively; unknown → pending.
  /// Accepts spellings like `cancel_requested` or `Pending Cancellation`.
  static AppointmentStatus parse(Object? raw) {
    final s = raw?.toString().trim().toLowerCase() ?? '';
    if (s.contains('reschedul')) return rescheduleRequested;
    if (isCancellationRequest(s)) return cancellationRequested;
    return switch (s) {
      'confirmed' => confirmed,
      'completed' => completed,
      'cancelled' || 'canceled' => cancelled,
      _ => pending,
    };
  }

  static bool isCancellationRequest(String lower) =>
      lower.contains('cancel') &&
      (lower.contains('request') || lower.contains('pending'));

  /// Waiting for the owner on the Requests screen (UI-03).
  bool get needsOwner =>
      this == pending ||
      this == cancellationRequested ||
      this == rescheduleRequested;

  /// BR-01/BR-02: Pending and Confirmed both hold a slot against the daily
  /// cap; so does a cancellation or reschedule request until the owner
  /// decides.
  bool get holdsSlot =>
      this == pending ||
      this == confirmed ||
      this == cancellationRequested ||
      this == rescheduleRequested;

  /// BR-07: Pending → Confirmed → Completed; Pending/Confirmed → Cancelled.
  /// Confirmed → Cancellation/Reschedule Requested → Cancelled, or back to
  /// Confirmed. Completed and Cancelled are final.
  bool canMoveTo(AppointmentStatus next) => switch (this) {
    pending => next == confirmed || next == cancelled,
    confirmed =>
      next == completed ||
          next == cancelled ||
          next == cancellationRequested ||
          next == rescheduleRequested,
    cancellationRequested ||
    rescheduleRequested => next == cancelled || next == confirmed,
    completed || cancelled => false,
  };
}

/// Derived, not stored: `appointments` has no deposit column, so this comes
/// from the appointment status and its `deposit_proofs` rows.
enum DepositStatus {
  unpaid('Deposit unpaid'),
  proofUploaded('Deposit proof uploaded'),
  received('Deposit received');

  const DepositStatus(this.label);
  final String label;

  /// From `deposit_proofs.status` for the booking's latest proof.
  static DepositStatus fromProofStatus(Object? raw) =>
      switch (raw?.toString().trim().toLowerCase()) {
        null || '' || 'rejected' => unpaid,
        'approved' || 'verified' || 'accepted' || 'received' => received,
        _ => proofUploaded,
      };
}

/// `payment_method` enum, used by `sales.payment_method`.
enum PaymentMethod {
  touchNGo('Touch n Go eWallet'),
  cash('Cash');

  const PaymentMethod(this.label);
  final String label;

  /// Parses `sales.payment_method`; null when unrecognised.
  static PaymentMethod? parse(Object? raw) {
    final s = raw?.toString().toLowerCase() ?? '';
    if (s.contains('touch') || s.contains('tng')) return touchNGo;
    if (s.contains('cash')) return cash;
    return null;
  }
}

enum StockLevel {
  inStock('In stock'),
  low('Low stock'),
  out('Out of stock');

  const StockLevel(this.label);
  final String label;
}
