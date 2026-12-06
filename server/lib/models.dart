// Domain models for the MANIS Dart Shelf booking & WhatsApp server.

const int dailyBookingCap = 5;
const int minServiceDurationMinutes = 120;
const int maxServiceDurationMinutes = 180;
const int depositAmountRm = 15;

enum AppointmentStatus {
  pending('Pending'),
  confirmed('Confirmed'),
  completed('Completed'),
  cancelled('Cancelled');

  const AppointmentStatus(this.label);
  final String label;

  bool get holdsDailyCap => this == pending || this == confirmed;
  bool get blocksTimeSlot => this == confirmed;

  bool canMoveTo(AppointmentStatus next) => switch (this) {
    pending => next == confirmed || next == cancelled,
    confirmed => next == completed || next == cancelled,
    completed || cancelled => false,
  };
}

enum DepositStatus {
  unpaid('Deposit unpaid'),
  received('Deposit received');

  const DepositStatus(this.label);
  final String label;
}

class ServiceItem {
  const ServiceItem({
    required this.serviceId,
    required this.name,
    required this.serviceType,
    required this.priceRm,
    required this.durationMax,
    this.isActive = true,
  });

  final String serviceId;
  final String name;
  final String serviceType;
  final double priceRm;
  final int durationMax;
  final bool isActive;

  Map<String, Object?> toJson() => {
    'service_id': serviceId,
    'name': name,
    'service_type': serviceType,
    'price_rm': priceRm,
    'duration_max': durationMax,
    'is_active': isActive,
  };
}

class DesignItem {
  const DesignItem({
    required this.designId,
    required this.serviceId,
    required this.title,
    required this.imageUrl,
    this.isPublic = true,
  });

  final String designId;
  final String serviceId;
  final String title;
  final String imageUrl;
  final bool isPublic;

  Map<String, Object?> toJson() => {
    'design_id': designId,
    'service_id': serviceId,
    'title': title,
    'image_url': imageUrl,
    'is_public': isPublic,
  };
}

class CustomerProfile {
  const CustomerProfile({
    this.allergyAlert,
    this.preferredNailShape,
    this.treatmentNotes,
  });

  final String? allergyAlert;
  final String? preferredNailShape;
  final String? treatmentNotes;

  CustomerProfile copyWith({
    String? allergyAlert,
    String? preferredNailShape,
    String? treatmentNotes,
  }) => CustomerProfile(
    allergyAlert: allergyAlert ?? this.allergyAlert,
    preferredNailShape: preferredNailShape ?? this.preferredNailShape,
    treatmentNotes: treatmentNotes ?? this.treatmentNotes,
  );

  /// BR-14: Strictly omits allergy_alert and treatment_notes from bot responses.
  Map<String, Object?> toBotSafeJson() => {
    'preferred_nail_shape': preferredNailShape,
  };
}

class Customer {
  const Customer({
    required this.customerId,
    required this.whatsappPhone,
    required this.name,
    this.profile = const CustomerProfile(),
  });

  final String customerId;
  final String whatsappPhone;
  final String name;
  final CustomerProfile profile;

  Customer copyWith({String? name, CustomerProfile? profile}) => Customer(
    customerId: customerId,
    whatsappPhone: whatsappPhone,
    name: name ?? this.name,
    profile: profile ?? this.profile,
  );

  /// BR-14: Strictly omits allergy_alert and treatment_notes from bot responses.
  Map<String, Object?> toBotSafeJson() => {
    'customer_id': customerId,
    'whatsapp_phone': whatsappPhone,
    'name': name,
    'profile': profile.toBotSafeJson(),
  };
}

class Appointment {
  const Appointment({
    required this.appointmentId,
    required this.customerId,
    required this.serviceId,
    this.designId,
    required this.startAt,
    required this.endAt,
    required this.status,
    required this.depositStatus,
    required this.createdAt,
    this.approvedAt,
    this.cancellationReason,
    this.rescheduleRequested = false,
    this.rescheduleNote,
  });

  final String appointmentId;
  final String customerId;
  final String serviceId;
  final String? designId;
  final DateTime startAt;
  final DateTime endAt;
  final AppointmentStatus status;
  final DepositStatus depositStatus;
  final DateTime createdAt;
  final DateTime? approvedAt;
  final String? cancellationReason;
  final bool rescheduleRequested;
  final String? rescheduleNote;

