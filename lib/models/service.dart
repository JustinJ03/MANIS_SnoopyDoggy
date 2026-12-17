/// BR-03: every service takes 45–180 minutes.
const minDuration = 45, maxDuration = 180;

const serviceTypes = ['Manicure', 'Pedicure'];

class Service {
  const Service({
    required this.serviceId,
    required this.name,
    required this.serviceType,
    required this.priceRm,
    required this.durationMax,
    this.isActive = true,
  });

  final String serviceId, name, serviceType;
  final double priceRm;

  /// Minutes.
  final int durationMax;
  final bool isActive;

  /// On-device cache format (NFR-SUS-03), not the API's.
  Map<String, Object?> toJson() => {
    'service_id': serviceId,
    'name': name,
    'service_type': serviceType,
    'price_rm': priceRm,
    'duration_max': durationMax,
    'is_active': isActive,
  };

  factory Service.fromJson(Map<String, dynamic> j) => Service(
    serviceId: j['service_id'] as String,
    name: j['name'] as String,
    serviceType: j['service_type'] as String,
    priceRm: (j['price_rm'] as num).toDouble(),
    durationMax: j['duration_max'] as int,
    isActive: j['is_active'] as bool,
  );

  Service copyWith({
    String? name,
    String? serviceType,
    double? priceRm,
    int? durationMax,
    bool? isActive,
  }) => Service(
    serviceId: serviceId,
    name: name ?? this.name,
    serviceType: serviceType ?? this.serviceType,
    priceRm: priceRm ?? this.priceRm,
    durationMax: durationMax ?? this.durationMax,
    isActive: isActive ?? this.isActive,
  );
}

/// A row of `public.designs`: a portfolio photo for a service.
class Design {
  const Design({
    required this.designId,
    required this.serviceId,
    required this.gelPolishUsed,
    required this.colourCode,
    this.addOn,
    required this.imageUrl,
    required this.cloudinaryPublicId,
    this.isPublic = true,
    this.saleId,
  });

  final String designId, serviceId, gelPolishUsed, colourCode;
  final String? addOn;

  /// Set for a customer's nail result photo taken at Mark Completed.
  final String? saleId;
  final String imageUrl, cloudinaryPublicId;
  final bool isPublic;
}
