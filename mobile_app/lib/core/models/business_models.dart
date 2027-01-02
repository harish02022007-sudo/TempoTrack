enum TripStatus { planned, inProgress, completed, cancelled }

enum PaymentMethod { cash, upi, bankTransfer, other }

enum SyncStatus { synced, pending, conflict, failed }

enum LocationType { company, house, shop, warehouse }

enum CustomerType { individual, business }

enum TripCategory {
  industrialGoods,
  houseShifting,
  furnitureDelivery,
  commercialDelivery,
  warehouseTransport,
  other,
}

extension LocationTypeX on LocationType {
  String get label => switch (this) {
        LocationType.company => 'Company / Factory',
        LocationType.house => 'House / Residence',
        LocationType.shop => 'Shop / Commercial',
        LocationType.warehouse => 'Warehouse / Other',
      };

  String get shortLabel => switch (this) {
        LocationType.company => 'FACTORY',
        LocationType.house => 'HOUSE',
        LocationType.shop => 'SHOP',
        LocationType.warehouse => 'WAREHOUSE',
      };

  String labelLocalized(bool isTamil) => !isTamil
      ? label
      : switch (this) {
          LocationType.company => 'நிறுவனம் / தொழிற்சாலை',
          LocationType.house => 'வீடு / குடியிருப்பு',
          LocationType.shop => 'கடை / வணிகம்',
          LocationType.warehouse => 'கிடங்கு / மற்றவை',
        };
}

extension TripCategoryX on TripCategory {
  String get label => switch (this) {
        TripCategory.industrialGoods => 'Industrial Goods Transport',
        TripCategory.houseShifting => 'House Shifting',
        TripCategory.furnitureDelivery => 'Furniture Delivery',
        TripCategory.commercialDelivery => 'Commercial Delivery',
        TripCategory.warehouseTransport => 'Warehouse Transport',
        TripCategory.other => 'Other',
      };

  String labelLocalized(bool isTamil) => !isTamil
      ? label
      : switch (this) {
          TripCategory.industrialGoods => 'தொழிற்சாலை சரக்கு போக்குவரத்து',
          TripCategory.houseShifting => 'வீடு மாற்றம்',
          TripCategory.furnitureDelivery => 'மரச்சாமான்கள் விநியோகம்',
          TripCategory.commercialDelivery => 'வணிக விநியோகம்',
          TripCategory.warehouseTransport => 'கிடங்கு போக்குவரத்து',
          TripCategory.other => 'மற்றவை',
        };
}

class CustomerRecord {
  final String id;
  final CustomerType customerType;
  final String customerName;
  final String phone;
  final String address;
  final String notes;
  final int version;
  final SyncStatus syncStatus;
  final DateTime? deletedAt;

  const CustomerRecord({
    required this.id,
    this.customerType = CustomerType.individual,
    required this.customerName,
    this.phone = '',
    this.address = '',
    this.notes = '',
    this.version = 1,
    this.syncStatus = SyncStatus.pending,
    this.deletedAt,
  });

  CustomerRecord copyWith({
    CustomerType? customerType,
    String? customerName,
    String? phone,
    String? address,
    String? notes,
    int? version,
    SyncStatus? syncStatus,
    DateTime? deletedAt,
  }) =>
      CustomerRecord(
        id: id,
        customerType: customerType ?? this.customerType,
        customerName: customerName ?? this.customerName,
        phone: phone ?? this.phone,
        address: address ?? this.address,
        notes: notes ?? this.notes,
        version: version ?? this.version,
        syncStatus: syncStatus ?? this.syncStatus,
        deletedAt: deletedAt ?? this.deletedAt,
      );
}

extension TripStatusX on TripStatus {
  String get label => switch (this) {
        TripStatus.planned => 'Planned',
        TripStatus.inProgress => 'In Progress',
        TripStatus.completed => 'Completed',
        TripStatus.cancelled => 'Cancelled',
      };

  String labelLocalized(bool isTamil) => !isTamil
      ? label
      : switch (this) {
          TripStatus.planned => 'திட்டமிடப்பட்டது',
          TripStatus.inProgress => 'நடைபெறுகிறது',
          TripStatus.completed => 'முடிந்தது',
          TripStatus.cancelled => 'ரத்து',
        };
}

extension PaymentMethodX on PaymentMethod {
  String get label => switch (this) {
        PaymentMethod.cash => 'Cash',
        PaymentMethod.upi => 'UPI',
        PaymentMethod.bankTransfer => 'Bank Transfer',
        PaymentMethod.other => 'Other',
      };

  String labelLocalized(bool isTamil) => !isTamil
      ? label
      : switch (this) {
          PaymentMethod.cash => 'ரொக்கம்',
          PaymentMethod.upi => 'UPI',
          PaymentMethod.bankTransfer => 'வங்கி பரிமாற்றம்',
          PaymentMethod.other => 'மற்றவை',
        };
}

class TripItem {
  final String id;
  final String itemName;
  final double quantity;
  final String unit;

