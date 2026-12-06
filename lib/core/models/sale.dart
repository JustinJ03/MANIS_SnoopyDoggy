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
