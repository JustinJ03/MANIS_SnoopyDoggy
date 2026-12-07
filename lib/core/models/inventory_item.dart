import 'enums.dart';

class InventoryItem {
  const InventoryItem({
    required this.itemId,
    required this.name,
    required this.unit,
    required this.quantity,
    required this.reorderLevel,
  });

  final String itemId, name, unit;
  final int quantity, reorderLevel;

  /// FR-08 / BR-13: low when quantity ≤ reorderLevel.
  StockLevel get level => quantity <= 0
      ? StockLevel.out
      : quantity <= reorderLevel
      ? StockLevel.low
      : StockLevel.inStock;

  /// On-device cache format (NFR-SUS-03), not the API's.
  Map<String, Object?> toJson() => {
    'item_id': itemId,
    'name': name,
    'unit': unit,
    'quantity': quantity,
    'reorder_level': reorderLevel,
  };

  factory InventoryItem.fromJson(Map<String, dynamic> j) => InventoryItem(
    itemId: j['item_id'] as String,
    name: j['name'] as String,
    unit: j['unit'] as String,
    quantity: j['quantity'] as int,
    reorderLevel: j['reorder_level'] as int,
  );

  InventoryItem copyWith({int? quantity, int? reorderLevel}) => InventoryItem(
    itemId: itemId,
    name: name,
    unit: unit,
    quantity: quantity ?? this.quantity,
    reorderLevel: reorderLevel ?? this.reorderLevel,
  );
}