  const TripItem({
    required this.id,
    required this.itemName,
    required this.quantity,
    required this.unit,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'item_name': itemName,
        'quantity': quantity,
        'unit': unit,
      };
}

class TripRecord {
  final String id;
  final String tripCode;
  final DateTime tripDate;
  final DateTime? plannedAt;
  final TripCategory tripCategory;
  final String pickupCompanyId;
  final String pickupCompanyName;
  final LocationType pickupLocationType;
  final String? pickupCustomerId;
  final String pickupAddress;
  final String pickupContactName;
  final String pickupPhone;
  final String destinationCompanyId;
  final String destinationCompanyName;
  final LocationType destinationLocationType;
  final String? destinationCustomerId;
  final String destinationAddress;
  final String destinationContactName;
  final String destinationPhone;
  final List<TripItem> items;
  final double distanceKm;
  final double baseCharge;
  final double additionalCharge;
  final TripStatus status;
  final String notes;
  final int version;
  final SyncStatus syncStatus;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  const TripRecord({
    required this.id,
    required this.tripCode,
    required this.tripDate,
    this.plannedAt,
    this.tripCategory = TripCategory.industrialGoods,
    required this.pickupCompanyId,
    required this.pickupCompanyName,
    this.pickupLocationType = LocationType.company,
    this.pickupCustomerId,
    this.pickupAddress = '',
    this.pickupContactName = '',
    this.pickupPhone = '',
    required this.destinationCompanyId,
    required this.destinationCompanyName,
    this.destinationLocationType = LocationType.company,
    this.destinationCustomerId,
    this.destinationAddress = '',
    this.destinationContactName = '',
    this.destinationPhone = '',
    required this.items,
    required this.distanceKm,
    required this.baseCharge,
    this.additionalCharge = 0,
    this.status = TripStatus.completed,
    this.notes = '',
    this.version = 1,
    this.syncStatus = SyncStatus.pending,
    required this.updatedAt,
    this.deletedAt,
  });

  double get totalRevenue => baseCharge + additionalCharge;

  TripRecord copyWith({
    DateTime? plannedAt,
    TripStatus? status,
    double? baseCharge,
    double? additionalCharge,
    List<TripItem>? items,
    double? distanceKm,
    String? notes,
    int? version,
    SyncStatus? syncStatus,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) =>
      TripRecord(
        id: id,
        tripCode: tripCode,
        tripDate: tripDate,
        plannedAt: plannedAt ?? this.plannedAt,
        tripCategory: tripCategory,
        pickupCompanyId: pickupCompanyId,
        pickupCompanyName: pickupCompanyName,
        pickupLocationType: pickupLocationType,
        pickupCustomerId: pickupCustomerId,
        pickupAddress: pickupAddress,
        pickupContactName: pickupContactName,
        pickupPhone: pickupPhone,
        destinationCompanyId: destinationCompanyId,
        destinationCompanyName: destinationCompanyName,
        destinationLocationType: destinationLocationType,
        destinationCustomerId: destinationCustomerId,
        destinationAddress: destinationAddress,
        destinationContactName: destinationContactName,
        destinationPhone: destinationPhone,
        items: items ?? this.items,
        distanceKm: distanceKm ?? this.distanceKm,
        baseCharge: baseCharge ?? this.baseCharge,
        additionalCharge: additionalCharge ?? this.additionalCharge,
        status: status ?? this.status,
        notes: notes ?? this.notes,
        version: version ?? this.version,
        syncStatus: syncStatus ?? this.syncStatus,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt ?? this.deletedAt,
      );
}

class CompanyRecord {
  final String id;
  final String name;
  final String contactPerson;
  final String phone;
  final String location;
  final int version;
  final SyncStatus syncStatus;
  final DateTime? deletedAt;

  const CompanyRecord({
    required this.id,
    required this.name,
    required this.contactPerson,
    required this.phone,
    required this.location,
    this.version = 1,
    this.syncStatus = SyncStatus.pending,
    this.deletedAt,
  });

  CompanyRecord copyWith({
    String? name,
    String? contactPerson,
    String? phone,
    String? location,
    int? version,
    SyncStatus? syncStatus,
    DateTime? deletedAt,
  }) =>
      CompanyRecord(
        id: id,
        name: name ?? this.name,
        contactPerson: contactPerson ?? this.contactPerson,
        phone: phone ?? this.phone,
        location: location ?? this.location,
        version: version ?? this.version,
        syncStatus: syncStatus ?? this.syncStatus,
        deletedAt: deletedAt ?? this.deletedAt,
      );
}

class PaymentRecord {
  final String id;
  final String tripId;
  final String tripCode;
  final String companyId;
  final String companyName;
  final DateTime paymentDate;
  final double amount;
  final PaymentMethod method;
  final String referenceNo;
  final int version;
  final SyncStatus syncStatus;
  final DateTime? deletedAt;

