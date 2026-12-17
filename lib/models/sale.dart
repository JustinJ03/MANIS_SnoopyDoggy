import 'enums.dart';

/// A row of `public.sales`: the payment for one completed appointment.
class Sale {
  const Sale({
    required this.saleId,
    required this.appointmentId,
    required this.serviceId,
    required this.amountRm,
    required this.paymentMethod,
    required this.paidAt,
    this.image,
  });

  final String saleId, appointmentId;

  /// The appointment's service, falling back to `sales.service_type` (a
  /// service uuid despite its name). Null when neither resolves.
  final String? serviceId;
  final double amountRm;
  final PaymentMethod? paymentMethod;

  /// UTC.
  final DateTime paidAt;

  /// Public URL of the completed nail-art / receipt photo in Supabase Storage.
  final String? image;

  Map<String, Object?> toJson() => {
    'saleId': saleId,
    'appointmentId': appointmentId,
    'serviceId': serviceId,
    'amountRm': amountRm,
    'paymentMethod': paymentMethod?.name,
    'paidAt': paidAt.toUtc().toIso8601String(),
    'image': image,
  };

  factory Sale.fromJson(Map<String, dynamic> j) => Sale(
    saleId: j['saleId'] as String,
    appointmentId: j['appointmentId'] as String,
    serviceId: j['serviceId'] as String?,
    amountRm: (j['amountRm'] as num).toDouble(),
    paymentMethod: PaymentMethod.values
        .where((m) => m.name == j['paymentMethod'])
        .firstOrNull,
    paidAt: DateTime.parse(j['paidAt'] as String),
    image: j['image'] as String?,
  );
}

/// A row of `public.service_item_usage`: stock one visit of a service uses
/// (FR-07).
class ServiceItemUsage {
  const ServiceItemUsage({
    required this.serviceId,
    required this.itemId,
    required this.quantityUsed,
  });

  final String serviceId, itemId;
  final int quantityUsed;
}
