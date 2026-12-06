import 'models.dart';

/// Persistence abstraction for services, designs, customers, and appointments.
abstract interface class BookingStore {
  Future<List<ServiceItem>> listActiveServices();
  Future<ServiceItem?> findServiceById(String serviceId);

  Future<List<DesignItem>> listPublicDesigns({String? serviceId});
  Future<DesignItem?> findDesignById(String designId);

  Future<Customer> upsertCustomerByPhone({
    required String whatsappPhone,
    required String name,
    String? preferredNailShape,
  });
  Future<Customer?> findCustomerByPhone(String whatsappPhone);
  Future<Customer?> findCustomerById(String customerId);

  Future<List<Appointment>> listAppointments();
  Future<List<Appointment>> listAppointmentsForMytDay(DateTime mytDate);
  Future<List<Appointment>> listAppointmentsByCustomerId(String customerId);
  Future<Appointment?> findAppointmentById(String appointmentId);
  Future<Appointment> insertAppointment(Appointment appointment);
  Future<Appointment> updateAppointment(Appointment appointment);

  Future<List<InventoryItem>> listInventoryItems();
  Future<InventoryItem?> findInventoryItemById(String itemId);
  Future<InventoryItem> upsertInventoryItem(InventoryItem item);

  Future<List<NotificationRecord>> listNotifications();
  Future<bool> hasSentNotification({
    required String appointmentId,
    required NotificationType type,
    required NotificationChannel channel,
  });
  Future<NotificationRecord> insertNotification(NotificationRecord record);
}

/// Thread-safe in-memory store seeded with MANIS services and public designs.
class InMemoryBookingStore implements BookingStore {
  InMemoryBookingStore({
    List<ServiceItem>? services,
    List<DesignItem>? designs,
    List<Customer>? customers,
    List<Appointment>? appointments,
    List<InventoryItem>? inventoryItems,
    List<NotificationRecord>? notifications,
  }) : _services = List.of(services ?? _defaultServices()),
       _designs = List.of(designs ?? _defaultDesigns()),
       _customers = {
         for (final c in customers ?? <Customer>[]) c.customerId: c,
       },
       _appointments = {
         for (final a in appointments ?? <Appointment>[]) a.appointmentId: a,
       },
       _inventory = {
         for (final i in inventoryItems ?? _defaultInventory()) i.itemId: i,
       },
       _notifications = List.of(notifications ?? <NotificationRecord>[]);

  final List<ServiceItem> _services;
  final List<DesignItem> _designs;
  final Map<String, Customer> _customers;
  final Map<String, Appointment> _appointments;
  final Map<String, InventoryItem> _inventory;
  final List<NotificationRecord> _notifications;
  int _seq = 100;

  String _nextId(String prefix) => '$prefix-${++_seq}';

  @override
  Future<List<ServiceItem>> listActiveServices() async => [
    for (final s in _services)
      if (s.isActive) s,
  ];

  @override
  Future<ServiceItem?> findServiceById(String serviceId) async {
    for (final s in _services) {
      if (s.serviceId == serviceId) return s;
    }
    return null;
  }

  @override
  Future<List<DesignItem>> listPublicDesigns({String? serviceId}) async => [
    for (final d in _designs)
      if (d.isPublic && (serviceId == null || d.serviceId == serviceId)) d,
  ];

  @override
  Future<DesignItem?> findDesignById(String designId) async {
    for (final d in _designs) {
      if (d.designId == designId) return d;
    }
    return null;
  }

  @override
  Future<Customer> upsertCustomerByPhone({
    required String whatsappPhone,
    required String name,
    String? preferredNailShape,
  }) async {
    final normalized = normalizePhone(whatsappPhone);
    final existing = await findCustomerByPhone(normalized);
    if (existing != null) {
      final updated = existing.copyWith(
        name: name.trim().isEmpty ? existing.name : name.trim(),
        profile: preferredNailShape != null
            ? existing.profile.copyWith(preferredNailShape: preferredNailShape)
            : existing.profile,
      );
      _customers[updated.customerId] = updated;
      return updated;
    }

    final created = Customer(
      customerId: _nextId('cust'),
      whatsappPhone: normalized,
      name: name.trim().isEmpty ? normalized : name.trim(),
      profile: CustomerProfile(preferredNailShape: preferredNailShape),
    );
    _customers[created.customerId] = created;
    return created;
  }

  @override
  Future<Customer?> findCustomerByPhone(String whatsappPhone) async {
    final normalized = normalizePhone(whatsappPhone);
    for (final c in _customers.values) {
      if (normalizePhone(c.whatsappPhone) == normalized) return c;
    }
    return null;
  }

  @override
  Future<Customer?> findCustomerById(String customerId) async =>
      _customers[customerId];

  @override
  Future<List<Appointment>> listAppointments() async =>
      [..._appointments.values]..sort((a, b) => a.startAt.compareTo(b.startAt));

  @override
  Future<List<Appointment>> listAppointmentsForMytDay(DateTime mytDate) async {
    return [
      for (final a in _appointments.values)
        if (isSameMytDay(a.startAt, mytDate)) a,
    ]..sort((a, b) => a.startAt.compareTo(b.startAt));
  }

  @override
  Future<List<Appointment>> listAppointmentsByCustomerId(
    String customerId,
  ) async => [
    for (final a in _appointments.values)
      if (a.customerId == customerId) a,
  ]..sort((a, b) => a.startAt.compareTo(b.startAt));

  @override
  Future<Appointment?> findAppointmentById(String appointmentId) async =>
      _appointments[appointmentId];