  const PaymentRecord({
    required this.id,
    required this.tripId,
    required this.tripCode,
    required this.companyId,
    required this.companyName,
    required this.paymentDate,
    required this.amount,
    required this.method,
    this.referenceNo = '',
    this.version = 1,
    this.syncStatus = SyncStatus.pending,
    this.deletedAt,
  });

  PaymentRecord copyWith({
    int? version,
    SyncStatus? syncStatus,
    DateTime? deletedAt,
  }) =>
      PaymentRecord(
        id: id,
        tripId: tripId,
        tripCode: tripCode,
        companyId: companyId,
        companyName: companyName,
        paymentDate: paymentDate,
        amount: amount,
        method: method,
        referenceNo: referenceNo,
        version: version ?? this.version,
        syncStatus: syncStatus ?? this.syncStatus,
        deletedAt: deletedAt ?? this.deletedAt,
      );
}

class FuelRecord {
  final String id;
  final DateTime purchaseDate;
  final String fuelStation;
  final double litres;
  final double pricePerLitre;
  final double? odometerReading;
  final PaymentMethod method;
  final int version;
  final SyncStatus syncStatus;
  final DateTime? deletedAt;

  const FuelRecord({
    required this.id,
    required this.purchaseDate,
    required this.fuelStation,
    required this.litres,
    required this.pricePerLitre,
    this.odometerReading,
    this.method = PaymentMethod.cash,
    this.version = 1,
    this.syncStatus = SyncStatus.pending,
    this.deletedAt,
  });

  double get totalAmount =>
      double.parse((litres * pricePerLitre).toStringAsFixed(2));

  FuelRecord copyWith({
    int? version,
    SyncStatus? syncStatus,
    DateTime? deletedAt,
  }) =>
      FuelRecord(
        id: id,
        purchaseDate: purchaseDate,
        fuelStation: fuelStation,
        litres: litres,
        pricePerLitre: pricePerLitre,
        odometerReading: odometerReading,
        method: method,
        version: version ?? this.version,
        syncStatus: syncStatus ?? this.syncStatus,
        deletedAt: deletedAt ?? this.deletedAt,
      );
}

class ExpenseRecord {
  final String id;
  final DateTime expenseDate;
  final String category;
  final String description;
  final String vendor;
  final double amount;
  final PaymentMethod method;
  final int version;
  final SyncStatus syncStatus;
  final DateTime? deletedAt;

  const ExpenseRecord({
    required this.id,
    required this.expenseDate,
    required this.category,
    required this.description,
    required this.vendor,
    required this.amount,
    this.method = PaymentMethod.cash,
    this.version = 1,
    this.syncStatus = SyncStatus.pending,
    this.deletedAt,
  });

  ExpenseRecord copyWith({
    int? version,
    SyncStatus? syncStatus,
    DateTime? deletedAt,
  }) =>
      ExpenseRecord(
        id: id,
        expenseDate: expenseDate,
        category: category,
        description: description,
        vendor: vendor,
        amount: amount,
        method: method,
        version: version ?? this.version,
        syncStatus: syncStatus ?? this.syncStatus,
        deletedAt: deletedAt ?? this.deletedAt,
      );
}

class SyncOutboxItem {
  final String id;
  final String entityType;
  final String entityId;
  final String operation;
  final String summary;
  final DateTime createdAt;
  final int retryCount;
  final String? lastError;

  const SyncOutboxItem({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.summary,
    required this.createdAt,
    this.retryCount = 0,
    this.lastError,
  });

  SyncOutboxItem copyWith({int? retryCount, String? lastError}) =>
      SyncOutboxItem(
        id: id,
        entityType: entityType,
        entityId: entityId,
        operation: operation,
        summary: summary,
        createdAt: createdAt,
        retryCount: retryCount ?? this.retryCount,
        lastError: lastError,
      );
}

class SyncLogEntry {
  final DateTime timestamp;
  final String message;
  final bool isError;

  const SyncLogEntry({
    required this.timestamp,
    required this.message,
    this.isError = false,
  });
}

class SyncConflict {
  final String id;
  final String entityType;
  final String entityId;
  final int localVersion;
  final int remoteVersion;
  final String localSummary;
  final String remoteSummary;
  final DateTime detectedAt;

  const SyncConflict({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.localVersion,
    required this.remoteVersion,
    required this.localSummary,
    required this.remoteSummary,
    required this.detectedAt,
  });
}

class FinancialSnapshot {
  final int completedTrips;
  final double distanceKm;
  final double revenueEarned;
  final double cashCollected;
  final double outstandingBalance;
  final double dieselPurchases;
  final double maintenanceExpenses;
  final double otherExpenses;

  const FinancialSnapshot({
    required this.completedTrips,
    required this.distanceKm,
    required this.revenueEarned,
    required this.cashCollected,
    required this.outstandingBalance,
    required this.dieselPurchases,
    required this.maintenanceExpenses,
    required this.otherExpenses,
  });

  double get totalExpenses =>
      dieselPurchases + maintenanceExpenses + otherExpenses;

  double get operatingProfit => revenueEarned - totalExpenses;
}
