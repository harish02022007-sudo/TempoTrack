import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/business_models.dart';

/// Reads Supabase configuration strictly from --dart-define values.
/// Example:
///   flutter run -d chrome --web-port=5555 \
///     --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
///     --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_KEY
class SupabaseService {
  SupabaseService._();

  static const String _rawUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool _initialized = false;
  static String? _businessId;

  static String _stripQuotesAndWhitespace(String raw) {
    var s = raw.trim();
    while ((s.startsWith('"') && s.endsWith('"') && s.length >= 2) ||
        (s.startsWith("'") && s.endsWith("'") && s.length >= 2)) {
      s = s.substring(1, s.length - 1).trim();
    }
    return s.replaceAll(RegExp(r'[\r\n\t ]+'), '');
  }

  static String get _cleanKey => _stripQuotesAndWhitespace(_anonKey);

  static String get _normalizedUrl {
    var u = _stripQuotesAndWhitespace(_rawUrl);
    // Guard against accidental duplicate schemes like "https://https://..."
    while (RegExp(r'^https?://', caseSensitive: false).hasMatch(u)) {
      u = u.replaceFirst(RegExp(r'^https?://', caseSensitive: false), '');
    }
    while (RegExp(r'^https?//', caseSensitive: false).hasMatch(u)) {
      u = u.replaceFirst(RegExp(r'^https?//', caseSensitive: false), '');
    }
    if (u.endsWith('/')) u = u.substring(0, u.length - 1);
    if (u.endsWith('/rest/v1')) u = u.substring(0, u.length - '/rest/v1'.length);
    return u.isEmpty ? '' : 'https://$u';
  }

  static bool get isConfigured =>
      _normalizedUrl.isNotEmpty && _cleanKey.isNotEmpty;

  static bool get isReady => _initialized && isConfigured;

  static String? get businessId => _businessId;

  static SupabaseClient? get client => isReady ? Supabase.instance.client : null;

  static User? get currentUser => client?.auth.currentUser;

  static Future<void> initialize() async {
    if (!isConfigured || _initialized) return;
    await Supabase.initialize(
      url: _normalizedUrl,
      publishableKey: _cleanKey,
    );
    _initialized = true;
    logDebug('Initialized url=$_normalizedUrl keyLen=${_cleanKey.length}');
  }

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Signs in with real Supabase Auth and blocks Main Admin accounts
  /// from using the Driver-only Android app.
  static Future<User> signIn(String email, String password) async {
    final c = client;
    if (c == null) {
      throw StateError(
        'Supabase is not configured. Launch with --dart-define=SUPABASE_URL=... and --dart-define=SUPABASE_ANON_KEY=...',
      );
    }
    final res = await c.auth.signInWithPassword(
      email: email.trim().toLowerCase(),
      password: password,
    );
    final user = res.user;
    if (user == null) {
      throw StateError('Sign in failed. Please check your email and password.');
    }
    await _verifyDriverRole(user.id);
    _businessId = await ensureDriverWorkspace();
    return user;
  }

  /// Self-registration for independent Drivers.
  /// PostgreSQL trigger handle_new_user() strictly assigns platform_role='driver'.
  static Future<User?> signUp({
    required String fullName,
    required String email,
    required String password,
    String preferredLanguage = 'en',
  }) async {
    final c = client;
    if (c == null) {
      throw StateError(
        'Supabase is not configured. Launch with --dart-define=SUPABASE_URL=... and --dart-define=SUPABASE_ANON_KEY=...',
      );
    }
    final res = await c.auth.signUp(
      email: email.trim().toLowerCase(),
      password: password,
      data: {
        'full_name': fullName.trim(),
        'preferred_language': preferredLanguage,
      },
    );
    final user = res.user;
    if (user != null && res.session != null) {
      await _verifyDriverRole(user.id);
      _businessId = await ensureDriverWorkspace();
    }
    return user;
  }

  static Future<void> signOut() async {
    _businessId = null;
    final c = client;
    if (c != null) {
      await c.auth.signOut();
    }
  }