  @override
  Future<Appointment> insertAppointment(Appointment appointment) async {
    final id = appointment.appointmentId.isEmpty
        ? _nextId('apt')
        : appointment.appointmentId;
    final stored = Appointment(
      appointmentId: id,
      customerId: appointment.customerId,
      serviceId: appointment.serviceId,
      designId: appointment.designId,
      startAt: appointment.startAt,
      endAt: appointment.endAt,
      status: appointment.status,
      depositStatus: appointment.depositStatus,
      createdAt: appointment.createdAt,
      approvedAt: appointment.approvedAt,
      cancellationReason: appointment.cancellationReason,
      rescheduleRequested: appointment.rescheduleRequested,
      rescheduleNote: appointment.rescheduleNote,
    );
    _appointments[id] = stored;
    return stored;
  }

  @override
  Future<Appointment> updateAppointment(Appointment appointment) async {
    _appointments[appointment.appointmentId] = appointment;
    return appointment;
  }

  @override
  Future<List<InventoryItem>> listInventoryItems() async =>
      [..._inventory.values]..sort((a, b) => a.name.compareTo(b.name));

  @override
  Future<InventoryItem?> findInventoryItemById(String itemId) async =>
      _inventory[itemId];

  @override
  Future<InventoryItem> upsertInventoryItem(InventoryItem item) async {
    final id = item.itemId.isEmpty ? _nextId('inv') : item.itemId;
    final existing = _inventory[id];
    // Clear alert flag automatically once restocked above reorderLevel.
    final alertSent = item.quantity > item.reorderLevel
        ? false
        : (item.lowStockAlertSent || (existing?.lowStockAlertSent ?? false));
    final stored = InventoryItem(
      itemId: id,
      name: item.name,
      unit: item.unit,
      quantity: item.quantity,
      reorderLevel: item.reorderLevel,
      lowStockAlertSent: alertSent,
    );
    _inventory[id] = stored;
    return stored;
  }

  @override
  Future<List<NotificationRecord>> listNotifications() async =>
      List.unmodifiable(_notifications);

  @override
  Future<bool> hasSentNotification({
    required String appointmentId,
    required NotificationType type,
    required NotificationChannel channel,
  }) async => _notifications.any(
    (n) =>
        n.appointmentId == appointmentId &&
        n.type == type &&
        n.channel == channel &&
        n.sentAt != null &&
        n.delivered,
  );

  @override
  Future<NotificationRecord> insertNotification(
    NotificationRecord record,
  ) async {
    final id = record.notificationId.isEmpty
        ? _nextId('notif')
        : record.notificationId;
    final stored = NotificationRecord(
      notificationId: id,
      customerId: record.customerId,
      appointmentId: record.appointmentId,
      itemId: record.itemId,
      type: record.type,
      channel: record.channel,
      scheduledAt: record.scheduledAt,
      sentAt: record.sentAt,
      recipient: record.recipient,
      body: record.body,
      delivered: record.delivered,
      error: record.error,
    );
    _notifications.add(stored);
    return stored;
  }

  static String normalizePhone(String raw) =>
      raw.replaceAll(RegExp(r'[^0-9+]'), '');

  static bool isSameMytDay(DateTime utcA, DateTime mytDay) {
    final a = utcA.toUtc().add(const Duration(hours: 8));
    return a.year == mytDay.year &&
        a.month == mytDay.month &&
        a.day == mytDay.day;
  }

  static List<ServiceItem> _defaultServices() => const [
    ServiceItem(
      serviceId: 'svc-gel-classic',
      name: 'Classic Gel Manicure',
      serviceType: 'Gel',
      priceRm: 85,
      durationMax: 120,
      isActive: true,
    ),
    ServiceItem(
      serviceId: 'svc-gel-art',
      name: 'Custom Nail Art Set',
      serviceType: 'Nail art',
      priceRm: 140,
      durationMax: 150,
      isActive: true,
    ),
    ServiceItem(
      serviceId: 'svc-ext-full',
      name: 'Soft Gel Extensions',
      serviceType: 'Extensions',
      priceRm: 180,
      durationMax: 180,
      isActive: true,
    ),
    ServiceItem(
      serviceId: 'svc-archived',
      name: 'Seasonal Express Polish',
      serviceType: 'Gel',
      priceRm: 55,
      durationMax: 120,
      isActive: false,
    ),
  ];

  static List<DesignItem> _defaultDesigns() => const [
    DesignItem(
      designId: 'dsn-blush-french',
      serviceId: 'svc-gel-classic',
      title: 'Blush Micro-French',
      imageUrl: 'https://manis.example/designs/blush-french.jpg',
      isPublic: true,
    ),
    DesignItem(
      designId: 'dsn-chrome-pearl',
      serviceId: 'svc-gel-art',
      title: 'Glazed Pearl Chrome',
      imageUrl: 'https://manis.example/designs/chrome-pearl.jpg',
      isPublic: true,
    ),
    DesignItem(
      designId: 'dsn-cat-eye',
      serviceId: 'svc-ext-full',
      title: 'Velvet Cat-Eye',
      imageUrl: 'https://manis.example/designs/cat-eye.jpg',
      isPublic: true,
    ),
    DesignItem(
      designId: 'dsn-private-draft',
      serviceId: 'svc-gel-art',
      title: 'Internal Draft Design',
      imageUrl: 'https://manis.example/designs/draft.jpg',
      isPublic: false,
    ),
  ];

  static List<InventoryItem> _defaultInventory() => const [
    InventoryItem(
      itemId: 'inv-top-coat',
      name: 'No-Wipe Top Coat',
      unit: 'bottle',
      quantity: 8,
      reorderLevel: 3,
    ),
    InventoryItem(
      itemId: 'inv-builder-gel',
      name: 'Builder Gel Clear',
      unit: 'jar',
      quantity: 4,
      reorderLevel: 2,
    ),
  ];
}
