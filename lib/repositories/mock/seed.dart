import '../../models/appointment.dart';
import '../../models/customer.dart';
import '../../models/enums.dart';
import '../../models/inventory_item.dart';
import '../../models/sale.dart';
import '../../models/service.dart';
import '../../core/utils/formatters.dart';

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
    serviceType: 'Manicure',
    priceRm: 60,
    durationMax: 120,
  ),
  Service(
    serviceId: 'svc-2',
    name: 'Gel Pedicure',
    serviceType: 'Pedicure',
    priceRm: 70,
    durationMax: 120,
  ),
  Service(
    serviceId: 'svc-3',
    name: 'Acrylic Extensions',
    serviceType: 'Manicure',
    priceRm: 120,
    durationMax: 180,
  ),
  Service(
    serviceId: 'svc-4',
    name: 'Polygel Extensions',
    serviceType: 'Manicure',
    priceRm: 110,
    durationMax: 150,
  ),
  Service(
    serviceId: 'svc-5',
    name: 'Custom Nail Art',
    serviceType: 'Manicure',
    priceRm: 90,
    durationMax: 150,
  ),
  Service(
    serviceId: 'svc-6',
    name: 'French Tips',
    serviceType: 'Manicure',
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
    // Asked the bot to cancel; waiting for the owner (UI-03).
    a(
      'apt-8',
      'cus-1',
      'svc-2',
      at(3, 11),
      120,
      AppointmentStatus.cancellationRequested,
      r,
    ),
    // Asked the bot to move to another day; waiting for the owner (UI-03).
    Appointment(
      appointmentId: 'apt-9',
      customerId: 'cus-3',
      serviceId: 'svc-4',
      startAt: at(2, 10, 30),
      endAt: at(2, 13),
      status: AppointmentStatus.rescheduleRequested,
      depositStatus: r,
      requestedStartAt: at(4, 18, 30),
      requestedEndAt: at(4, 21),
    ),
  ];
}

/// FR-07: each extension set uses one pack of tips.
const seedUsage = [
  ServiceItemUsage(serviceId: 'svc-3', itemId: 'inv-6', quantityUsed: 1),
  ServiceItemUsage(serviceId: 'svc-4', itemId: 'inv-6', quantityUsed: 1),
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

/// Paid sales on fixed days of this MYT month and last, for UI-08. apt-6 is
/// yesterday's completed booking; the rest stand in for older visits.
List<Sale> seedSales([DateTime? now]) {
  final month = mytMonthOf(now ?? DateTime.now());
  // MYT 3 PM on [day] of the month [monthOffset] from this one, as UTC.
  DateTime paid(int monthOffset, int day) =>
      DateTime.utc(month.year, month.month + monthOffset, day, 15 - 8);
  const tng = PaymentMethod.touchNGo, cash = PaymentMethod.cash;
  var n = 0;
  Sale s(String service, double amount, PaymentMethod m, DateTime at) => Sale(
    saleId: 'sale-${++n}',
    appointmentId: 'apt-old-$n',
    serviceId: service,
    amountRm: amount,
    paymentMethod: m,
    paidAt: at,
  );
  return [
    s('svc-1', 60, tng, paid(0, 1)),
    s('svc-3', 120, tng, paid(0, 1)),
    s('svc-1', 60, cash, paid(0, 2)),
    s('svc-5', 90, tng, paid(0, 3)),
    s('svc-2', 70, cash, paid(0, 4)),
    s('svc-4', 110, tng, paid(0, 4)),
    s('svc-1', 60, tng, paid(0, 5)),
    s('svc-3', 120, cash, paid(-1, 12)),
    s('svc-1', 60, tng, paid(-1, 20)),
  ];
}