  Appointment copyWith({
    AppointmentStatus? status,
    DepositStatus? depositStatus,
    DateTime? approvedAt,
    String? cancellationReason,
    bool? rescheduleRequested,
    String? rescheduleNote,
  }) => Appointment(
    appointmentId: appointmentId,
    customerId: customerId,
    serviceId: serviceId,
    designId: designId,
    startAt: startAt,
    endAt: endAt,
    status: status ?? this.status,
    depositStatus: depositStatus ?? this.depositStatus,
    createdAt: createdAt,
    approvedAt: approvedAt ?? this.approvedAt,
    cancellationReason: cancellationReason ?? this.cancellationReason,
    rescheduleRequested: rescheduleRequested ?? this.rescheduleRequested,
    rescheduleNote: rescheduleNote ?? this.rescheduleNote,
  );

  Map<String, Object?> toJson() => {
    'appointment_id': appointmentId,
    'customer_id': customerId,
    'service_id': serviceId,
    'design_id': designId,
    'start_at': startAt.toUtc().toIso8601String(),
    'end_at': endAt.toUtc().toIso8601String(),
    'status': status.name,
    'deposit_status': depositStatus.name,
    'created_at': createdAt.toUtc().toIso8601String(),
    'approved_at': approvedAt?.toUtc().toIso8601String(),
    'cancellation_reason': cancellationReason,
    'reschedule_requested': rescheduleRequested,
    'reschedule_note': rescheduleNote,
  };
}

class TimeSlot {
  const TimeSlot({required this.startAt, required this.endAt});

  final DateTime startAt;
  final DateTime endAt;

  Map<String, Object?> toJson() => {
    'start_at_utc': startAt.toUtc().toIso8601String(),
    'end_at_utc': endAt.toUtc().toIso8601String(),
    'start_myt': _formatMyt(startAt),
    'end_myt': _formatMyt(endAt),
  };

  static String _formatMyt(DateTime dt) {
    final myt = dt.toUtc().add(const Duration(hours: 8));
    final hh = myt.hour.toString().padLeft(2, '0');
    final mm = myt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
}

/// Matches `notifications_type_check` ('reminder' | 'low_stock').
enum NotificationType {
  reminder('reminder'),
  lowStock('low_stock');

  const NotificationType(this.dbValue);
  final String dbValue;
}

/// Matches `notifications_channel_check` ('WhatsApp' | 'push' | 'email').
enum NotificationChannel {
  whatsapp('WhatsApp'),
  push('push'),
  email('email');

  const NotificationChannel(this.dbValue);
  final String dbValue;
}

/// Maps to `public.notifications`.
class NotificationRecord {
  const NotificationRecord({
    required this.notificationId,
    this.customerId,
    this.appointmentId,
    this.itemId,
    required this.type,
    required this.channel,
    this.scheduledAt,
    this.sentAt,
    this.recipient,
    this.body,
    this.delivered = true,
    this.error,
  });

  final String notificationId;
  final String? customerId;
  final String? appointmentId;
  final String? itemId;
  final NotificationType type;
  final NotificationChannel channel;
  final DateTime? scheduledAt;
  final DateTime? sentAt;
  final String? recipient;
  final String? body;
  final bool delivered;
  final String? error;

  Map<String, Object?> toJson() => {
    'notification_id': notificationId,
    'customer_id': customerId,
    'appointment_id': appointmentId,
    'item_id': itemId,
    'type': type.dbValue,
    'channel': channel.dbValue,
    'scheduled_at': scheduledAt?.toUtc().toIso8601String(),
    'sent_at': sentAt?.toUtc().toIso8601String(),
    'recipient': recipient,
    'body': body,
    'delivered': delivered,
    'error': error,
  };
}

/// Maps to `public.inventory_items` with in-memory cycle alert tracking.
class InventoryItem {
  const InventoryItem({
    required this.itemId,
    required this.name,
    required this.unit,
    required this.quantity,
    required this.reorderLevel,
    this.lowStockAlertSent = false,
  });

  final String itemId;
  final String name;
  final String unit;
  final int quantity;
  final int reorderLevel;
  final bool lowStockAlertSent;

  /// FR-08 / BR-13: low when quantity <= reorderLevel.
  bool get isLowStock => quantity <= reorderLevel;

  InventoryItem copyWith({
    String? name,
    String? unit,
    int? quantity,
    int? reorderLevel,
    bool? lowStockAlertSent,
  }) => InventoryItem(
    itemId: itemId,
    name: name ?? this.name,
    unit: unit ?? this.unit,
    quantity: quantity ?? this.quantity,
    reorderLevel: reorderLevel ?? this.reorderLevel,
    lowStockAlertSent: lowStockAlertSent ?? this.lowStockAlertSent,
  );

  Map<String, Object?> toJson() => {
    'item_id': itemId,
    'name': name,
    'unit': unit,
    'quantity': quantity,
    'reorder_level': reorderLevel,
    'is_low_stock': isLowStock,
    'low_stock_alert_sent': lowStockAlertSent,
  };
}
