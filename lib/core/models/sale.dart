/// FR-12 / BR-10: one sale per completed appointment, grouped by serviceType.
class Sale {
  const Sale({
    required this.saleId,
    required this.appointmentId,
    required this.serviceType,
    required this.amountRm,
    required this.soldAt,
  });

  final String saleId, appointmentId, serviceType;
  final double amountRm;

  /// UTC, like every stored instant.
  final DateTime soldAt;
}

/// FR-07: stock one service uses up each time it is completed.
class ServiceItemUsage {
  const ServiceItemUsage({
    required this.serviceId,
    required this.itemId,
    required this.quantity,
  });

  final String serviceId, itemId;
  final int quantity;
}
