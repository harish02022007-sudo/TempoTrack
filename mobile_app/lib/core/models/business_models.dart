enum TripStatus { planned, inProgress, completed, cancelled }

enum PaymentMethod { cash, upi, bankTransfer, other }

enum SyncStatus { synced, pending, conflict, failed }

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
  final String pickupCompanyId;
  final String pickupCompanyName;
  final String destinationCompanyId;
  final String destinationCompanyName;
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
    required this.pickupCompanyId,
    required this.pickupCompanyName,
    required this.destinationCompanyId,
    required this.destinationCompanyName,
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
        pickupCompanyId: pickupCompanyId,
        pickupCompanyName: pickupCompanyName,
        destinationCompanyId: destinationCompanyId,
        destinationCompanyName: destinationCompanyName,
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

  const CompanyRecord({
    required this.id,
    required this.name,
    required this.contactPerson,
    required this.phone,
    required this.location,
    this.version = 1,
    this.syncStatus = SyncStatus.pending,
  });

  CompanyRecord copyWith({
    String? name,
    String? contactPerson,
    String? phone,
    String? location,
    int? version,
    SyncStatus? syncStatus,
  }) =>
      CompanyRecord(
        id: id,
        name: name ?? this.name,
        contactPerson: contactPerson ?? this.contactPerson,
        phone: phone ?? this.phone,
        location: location ?? this.location,
        version: version ?? this.version,
        syncStatus: syncStatus ?? this.syncStatus,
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
  final SyncStatus syncStatus;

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
    this.syncStatus = SyncStatus.pending,
  });

  PaymentRecord copyWith({SyncStatus? syncStatus}) => PaymentRecord(
        id: id,
        tripId: tripId,
        tripCode: tripCode,
        companyId: companyId,
        companyName: companyName,
        paymentDate: paymentDate,
        amount: amount,
        method: method,
        referenceNo: referenceNo,
        syncStatus: syncStatus ?? this.syncStatus,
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
  final SyncStatus syncStatus;

  const FuelRecord({
    required this.id,
    required this.purchaseDate,
    required this.fuelStation,
    required this.litres,
    required this.pricePerLitre,
    this.odometerReading,
    this.method = PaymentMethod.cash,
    this.syncStatus = SyncStatus.pending,
  });

  double get totalAmount =>
      double.parse((litres * pricePerLitre).toStringAsFixed(2));

  FuelRecord copyWith({SyncStatus? syncStatus}) => FuelRecord(
        id: id,
        purchaseDate: purchaseDate,
        fuelStation: fuelStation,
        litres: litres,
        pricePerLitre: pricePerLitre,
        odometerReading: odometerReading,
        method: method,
        syncStatus: syncStatus ?? this.syncStatus,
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
  final SyncStatus syncStatus;

  const ExpenseRecord({
    required this.id,
    required this.expenseDate,
    required this.category,
    required this.description,
    required this.vendor,
    required this.amount,
    this.method = PaymentMethod.cash,
    this.syncStatus = SyncStatus.pending,
  });

  ExpenseRecord copyWith({SyncStatus? syncStatus}) => ExpenseRecord(
        id: id,
        expenseDate: expenseDate,
        category: category,
        description: description,
        vendor: vendor,
        amount: amount,
        method: method,
        syncStatus: syncStatus ?? this.syncStatus,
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
