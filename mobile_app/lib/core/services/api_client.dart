import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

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
      final res = await Dio(BaseOptions(baseUrl: baseUrl)).post<Map<String, dynamic>>(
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
    } catch (_) {
      await clearSession();
      return false;
    }
  }

  static Future<void> register({
    required String fullName,
    required String email,
    String? phone,
    required String password,
    String preferredLanguage = 'en',
  }) async {
    await _dio.post<dynamic>(
      '/api/v1/auth/register',
      data: {
        'full_name': fullName.trim(),
        'email': email.trim().toLowerCase(),
        'phone': (phone ?? '').trim().isEmpty ? null : phone!.trim(),
        'password': password,
        'preferred_language': preferredLanguage,
      },
    );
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

  static Future<void> upsertEntity(String entityType, Map<String, dynamic> data) async {
    await _dio.post<dynamic>(
      '/api/v1/driver/sync/upsert',
      data: {'entity_type': entityType, 'data': data},
    );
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
