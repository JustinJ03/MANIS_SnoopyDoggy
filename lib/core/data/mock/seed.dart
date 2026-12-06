import '../../models/appointment.dart';
import '../../models/customer.dart';
import '../../models/enums.dart';
import '../../models/inventory_item.dart';
import '../../models/sale.dart';
import '../../models/service.dart';
import '../../utils/formatters.dart';

/// Test login for the mock AuthRepository only (not a real account).
const mockOwnerEmail = 'admin@gmail.com';
const mockOwnerPassword = 'admin';

const seedCustomers = [
  Customer(
    customerId: 'cus-1',
    whatsappPhone: '+60123456701',
    name: 'Aina Sofea',
    profile: CustomerProfile(
      allergyAlert: 'Acetone',
      preferredNailShape: 'Almond',
      treatmentNotes: 'Use acetone-free remover.',
    ),
  ),
  Customer(
    customerId: 'cus-2',
    whatsappPhone: '+60123456702',
    name: 'Tan Mei Ling',
    profile: CustomerProfile(preferredNailShape: 'Square'),
  ),
  Customer(
    customerId: 'cus-3',
    whatsappPhone: '+60123456703',
    name: 'Nurul Izzah',
    profile: CustomerProfile(
      allergyAlert: 'Latex',
      preferredNailShape: 'Coffin',
    ),
  ),
  Customer(
    customerId: 'cus-4',
    whatsappPhone: '+60123456704',
    name: 'Priya Raj',
    profile: CustomerProfile(preferredNailShape: 'Oval'),
  ),
  Customer(
    customerId: 'cus-5',
    whatsappPhone: '+60123456705',
    name: 'Sarah Lim',
  ),
];

List<Service> seedServices() => const [
  Service(
    serviceId: 'svc-1',
    name: 'Gel Manicure',
    serviceType: 'Gel',
    priceRm: 60,
    durationMax: 120,
  ),
  Service(
    serviceId: 'svc-2',
    name: 'Gel Pedicure',
    serviceType: 'Gel',
    priceRm: 70,
    durationMax: 120,
  ),
  Service(
    serviceId: 'svc-3',
    name: 'Acrylic Extensions',
    serviceType: 'Extensions',
    priceRm: 120,
    durationMax: 180,
  ),
  Service(
    serviceId: 'svc-4',
    name: 'Polygel Extensions',
    serviceType: 'Extensions',
    priceRm: 110,
    durationMax: 150,
  ),
  Service(
    serviceId: 'svc-5',
    name: 'Custom Nail Art',
    serviceType: 'Nail art',
    priceRm: 90,
    durationMax: 150,
  ),
  Service(
    serviceId: 'svc-6',
    name: 'French Tips',
    serviceType: 'Nail art',
    priceRm: 75,
    durationMax: 120,
    isActive: false,
  ),
];

/// Seeded around "today" in MYT so the demo always has a live schedule.
List<Appointment> seedAppointments([DateTime? now]) {
  final today = todayMyt(now);
  // MYT wall-clock → UTC.
  DateTime at(int dayOffset, int hour, [int minute = 0]) => DateTime.utc(
    today.year,
    today.month,
    today.day + dayOffset,
    hour - 8,
    minute,
  );
  Appointment a(
    String id,
    String customer,
    String service,
    DateTime start,
    int minutes,
    AppointmentStatus status,
    DepositStatus deposit,
  ) => Appointment(
    appointmentId: id,
    customerId: customer,
    serviceId: service,
    startAt: start,
    endAt: start.add(Duration(minutes: minutes)),
    status: status,
    depositStatus: deposit,
  );
  const p = AppointmentStatus.pending, c = AppointmentStatus.confirmed;
  const u = DepositStatus.unpaid, r = DepositStatus.received;
  // Deliberately out of time order, to exercise sorting.
  return [
    // An older visit with a design photo, for UI-06 history.
    Appointment(
      appointmentId: 'apt-8',
      customerId: 'cus-1',
      serviceId: 'svc-5',
      designId: 'des-1',
      startAt: at(-14, 11),
      endAt: at(-14, 11).add(const Duration(minutes: 150)),
      status: AppointmentStatus.completed,
      depositStatus: r,
    ),
    a('apt-3', 'cus-3', 'svc-3', at(0, 16), 180, c, r),
    a('apt-1', 'cus-1', 'svc-1', at(0, 10), 120, c, r),
    a('apt-2', 'cus-2', 'svc-5', at(0, 13), 150, p, u),
    a('apt-4', 'cus-4', 'svc-4', at(1, 11), 150, p, u),
    a('apt-5', 'cus-5', 'svc-1', at(1, 14), 120, p, u),
    a(
      'apt-6',
      'cus-2',
      'svc-2',
      at(-1, 10),
      120,
      AppointmentStatus.completed,
      r,
    ),
    a(
      'apt-7',
      'cus-4',
      'svc-1',
      at(-1, 14),
      120,
      AppointmentStatus.cancelled,
      u,
    ),
  ];
}

/// Sales for the seeded completed visits (apt-6, apt-8).
List<Sale> seedSales([DateTime? now]) {
  final today = todayMyt(now);
  DateTime at(int dayOffset, int hour) =>
      DateTime.utc(today.year, today.month, today.day + dayOffset, hour - 8);
  return [
    Sale(
      saleId: 'sale-1',
      appointmentId: 'apt-6',
      serviceType: 'Gel',
      amountRm: 70,
      soldAt: at(-1, 12),
    ),
    Sale(
      saleId: 'sale-2',
      appointmentId: 'apt-8',
      serviceType: 'Nail art',
      amountRm: 90,
      soldAt: at(-14, 13),
    ),
  ];
}

/// FR-07: each extension set uses one pack of tips.
const seedUsage = [
  ServiceItemUsage(serviceId: 'svc-3', itemId: 'inv-6', quantity: 1),
  ServiceItemUsage(serviceId: 'svc-4', itemId: 'inv-6', quantity: 1),
];

/// No image files ship with the mock; the profile shows the title instead.
const seedDesigns = [
  Design(
    designId: 'des-1',
    serviceId: 'svc-5',
    title: 'Sakura blossom',
    imageUrl: '',
  ),
];

List<InventoryItem> seedInventory() => const [
  InventoryItem(
    itemId: 'inv-1',
    name: 'Gel polish – Blush Pink',
    unit: 'bottle',
    quantity: 4,
    reorderLevel: 2,
  ),
  InventoryItem(
    itemId: 'inv-2',
    name: 'Gel polish – Wine Red',
    unit: 'bottle',
    quantity: 3,
    reorderLevel: 2,
  ),
  InventoryItem(
    itemId: 'inv-3',
    name: 'Base coat',
    unit: 'bottle',
    quantity: 2,
    reorderLevel: 2,
  ),
  InventoryItem(
    itemId: 'inv-4',
    name: 'Top coat',
    unit: 'bottle',
    quantity: 5,
    reorderLevel: 2,
  ),
  InventoryItem(
    itemId: 'inv-5',
    name: 'Acetone-free remover',
    unit: 'bottle',
    quantity: 0,
    reorderLevel: 1,
  ),
  InventoryItem(
    itemId: 'inv-6',
    name: 'Nail tips (coffin)',
    unit: 'pack',
    quantity: 6,
    reorderLevel: 2,
  ),
];
