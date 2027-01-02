import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Thrown when POST /api/v1/driver/sync/upsert returns HTTP 409 (version conflict).
class SyncConflictException implements Exception {
  final String entityType;
  final String entityId;
  final int clientVersion;
  final int serverVersion;
  final String message;
  final Map<String, dynamic>? serverRecord;

  const SyncConflictException({
    required this.entityType,
    required this.entityId,
    required this.clientVersion,
    required this.serverVersion,
    required this.message,
    this.serverRecord,
  });

  @override
  String toString() => message;
}

/// Centralized FastAPI JWT client for the Flutter Driver app.
/// Enabled when launched with:
///   --dart-define=API_BASE_URL=http://localhost:8001
class ApiClient {
  ApiClient._();

  static const String _rawBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const String _refreshTokenKey = 'tempotrack_refresh_token';
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  static String? _accessToken;
  static Map<String, dynamic>? _currentUser;
  static Future<bool>? _refreshInFlight;

  static String get baseUrl {
    var u = _rawBaseUrl.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  static bool get isConfigured => baseUrl.isNotEmpty;
  static String? get accessToken => _accessToken;
  static Map<String, dynamic>? get currentUser => _currentUser;
  static bool get isAuthenticated => _accessToken != null && _currentUser != null;

  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 60),
      receiveTimeout: const Duration(seconds: 60),
      headers: const {'Content-Type': 'application/json'},
    ),
  )..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (_accessToken != null) {
            options.headers['Authorization'] = 'Bearer $_accessToken';
          }
          handler.next(options);
        },
        onError: (err, handler) async {
          final status = err.response?.statusCode;
          final isAuthPath = err.requestOptions.path.contains('/auth/');
          if (status == 401 && !isAuthPath && await _refreshTokenSingleFlight()) {
            err.requestOptions.headers['Authorization'] = 'Bearer $_accessToken';
            try {
              final retry = await _dio.fetch<dynamic>(err.requestOptions);
              return handler.resolve(retry);
            } catch (retryErr) {
              return handler.next(retryErr is DioException ? retryErr : err);
            }
          }
          handler.next(err);
        },
      ),
    );

  static String extractError(Object err) {
    if (err is DioException) {
      final data = err.response?.data;
      if (data is Map && data['detail'] != null) {
        return data['detail'].toString();
      }
      final status = err.response?.statusCode;
      if (status != null) {
        return 'Server error ($status). Please make sure the FastAPI backend is restarted and migration 00018 is applied.';
      }
      if (err.type == DioExceptionType.connectionTimeout ||
          err.type == DioExceptionType.receiveTimeout) {
        return 'Server is waking up or network timed out. Please try again.';
      }
      return 'Cannot reach FastAPI backend at $baseUrl. Make sure it is running on port 8001.';
    }
    return err.toString().replaceFirst('Bad state: ', '');
  }

  static Future<bool> restoreSession() async {
    if (!isConfigured) return false;
    final stored = await _secureStorage.read(key: _refreshTokenKey);
    if (stored == null || stored.isEmpty) return false;
    return _refreshTokenSingleFlight();
  }

  static Future<bool> _refreshTokenSingleFlight() {
    _refreshInFlight ??= _doRefresh().whenComplete(() {
      _refreshInFlight = null;
    });
    return _refreshInFlight!;
  }

  static Future<bool> _doRefresh() async {
    final stored = await _secureStorage.read(key: _refreshTokenKey);
    if (stored == null || stored.isEmpty) return false;
    try {
      final res = await Dio(
        BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 60),
          receiveTimeout: const Duration(seconds: 60),
          headers: const {'Content-Type': 'application/json'},
        ),
      ).post<Map<String, dynamic>>(
        '/api/v1/auth/refresh',
        data: {'refresh_token': stored},
      );
      final data = res.data;
      if (data == null || data['access_token'] == null) return false;
      _accessToken = data['access_token'] as String;
      _currentUser = data['user'] as Map<String, dynamic>?;
      final nextRefresh = data['refresh_token'] as String?;
      if (nextRefresh != null && nextRefresh.isNotEmpty) {
        await _secureStorage.write(key: _refreshTokenKey, value: nextRefresh);
      }
      return true;
    } on DioException catch (err) {
      // Only clear the saved session on explicit server auth rejection (401/403).
      // Never log the driver out on offline mode, timeouts, or Render 5xx cold starts.
      final code = err.response?.statusCode;
      if (code == 401 || code == 403) {
        await clearSession();
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> register({
    required String fullName,
    required String email,
    String? phone,
    String? vehicleNumber,
    required String password,
    String preferredLanguage = 'en',
  }) async {
    final cleanVeh = (vehicleNumber ?? '').trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    await _dio.post<dynamic>(
      '/api/v1/auth/register',
      data: {
        'full_name': fullName.trim(),
        'email': email.trim().toLowerCase(),
        'phone': (phone ?? '').trim().isEmpty ? null : phone!.trim(),
        'vehicle_number': cleanVeh.isEmpty ? null : cleanVeh,
        'password': password,
        'preferred_language': preferredLanguage,
      },
    );
  }

  static Future<String?> fetchVehicleNumber() async {
    final res = await _dio.get<Map<String, dynamic>>('/api/v1/driver/vehicle');
    final raw = res.data?['vehicle_number']?.toString().trim() ?? '';
    return raw.isEmpty ? null : raw.toUpperCase();
  }

  static Future<String> updateVehicleNumber(String vehicleNumber) async {
    final clean = vehicleNumber.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    final res = await _dio.put<Map<String, dynamic>>(
      '/api/v1/driver/vehicle',
      data: {'vehicle_number': clean},
    );
    final saved = res.data?['vehicle_number']?.toString().trim().toUpperCase() ?? clean;
    if (_currentUser != null) {
      _currentUser = {..._currentUser!, 'vehicle_number': saved};
    }
    return saved;
  }

  static Future<Map<String, dynamic>> updateDriverProfile({
    required String fullName,
    String? phone,
    String? vehicleNumber,
    String? preferredLanguage,
  }) async {
    final cleanVeh = (vehicleNumber ?? '').trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    final res = await _dio.put<Map<String, dynamic>>(
      '/api/v1/driver/profile',
      data: {
        'full_name': fullName.trim(),
        'phone': (phone ?? '').trim().isEmpty ? null : phone!.trim(),
        'vehicle_number': cleanVeh.isEmpty ? null : cleanVeh,
        if (preferredLanguage != null) 'preferred_language': preferredLanguage,
      },
    );
    final data = res.data ?? const {};
    if (_currentUser != null && data.isNotEmpty) {
      _currentUser = {..._currentUser!, ...data};
    }
    return data;
  }

  static Future<void> verifyOtp({
    required String email,
    required String otp,
    String purpose = 'verify_email',
  }) async {
    await _dio.post<dynamic>(
      '/api/v1/auth/verify-otp',
      data: {
        'email': email.trim().toLowerCase(),
        'otp': otp.trim(),
        'purpose': purpose,
      },
    );
  }

  static Future<void> resendOtp({
    required String email,
    String purpose = 'verify_email',
  }) async {
    await _dio.post<dynamic>(
      '/api/v1/auth/resend-otp',
      data: {
        'email': email.trim().toLowerCase(),
        'purpose': purpose,
      },
    );
  }

  static Future<void> forgotPassword(String email) async {
    await _dio.post<dynamic>(
      '/api/v1/auth/forgot-password',
      data: {'email': email.trim().toLowerCase()},
    );
  }

  static Future<void> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    await _dio.post<dynamic>(
      '/api/v1/auth/reset-password',
      data: {
        'email': email.trim().toLowerCase(),
        'otp': otp.trim(),
        'new_password': newPassword,
      },
    );
  }

  static Future<Map<String, dynamic>> login({
    required String identifier,
    required String password,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/login',
      data: {
        'identifier': identifier.trim().toLowerCase(),
        'password': password,
        'device_info': 'Flutter Driver App',
      },
    );
    final data = res.data!;
    final user = data['user'] as Map<String, dynamic>;
    if (user['role'] == 'main_admin') {
      throw StateError(
        'Main Admin accounts must sign in on the Web Admin Portal, not the Driver app.',
      );
    }
    _accessToken = data['access_token'] as String;
    _currentUser = user;
    final refresh = data['refresh_token'] as String?;
    if (refresh != null && refresh.isNotEmpty) {
      await _secureStorage.write(key: _refreshTokenKey, value: refresh);
    }
    return user;
  }

  static Future<void> logout() async {
    final stored = await _secureStorage.read(key: _refreshTokenKey);
    if (stored != null && stored.isNotEmpty && isConfigured) {
      try {
        await _dio.post<dynamic>(
          '/api/v1/auth/logout',
          data: {'refresh_token': stored},
        );
      } catch (_) {}
    }
    await clearSession();
  }

  static Future<void> clearSession() async {
    _accessToken = null;
    _currentUser = null;
    await _secureStorage.delete(key: _refreshTokenKey);
  }

  static Future<Map<String, dynamic>> fetchAllDriverRecords() async {
    final res = await _dio.get<Map<String, dynamic>>('/api/v1/driver/sync/all');
    return res.data ?? {};
  }

  static Future<Map<String, dynamic>> upsertEntity(
    String entityType,
    Map<String, dynamic> data,
  ) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/driver/sync/upsert',
        data: {'entity_type': entityType, 'data': data},
      );
      return res.data ?? const {};
    } on DioException catch (err) {
      if (err.response?.statusCode == 409) {
        final body = err.response?.data;
        final detail = body is Map ? body['detail'] : null;
        if (detail is Map && detail['code'] == 'version_conflict') {
          throw SyncConflictException(
            entityType: (detail['entity_type'] ?? entityType).toString(),
            entityId: (detail['id'] ?? data['id'] ?? '').toString(),
            clientVersion: (detail['client_version'] as num?)?.toInt() ?? 1,
            serverVersion: (detail['server_version'] as num?)?.toInt() ?? 1,
            message: (detail['message'] ?? 'Sync version conflict detected.').toString(),
            serverRecord: detail['server_record'] is Map<String, dynamic>
                ? detail['server_record'] as Map<String, dynamic>
                : null,
          );
        }
      }
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> submitFeedback({
    required String feedbackType,
    int? rating,
    String subject = '',
    required String message,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/api/v1/driver/feedback',
      data: {
        'feedback_type': feedbackType,
        'rating': rating,
        'subject': subject.trim(),
        'message': message.trim(),
      },
    );
    return res.data ?? {};
  }

  static Future<List<Map<String, dynamic>>> fetchMyFeedback() async {
    final res = await _dio.get<dynamic>('/api/v1/driver/feedback');
    final data = res.data;
    final List<dynamic> items = data is List
        ? data
        : (data is Map && data['items'] is List ? data['items'] as List<dynamic> : const []);
    return items.whereType<Map<String, dynamic>>().toList();
  }
}
