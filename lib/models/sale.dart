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
  });

  final String saleId, appointmentId;

  /// The appointment's service, falling back to `sales.service_type` (a
  /// service uuid despite its name). Null when neither resolves.
  final String? serviceId;
  final double amountRm;
  final PaymentMethod? paymentMethod;

  /// UTC.
  final DateTime paidAt;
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