  static Future<void> _verifyDriverRole(String userId) async {
    final c = client;
    if (c == null) return;
    final row = await c
        .from('profiles')
        .select('platform_role, is_active')
        .eq('id', userId)
        .maybeSingle();

    if (row == null) return;
    final role = (row['platform_role'] as String?) ?? 'driver';
    final active = (row['is_active'] as bool?) ?? true;
    if (role == 'main_admin') {
      await c.auth.signOut();
      throw StateError(
        'Main Admin accounts must sign in on the Web Admin Portal, not the Driver app.',
      );
    }
    if (!active) {
      await c.auth.signOut();
      throw StateError(
        'Your driver account is currently suspended. Contact TempoTrack support.',
      );
    }
  }

  static Future<String> ensureDriverWorkspace() async {
    final c = client;
    if (c == null) throw StateError('Supabase not initialized.');
    final result = await c.rpc('ensure_driver_workspace');
    final id = result as String;
    _businessId = id;
    return id;
  }

  /// Hydrates all driver-owned records straight from Supabase PostgreSQL.
  static Future<Map<String, dynamic>> fetchAllDriverRecords() async {
    final c = client;
    final user = currentUser;
    if (c == null || user == null) {
      return {};
    }
    final bizId = _businessId ?? await ensureDriverWorkspace();

    final results = await Future.wait([
      c
          .from('companies')
          .select('id, name, contact_person, phone, location, version')
          .eq('business_id', bizId)
          .isFilter('deleted_at', null),
      c
          .from('customers')
          .select('id, customer_type, customer_name, phone, address, notes, deleted_at')
          .eq('owner_user_id', user.id),
      c
          .from('trips')
          .select('id, trip_code, trip_date, trip_category, pickup_company_id, pickup_location_type, pickup_customer_id, pickup_location_name, pickup_location, pickup_address, pickup_contact_name, pickup_phone, destination_company_id, destination_location_type, destination_customer_id, destination_location_name, destination_location, destination_address, destination_contact_name, destination_phone, distance_km, base_charge, additional_charge, status, notes, version, updated_at, deleted_at')
          .eq('business_id', bizId)
          .order('trip_date', ascending: false),
      c
          .from('trip_items')
          .select('id, trip_id, item_name, quantity, unit')
          .eq('business_id', bizId)
          .isFilter('deleted_at', null),
      c
          .from('payments')
          .select('id, trip_id, company_id, payment_date, amount, payment_method, reference_no')
          .eq('business_id', bizId)
          .isFilter('deleted_at', null),
      c
          .from('fuel_records')
          .select('id, purchase_date, fuel_station, litres, price_per_litre, odometer_reading, payment_method')
          .eq('business_id', bizId)
          .isFilter('deleted_at', null),
      c
          .from('expenses')
          .select('id, expense_date, category, description, vendor, amount, payment_method')
          .eq('business_id', bizId)
          .isFilter('deleted_at', null),
    ]);

    return {
      'companies': results[0],
      'customers': results[1],
      'trips': results[2],
      'trip_items': results[3],
      'payments': results[4],
      'fuel_records': results[5],
      'expenses': results[6],
    };
  }

  static Future<void> upsertCompany(CompanyRecord company) async {
    final c = client;
    final user = currentUser;
    if (c == null || user == null) return;
    final bizId = _businessId ?? await ensureDriverWorkspace();
    await c.from('companies').upsert({
      'id': company.id,
      'business_id': bizId,
      'name': company.name,
      'contact_person': company.contactPerson.isEmpty ? null : company.contactPerson,
      'phone': company.phone.isEmpty ? null : company.phone,
      'location': company.location.isEmpty ? null : company.location,
      'created_by': user.id,
      'updated_by': user.id,
    });
  }

  static Future<void> upsertCustomer(CustomerRecord cust) async {
    final c = client;
    final user = currentUser;
    if (c == null || user == null) return;
    await c.from('customers').upsert({
      'id': cust.id,
      'owner_user_id': user.id,
      'customer_type': cust.customerType.name,
      'customer_name': cust.customerName,
      'phone': cust.phone.isEmpty ? null : cust.phone,
      'address': cust.address.isEmpty ? null : cust.address,
      'notes': cust.notes.isEmpty ? null : cust.notes,
      'deleted_at': cust.deletedAt?.toIso8601String(),
    });
  }

  static Future<void> upsertTripWithItems(TripRecord trip) async {
    final c = client;
    final user = currentUser;
    if (c == null || user == null) return;
    final bizId = _businessId ?? await ensureDriverWorkspace();

    await c.from('trips').upsert({
      'id': trip.id,
      'business_id': bizId,
      'driver_id': user.id,
      'trip_code': trip.tripCode,
      'trip_date': _isoDate(trip.tripDate),
      'trip_category': trip.tripCategory.label,
      'pickup_company_id': null,
      'pickup_location_type': trip.pickupLocationType.name,
      'pickup_customer_id': trip.pickupCustomerId,
      'pickup_location_name': trip.pickupCompanyName,
      'pickup_location': trip.pickupAddress,
      'pickup_address': trip.pickupAddress,
      'pickup_contact_name': trip.pickupContactName.isEmpty ? null : trip.pickupContactName,
      'pickup_phone': trip.pickupPhone.isEmpty ? null : trip.pickupPhone,
      'destination_company_id': null,
      'destination_location_type': trip.destinationLocationType.name,
      'destination_customer_id': trip.destinationCustomerId,
      'destination_location_name': trip.destinationCompanyName,
      'destination_location': trip.destinationAddress,
      'destination_address': trip.destinationAddress,
      'destination_contact_name': trip.destinationContactName.isEmpty ? null : trip.destinationContactName,
      'destination_phone': trip.destinationPhone.isEmpty ? null : trip.destinationPhone,
      'distance_km': trip.distanceKm,
      'base_charge': trip.baseCharge,
      'additional_charge': trip.additionalCharge,
      'total_revenue': trip.totalRevenue,
      'status': trip.status.label,
      'notes': trip.notes.isEmpty ? null : trip.notes,
      'created_by': user.id,
      'updated_by': user.id,
      'deleted_at': trip.deletedAt?.toIso8601String(),
    });

    if (trip.items.isNotEmpty) {
      await c.from('trip_items').upsert(
            trip.items
                .map((item) => {
                      'id': item.id,
                      'trip_id': trip.id,
                      'business_id': bizId,
                      'item_name': item.itemName,
                      'quantity': item.quantity,
                      'unit': item.unit,
                    })
                .toList(),
          );
    }
  }

  static Future<void> upsertPayment(PaymentRecord payment) async {
    final c = client;
    final user = currentUser;
    if (c == null || user == null) return;
    final bizId = _businessId ?? await ensureDriverWorkspace();
    await c.from('payments').upsert({
      'id': payment.id,
      'business_id': bizId,
      'trip_id': payment.tripId,
      'company_id': null,
      'payment_date': _isoDate(payment.paymentDate),
      'amount': payment.amount,
      'payment_method': payment.method.label,
      'reference_no': payment.referenceNo.isEmpty ? null : payment.referenceNo,
      'created_by': user.id,
      'updated_by': user.id,
    });
  }

  static Future<void> upsertFuelRecord(FuelRecord fuel) async {
    final c = client;
    final user = currentUser;
    if (c == null || user == null) return;
    final bizId = _businessId ?? await ensureDriverWorkspace();
    await c.from('fuel_records').upsert({
      'id': fuel.id,
      'business_id': bizId,
      'purchase_date': _isoDate(fuel.purchaseDate),
      'fuel_station': fuel.fuelStation,
      'litres': fuel.litres,
      'price_per_litre': fuel.pricePerLitre,
      'total_amount': fuel.totalAmount,
      'odometer_reading': fuel.odometerReading,
      'payment_method': fuel.method.label,
      'created_by': user.id,
      'updated_by': user.id,
    });
  }

  static Future<void> upsertExpense(ExpenseRecord expense) async {
    final c = client;
    final user = currentUser;
    if (c == null || user == null) return;
    final bizId = _businessId ?? await ensureDriverWorkspace();
    await c.from('expenses').upsert({
      'id': expense.id,
      'business_id': bizId,
      'expense_date': _isoDate(expense.expenseDate),
      'category': expense.category,
      'description': expense.description,
      'vendor': expense.vendor.isEmpty ? null : expense.vendor,
      'amount': expense.amount,
      'payment_method': expense.method.label,
      'created_by': user.id,
      'updated_by': user.id,
    });
  }

  static void logDebug(String msg) {
    if (kDebugMode) {
      debugPrint('[TempoTrack Supabase] $msg');
    }
  }
}
