// lib/services/api_service.dart
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../models/user.dart';
import '../models/team.dart';
import '../services/auth_manager.dart';
import 'package:pas/models/rack.dart';
import 'package:intl/intl.dart';

class ApiConfig {
  // Use environment variables for different builds
  static const String baseUrl = String.fromEnvironment('API_BASE_URL',
      /* defaultValue: kReleaseMode
      ?'http://192.168.1.48:5000/api'
    : 'http://192.168.1.34:5000/api'
*/
      defaultValue: kReleaseMode
          ? 'https://pas-av9v.onrender.com/api' //'https://pas-av9v.onrender.com/api'
          : 'https://pas-av9v.onrender.com/api' // Production

      );

  static const Duration connectTimeout = Duration(seconds: 30);
  static const Duration receiveTimeout = Duration(seconds: 60);
  static const Duration sendTimeout = Duration(seconds: 60);
  static const int maxRetries = 3;
}

class RackResponse {
  final List<Rack> racks;
  final int totalCount;
  RackResponse({required this.racks, required this.totalCount});
}

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  final AuthManager _authManager = AuthManager();
  late final Dio _dio;
  bool _initialized = false;

  bool _isRefreshing = false;

  // Public endpoints that do not require Authorization header
  static const Set<String> _publicPaths = {
    '/auth/login',
    //'/auth/register',
    '/auth/refresh',
  };

  void initialize() {
    if (_initialized) return;
    _initializeDio();
  }

  Dio get dio {
    if (!_initialized) {
      initialize();
    }
    return _dio;
  }

  void _initializeDio() {
    if (_initialized) return;

    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConfig.baseUrl,
        connectTimeout: ApiConfig.connectTimeout,
        receiveTimeout: ApiConfig.receiveTimeout,
        sendTimeout: ApiConfig.sendTimeout,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    _setupInterceptors();
    _initialized = true;

    if (kDebugMode) {
      print('ApiService initialized with base URL: ${ApiConfig.baseUrl}');
    }
  }

  void _setupInterceptors() {
    // Authentication and basic logging interceptor
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          try {
            // Attach Authorization for protected endpoints
            final path = options.path;
            final isPublic =
                _publicPaths.any((publicPath) => path.endsWith(publicPath));

            if (!isPublic) {
              final token = await _authManager.getAuthToken();
              if (token != null && token.isNotEmpty) {
                options.headers['Authorization'] = 'Bearer $token';
              }
            }

            if (kDebugMode) {
              final hasAuth = options.headers.containsKey('Authorization');
              print(
                  '🚀 REQUEST: ${options.method} ${options.uri} [auth=${hasAuth ? 'yes' : 'no'}]');
            }
          } catch (e) {
            if (kDebugMode) {
              print('onRequest interceptor error: $e');
            }
          }

          return handler.next(options);
        },

        onResponse: (response, handler) {
          if (kDebugMode) {
            print(
                '✅ RESPONSE: ${response.statusCode} ${response.requestOptions.uri}');
          }
          return handler.next(response);
        },

        // In api_service.dart, inside the _setupInterceptors method...

        onError: (DioException e, handler) async {
          // 1. Check if it's a 401 error and not from refresh endpoint
          if (e.response?.statusCode == 401 &&
              !e.requestOptions.path.endsWith('/auth/refresh')) {
            // 2. Prevent multiple simultaneous refresh attempts
            if (_isRefreshing) {
              // If already refreshing, queue the request
              return handler.reject(e);
            }

            _isRefreshing = true;

            try {
              if (kDebugMode) {
                print('🔒 Token expired, attempting refresh...');
              }

              // 3. Attempt to refresh the token
              final tokenResponse = await refreshToken();
              final newAccessToken = tokenResponse['accessToken'] as String?;
              final newRefreshToken = tokenResponse['refreshToken'] as String?;
              final user = await _authManager.getCurrentUser();

              if (newAccessToken != null &&
                  newRefreshToken != null &&
                  user != null) {
                // 4. Save new tokens
                await _authManager.saveUserSession(
                    newAccessToken, newRefreshToken, user);

                // 5. Update the failed request with new token
                final options = e.requestOptions;
                options.headers['Authorization'] = 'Bearer $newAccessToken';

                if (kDebugMode) {
                  print('✅ Token refreshed. Retrying: ${options.path}');
                }

                // 6. Create a new request with updated token
                final response = await _dio.fetch(options);
                _isRefreshing = false;
                return handler.resolve(response);
              } else {
                throw Exception('Invalid token response');
              }
            } catch (refreshError) {
              _isRefreshing = false;
              if (kDebugMode) {
                print('❌ Token refresh failed: $refreshError');
              }

              // Logout user on refresh failure
              await _authManager.logout();

              // Navigate to login screen if possible

              return handler.next(e);
            }
          }

          return handler.next(e);
        },
      ),
    );

    // Retry Interceptor for timeouts; ensure Authorization is preserved on retries
    _dio.interceptors.add(
      QueuedInterceptorsWrapper(
        onError: (error, handler) async {
          if (error.type == DioExceptionType.connectionTimeout ||
              error.type == DioExceptionType.receiveTimeout ||
              error.type == DioExceptionType.sendTimeout) {
            final requestOptions = error.requestOptions;
            final retryCount = requestOptions.extra['retryCount'] ?? 0;

            if (retryCount < ApiConfig.maxRetries) {
              requestOptions.extra['retryCount'] = retryCount + 1;

              // Re-attach Authorization header for the retry (fetch bypasses interceptors)
              final isPublic = _publicPaths.contains(requestOptions.path);
              if (!isPublic) {
                final token = await _authManager.getAuthToken();
                if (token != null && token.isNotEmpty) {
                  requestOptions.headers['Authorization'] = 'Bearer $token';
                } else {
                  if (kDebugMode) {
                    print(
                        '⛔ No token available while retrying ${requestOptions.uri}');
                  }
                }
              }

              if (kDebugMode) {
                print(
                    '🔄 Retrying request (${retryCount + 1}/${ApiConfig.maxRetries}): ${requestOptions.uri}');
              }

              await Future.delayed(Duration(seconds: retryCount + 1));

              try {
                final response = await _dio.fetch(requestOptions);
                return handler.resolve(response);
              } catch (e) {
                // Fall through to next(error)
              }
            }
          }

          return handler.next(error);
        },
      ),
    );

    // Logging Interceptor (debug only)
    if (kDebugMode) {
      _dio.interceptors.add(
        LogInterceptor(
          requestBody: true,
          responseBody: true,
          requestHeader: false, // Avoid printing Authorization in logs
          responseHeader: false,
          error: true,
        ),
      );
    }
  }

  // Standardized error handling
  Map<String, dynamic> _handleError(DioException e, [String? customMessage]) {
    String message = customMessage ?? 'An error occurred';
    int statusCode = 0;
    Map<String, dynamic>? details;

    if (e.response != null) {
      statusCode = e.response!.statusCode ?? 0;

      if (e.response!.data is Map<String, dynamic>) {
        details = e.response!.data;
        message = details!['message'] ?? message;
      } else if (e.response!.data is String) {
        message = e.response!.data;
      }
    } else {
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
          message =
              'Connection timeout. Please check your internet connection.';
          break;
        case DioExceptionType.receiveTimeout:
          message = 'Server response timeout. Please try again.';
          break;
        case DioExceptionType.sendTimeout:
          message = 'Request timeout. Please try again.';
          break;
        case DioExceptionType.connectionError:
          message = 'No internet connection. Please check your network.';
          break;
        default:
          message = e.message ?? message;
      }
    }

    return {
      'success': false,
      'message': message,
      'statusCode': statusCode,
      'details': details,
      'timestamp': DateTime.now().toIso8601String(),
    };
  }

  // Helper method to set common headers (note: interceptors already handle Authorization)
  Future<Map<String, String>> _getHeaders({bool authorized = false}) async {
    Map<String, String> headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (authorized) {
      final token = await _authManager.getAuthToken();
      if (token != null) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  Future<Map<String, dynamic>> createUser(Map<String, dynamic> userData) async {
    try {
      final response = await _dio.post(
        '/auth/register',
        data: userData,
      );

      final responseBody = response.data;

      if (response.statusCode == 201 && responseBody['success']) {
        return {
          'success': true,
          'message': responseBody['message'] ?? 'User created successfully',
          'user': User.fromJson(responseBody['user']),
        };
      } else {
        return {
          'success': false,
          'message': responseBody['message'] ?? 'Failed to create user',
        };
      }
    } on DioException catch (e) {
      print('Create User Error (DioException): $e');
      if (e.response != null) {
        return {
          'success': false,
          'message':
              e.response!.data['message'] ?? 'Server error creating user',
        };
      } else {
        return {
          'success': false,
          'message': 'Network error creating user: ${e.message}',
        };
      }
    } catch (e) {
      print('Create User Unexpected Error: $e');
      return {
        'success': false,
        'message': 'An unexpected error occurred: ${e.toString()}',
      };
    }
  }

//Refresh Token
  Future<Map<String, dynamic>> refreshToken() async {
    try {
      // 1. Get the refresh token from secure storage
      final refreshToken = await _authManager.getRefreshToken();
      if (refreshToken == null) {
        throw Exception('No refresh token available.');
      }

      // 2. Create a COMPLETELY SEPARATE Dio instance for refresh calls
      final dioForRefresh = Dio(BaseOptions(
        baseUrl: ApiConfig.baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
      ));

      // 3. Remove any interceptors from this instance
      dioForRefresh.interceptors.clear();

      // 4. Make the refresh call
      final response = await dioForRefresh.post(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );

      if (response.statusCode == 200 && response.data != null) {
        final responseData = response.data as Map<String, dynamic>;

        // Validate the response structure
        if (responseData['accessToken'] == null ||
            responseData['refreshToken'] == null) {
          throw Exception('Invalid token response from server');
        }

        return responseData;
      } else {
        throw Exception('Failed to refresh token: ${response.statusCode}');
      }
    } catch (e) {
      print('❌ Refresh token error: $e');

      // Force logout on any refresh token failure
      await _authManager.logout();
      rethrow;
    }
  }

  // Authentication
  Future<Map<String, dynamic>> login(String email, String password) async {
    try {
      final response = await dio
          .post('/auth/login', data: {'email': email, 'password': password});
      final responseBody = response.data;

      if (response.statusCode == 200 && responseBody['success']) {
        final accessToken = responseBody['accessToken'] as String? ?? '';
        final refreshToken = responseBody['refreshToken'] as String? ?? '';
        final userJson = responseBody['user'] as Map<String, dynamic>?;

        if (accessToken.isEmpty || userJson == null) {
          throw Exception(
              'Invalid login response: missing accessToken or user data');
        }

        final user = User.fromJson(userJson);

        await _authManager.saveUserSession(accessToken, refreshToken, user);

        return {'success': true, 'user': user};
      } else {
        return {
          'success': false,
          'message': responseBody['message'] ?? 'Login failed',
        };
      }
    } catch (e) {
      // Existing or updated error handling
      if (e is DioException && e.response != null) {
        return {
          'success': false,
          'message': e.response!.data['message'] ?? 'Server error during login',
        };
      } else {
        return {
          'success': false,
          'message': 'Unexpected error: ${e.toString()}',
        };
      }
    }

    // Add fallback return statement to satisfy the compiler
    return {
      'success': false,
      'message': 'An unexpected error occurred during login',
    };
  }

  // Admin registering new users
  Future<Map<String, dynamic>> registerUser(User user, String password) async {
    try {
      // 1️⃣ Get stored admin token
      final token = await AuthManager().getAuthToken();
      if (token == null) {
        return {
          'success': false,
          'message': 'No authentication token found. Please log in as admin.'
        };
      }

      // 2️⃣ Make request with token in Authorization header
      final response = await dio.post(
        '/auth/register',
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json'
          },
        ),
        data: {
          'name': user.name,
          'email': user.email,
          'password': password,
          'role': user.role,
          'isActive': user.isActive,
        },
      );

      final responseBody = response.data;

      // 3️⃣ Handle backend success
      if (response.statusCode == 201 && responseBody['success'] == true) {
        return {'success': true, 'message': responseBody['message']};
      } else {
        return {
          'success': false,
          'message': responseBody['message'] ?? 'Registration failed',
        };
      }
    } on DioException catch (e) {
      print('Register Error: $e');
      if (e.response != null) {
        return {
          'success': false,
          'message':
              e.response!.data['message'] ?? 'Server error during registration',
        };
      } else {
        return {
          'success': false,
          'message': 'Network error during registration: ${e.message}',
        };
      }
    } catch (e) {
      print('Register Unexpected Error: $e');
      return {
        'success': false,
        'message': 'Unexpected error: ${e.toString()}',
      };
    }
  }

  Future<void> logout() async {
    await _authManager.logout();
  }

  // User endpoints
  Future<List<User>> getAllUsers() async {
    try {
      final response = await dio.get('/auth/users');
      final responseBody = response.data;

      if (response.statusCode == 200 && responseBody['success']) {
        List<dynamic> userJson = responseBody['users'];
        return userJson.map((json) => User.fromJson(json)).toList();
      } else {
        throw Exception(responseBody['message'] ?? 'Failed to load users');
      }
    } on DioException catch (e) {
      print('Get All Users Error (DioException): $e');
      if (e.response != null) {
        throw Exception(
            e.response!.data['message'] ?? 'Server error fetching users');
      } else {
        throw Exception('Network error: ${e.message}');
      }
    } catch (e) {
      print('Get All Users Unexpected Error: $e');
      rethrow;
    }
  }

  Future<List<User>> getUsersByRole(String role) async {
    try {
      final response = await dio.get('/auth/users/role/$role');
      final responseBody = response.data;

      if (response.statusCode == 200 && responseBody['success']) {
        List<dynamic> userJson = responseBody['users'];
        return userJson.map((json) => User.fromJson(json)).toList();
      } else {
        throw Exception(
            responseBody['message'] ?? 'Failed to load users by role');
      }
    } on DioException catch (e) {
      print('Get Users by Role Error (DioException): $e');
      if (e.response != null) {
        throw Exception(e.response!.data['message'] ??
            'Server error fetching users by role');
      } else {
        throw Exception('Network error: ${e.message}');
      }
    } catch (e) {
      print('Get Users by Role Unexpected Error: $e');
      rethrow;
    }
  }

  Future<int> getActiveAdminsCount() async {
    try {
      final response = await dio.get('/auth/users/admins/count');

      if (response.statusCode == 200) {
        final responseData = response.data;
        if (responseData != null && responseData['count'] != null) {
          return responseData['count'] as int;
        } else {
          throw Exception(
              'Invalid response format for admin count: ${responseData.toString()}');
        }
      } else {
        throw Exception('Failed to load admin count: ${response.statusCode}');
      }
    } on DioException catch (e) {
      if (e.response != null) {
        print(
            'Dio Error in getActiveAdminsCount: ${e.response!.statusCode} - ${e.response!.data}');
        final errorMessage =
            e.response!.data['message'] ?? 'Server responded with an error.';
        throw Exception(
            'Failed to load admin count: ${e.response!.statusCode} - $errorMessage');
      } else {
        print('Network Error in getActiveAdminsCount: ${e.message}');
        throw Exception('Network error during admin count fetch: ${e.message}');
      }
    } catch (e) {
      print('Unexpected Error in getActiveAdminsCount: $e');
      throw Exception('An unexpected error occurred: ${e.toString()}');
    }
  }

  Future<Map<String, dynamic>> updateUser(
      String userId, Map<String, dynamic> userData) async {
    try {
      final response = await dio.put(
        '/auth/users/$userId',
        data: userData,
      );

      final responseBody = response.data;

      if (response.statusCode == 200 && responseBody['success']) {
        return {
          'success': true,
          'message': responseBody['message'],
          'user': User.fromJson(responseBody['user']),
        };
      } else {
        return {
          'success': false,
          'message': responseBody['message'] ?? 'Failed to update user',
        };
      }
    } on DioException catch (e) {
      print('Update User Error (DioException): $e');
      if (e.response != null) {
        return {
          'success': false,
          'message':
              e.response!.data['message'] ?? 'Server error during user update',
        };
      } else {
        return {
          'success': false,
          'message': 'Network error during user update: ${e.message}',
        };
      }
    } catch (e) {
      print('Update User Unexpected Error: $e');
      return {
        'success': false,
        'message': 'An unexpected error occurred: ${e.toString()}',
      };
    }
  }

  Future<Map<String, dynamic>> deleteUser(String userId) async {
    try {
      final response = await dio.delete('/auth/users/$userId');
      final responseBody = response.data;

      if (response.statusCode == 200 && responseBody['success']) {
        return {'success': true, 'message': responseBody['message']};
      } else {
        return {
          'success': false,
          'message': responseBody['message'] ?? 'Failed to delete user',
        };
      }
    } on DioException catch (e) {
      print('Delete User Error (DioException): $e');
      if (e.response != null) {
        return {
          'success': false,
          'message': e.response!.data['message'] ??
              'Server error during user deletion',
        };
      } else {
        return {
          'success': false,
          'message': 'Network error during user deletion: ${e.message}',
        };
      }
    } catch (e) {
      print('Delete User Unexpected Error: $e');
      return {
        'success': false,
        'message': 'An unexpected error occurred: ${e.toString()}',
      };
    }
  }

  // Teams
  Future<Map<String, dynamic>> createTeam(Map<String, dynamic> teamData) async {
    try {
      final response = await dio.post('/teams', data: teamData);
      final responseBody = response.data;

      if (response.statusCode == 201 && responseBody['success']) {
        return {
          'success': true,
          'message': responseBody['message'],
          'team': Team.fromJson(responseBody['team']),
        };
      } else {
        return {
          'success': false,
          'message': responseBody['message'] ?? 'Team creation failed',
        };
      }
    } on DioException catch (e) {
      print('Create Team Error (DioException): $e');
      if (e.response != null) {
        return {
          'success': false,
          'message': e.response!.data['message'] ??
              'Server error during team creation',
        };
      } else {
        return {
          'success': false,
          'message': 'Network error during team creation: ${e.message}',
        };
      }
    } catch (e) {
      print('Create Team Unexpected Error: $e');
      return {
        'success': false,
        'message': 'An unexpected error occurred: ${e.toString()}',
      };
    }
  }

  Future<List<Team>> getTeams() async {
    try {
      final response = await dio.get('/teams');
      final responseBody = response.data;

      if (response.statusCode == 200 && responseBody['success']) {
        List<dynamic> teamJson = responseBody['teams'];
        return teamJson.map((json) => Team.fromJson(json)).toList();
      } else {
        throw Exception(responseBody['message'] ?? 'Failed to load teams');
      }
    } on DioException catch (e) {
      print('Get Teams Error (DioException): $e');
      if (e.response != null) {
        throw Exception(
            e.response!.data['message'] ?? 'Server error fetching teams');
      } else {
        throw Exception('Network error: ${e.message}');
      }
    } catch (e) {
      print('Get Teams Unexpected Error: $e');
      rethrow;
    }
  }

  Future<Team> getTeamById(String teamId) async {
    try {
      final response = await dio.get('/teams/$teamId');
      final responseBody = response.data;

      if (response.statusCode == 200 && responseBody['success']) {
        return Team.fromJson(responseBody['team']);
      } else {
        throw Exception(responseBody['message'] ?? 'Failed to load team');
      }
    } on DioException catch (e) {
      print('Get Team By ID Error (DioException): $e');
      if (e.response != null) {
        throw Exception(
            e.response!.data['message'] ?? 'Server error fetching team by ID');
      } else {
        throw Exception('Network error: ${e.message}');
      }
    } catch (e) {
      print('Get Team By ID Unexpected Error: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateTeam(
      String teamId, Map<String, dynamic> teamData) async {
    try {
      final response = await dio.put('/teams/$teamId', data: teamData);
      final responseBody = response.data;

      if (response.statusCode == 200 && responseBody['success']) {
        return {
          'success': true,
          'message': responseBody['message'],
          'team': Team.fromJson(responseBody['team']),
        };
      } else {
        return {
          'success': false,
          'message': responseBody['message'] ?? 'Failed to update team',
        };
      }
    } on DioException catch (e) {
      print('Update Team Error (DioException): $e');
      if (e.response != null) {
        return {
          'success': false,
          'message':
              e.response!.data['message'] ?? 'Server error during team update',
        };
      } else {
        return {
          'success': false,
          'message': 'Network error during team update: ${e.message}',
        };
      }
    } catch (e) {
      print('Update Team Unexpected Error: $e');
      return {
        'success': false,
        'message': 'An unexpected error occurred: ${e.toString()}',
      };
    }
  }

  Future<Map<String, dynamic>> deleteTeam(String teamId) async {
    try {
      final response = await dio.delete('/teams/$teamId');
      final responseBody = response.data;

      if (response.statusCode == 200 && responseBody['success']) {
        return {'success': true, 'message': responseBody['message']};
      } else {
        return {
          'success': false,
          'message': responseBody['message'] ?? 'Failed to delete team',
        };
      }
    } on DioException catch (e) {
      print('Delete Team Error (DioException): $e');
      if (e.response != null) {
        return {
          'success': false,
          'message': e.response!.data['message'] ??
              'Server error during team deletion',
        };
      } else {
        return {
          'success': false,
          'message': 'Network error during team deletion: ${e.message}',
        };
      }
    } catch (e) {
      print('Delete Team Unexpected Error: $e');
      return {
        'success': false,
        'message': 'An unexpected error occurred: ${e.toString()}',
      };
    }
  }

  // Added back: Teams for Member
  Future<List<Team>> getTeamsForMember(String memberId) async {
    try {
      final response = await dio.get('/teams/member/$memberId');
      final responseBody = response.data;

      if (response.statusCode == 200 && responseBody['success']) {
        List<dynamic> teamJson = responseBody['teams'];
        return teamJson.map((json) => Team.fromJson(json)).toList();
      } else {
        throw Exception(
            responseBody['message'] ?? 'Failed to load teams for member');
      }
    } on DioException catch (e) {
      print('Get Teams For Member Error (DioException): $e');
      if (e.response != null) {
        throw Exception(e.response!.data['message'] ??
            'Server error fetching teams for member');
      } else {
        throw Exception('Network error: ${e.message}');
      }
    } catch (e) {
      print('Get Teams For Member Unexpected Error: $e');
      rethrow;
    }
  }

  // Added back: Teams for Leader
  Future<List<Team>> getTeamsForLeader(String leaderId) async {
    try {
      final response = await dio.get('/teams/leader/$leaderId');
      final responseBody = response.data;

      if (response.statusCode == 200 && responseBody['success']) {
        List<dynamic> teamJson = responseBody['teams'];
        if (kDebugMode) {
          print('API Service: Teams for Leader Raw JSON: $teamJson');
        }
        return teamJson.map((json) => Team.fromJson(json)).toList();
      } else {
        throw Exception(
            responseBody['message'] ?? 'Failed to load teams for leader');
      }
    } on DioException catch (e) {
      print('Get Teams For Leader Error (DioException): $e');
      if (e.response != null) {
        throw Exception(e.response!.data['message'] ??
            'Server error fetching teams for leader');
      } else {
        throw Exception('Network error: ${e.message}');
      }
    } catch (e) {
      print('Get Teams For Leader Unexpected Error: $e');
      rethrow;
    }
  }

  // Racks
  Future<void> createRack(Map<String, dynamic> rackData) async {
    try {
      final response = await dio.post('/racks', data: rackData);
      final responseData = response.data;
      if (response.statusCode == 201 && responseData['success']) {
        print('Rack created successfully!');
        return;
      } else {
        throw Exception(responseData['message'] ??
            'Failed to create rack: ${response.statusCode}');
      }
    } on DioException catch (e) {
      print('Create Rack Error (DioException): $e');
      if (e.response != null) {
        throw Exception(
            e.response!.data['message'] ?? 'Server error creating rack');
      } else {
        throw Exception('Network error creating rack: ${e.message}');
      }
    } catch (e) {
      print('Create Rack Unexpected Error: $e');
      rethrow;
    }
  }
  // In api_service.dart

// In your api_service.dart file
  Future<RackResponse> getRacks({
    String? teamId,
    String? siteName,
    String? scannedById,
    required int page,
    required int limit,
    String? search,
    String? date,
  }) async {
    print('Fetching racks with page: $page, limit: $limit, search: "$search"');
    try {
      final Map<String, dynamic> queryParameters = {
        'page': page,
        'limit': limit,
      };

      if (teamId != null && teamId.isNotEmpty)
        queryParameters['teamId'] = teamId;
      if (siteName != null && siteName.isNotEmpty)
        queryParameters['siteName'] = siteName;
      if (scannedById != null && scannedById.isNotEmpty)
        queryParameters['scannedById'] = scannedById;
      if (search != null && search.isNotEmpty)
        queryParameters['search'] = search;
      if (date != null && date.isNotEmpty) queryParameters['date'] = date;
      final response =
          await dio.get('/racks', queryParameters: queryParameters);
      final responseData = response.data;

      if (response.statusCode == 200 && responseData['success']) {
        List<dynamic> rackJsonList;
        final dynamic data = responseData['data'];

        if (data is List) {
          rackJsonList = data;
        } else if (data is Map) {
          rackJsonList = data.values.toList();
        } else {
          rackJsonList = [];
        }

        final racks = rackJsonList
            .map((json) => Rack.fromJson(json as Map<String, dynamic>))
            .toList();

        final totalCount = JsonParsers.parseInt(responseData['count']);

        return RackResponse(racks: racks, totalCount: totalCount);
      } else {
        throw Exception(responseData['message'] ?? 'Failed to load racks');
      }
    } on DioException catch (e) {
      final errorMessage =
          e.response?.data?['message'] ?? 'Server error fetching racks';
      throw Exception(errorMessage);
    } catch (e) {
      print('❌ Unexpected error in getRacks: $e');
      rethrow;
    }
  }

  // ===================================================================
  // FUNCTION 2: FOR THE "DOWNLOAD" BUTTON (FETCHES ALL RECORDS)
  // Add this new function to your class.
  // ===================================================================
  Future<List<Rack>> exportAllRacks({
    String? teamId,
    String? search,
    String? date,
  }) async {
    print('Exporting all racks...');
    try {
      final queryParameters = <String, dynamic>{};
      if (teamId != null && teamId.isNotEmpty)
        queryParameters['teamId'] = teamId;
      if (search != null && search.isNotEmpty)
        queryParameters['search'] = search;
      if (date != null && date.isNotEmpty) queryParameters['date'] = date;

      final response =
          await dio.get('/racks/export', queryParameters: queryParameters);
      final responseData = response.data;

      if (response.statusCode == 200 && responseData['success']) {
        final List<dynamic> rackJsonList = responseData['data'];
        return rackJsonList
            .map((json) => Rack.fromJson(json as Map<String, dynamic>))
            .toList();
      } else {
        throw Exception(responseData['message'] ?? 'Failed to export racks');
      }
    } catch (e) {
      // ... your error handling
      rethrow;
    }
  }

  Future<Rack> getRackById(String rackId) async {
    try {
      final response = await dio.get('/racks/$rackId');
      final responseData = response.data;

      if (response.statusCode == 200 && responseData['success']) {
        return Rack.fromJson(responseData['rack']);
      } else {
        throw Exception(responseData['message'] ?? 'Failed to load rack');
      }
    } on DioException catch (e) {
      print('Get Rack By ID Error (DioException): $e');
      if (e.response != null) {
        throw Exception(
            e.response!.data['message'] ?? 'Server error fetching rack by ID');
      } else {
        throw Exception('Network error fetching rack by ID: ${e.message}');
      }
    } catch (e) {
      print('Get Rack By ID Unexpected Error: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateRack(
      String rackId, Map<String, dynamic> rackData) async {
    try {
      final response = await dio.put('/racks/$rackId', data: rackData);
      final responseData = response.data;
      if (response.statusCode == 200 && responseData['success']) {
        return responseData;
      } else {
        throw Exception(responseData['message'] ?? 'Failed to update rack');
      }
    } on DioException catch (e) {
      print('Update Rack Error (DioException): $e');
      if (e.response != null) {
        throw Exception(
            e.response!.data['message'] ?? 'Server error updating rack');
      } else {
        throw Exception('Network error updating rack: ${e.message}');
      }
    } catch (e) {
      print('Update Rack Unexpected Error: $e');
      rethrow;
    }
  }

  Future<void> deleteRack(String rackId) async {
    try {
      final response = await dio.delete('/racks/$rackId');
      final responseData = response.data;

      if (response.statusCode == 200 && responseData['success']) {
        return;
      } else {
        throw Exception(responseData['message'] ?? 'Failed to delete rack');
      }
    } on DioException catch (e) {
      print('Delete Rack Error (DioException): $e');
      if (e.response != null) {
        throw Exception(
            e.response!.data['message'] ?? 'Server error deleting rack');
      } else {
        throw Exception('Network error deleting rack: ${e.message}');
      }
    } catch (e) {
      print('Delete Rack Unexpected Error: $e');
      rethrow;
    }
  }

// Add this function to your ApiService class
  Future<Map<String, int>> getTotalScanCounts(String teamId) async {
    try {
      final response = await dio
          .get('/racks/scancounts', queryParameters: {'teamId': teamId});

      if (response.data['success'] == true) {
        final List<dynamic> countsData = response.data['data'];
        return {
          for (var item in countsData)
            (item['userName'] ?? 'Unknown') as String: item['count'] as int
        };
      } else {
        throw Exception('Failed to load scan counts');
      }
    } catch (e) {
      print('Error fetching scan counts: $e');
      return {}; // Return empty map on failure
    }
  } //

  Future<Map<String, ({int count, DateTime? firstScan})>> getFirstScanByUser({
    required String teamId,
    required DateTime date,
  }) async {
    try {
      final response = await dio.get(
        '/racks/first-scan-by-user',
        queryParameters: {
          'teamId': teamId,
          'date': DateFormat('yyyy-MM-dd').format(date),
        },
      );

      print('getFirstScanByUser response: ${response.data}');

      if (response.statusCode != 200) {
        throw Exception(response.data['error'] ?? 'API Error');
      }

      // Handle different response formats
      Map<String, dynamic> data;
      if (response.data is Map<String, dynamic>) {
        // Check if response has a 'data' field like getTotalScanCounts
        if (response.data.containsKey('success') &&
            response.data['success'] == true) {
          data = response.data['data'] ?? {};
        } else if (response.data.containsKey('data')) {
          data = response.data['data'] ?? {};
        } else {
          data = response.data;
        }
      } else {
        throw Exception('Invalid response format');
      }

      return data.map((user, value) {
        if (value is Map<String, dynamic>) {
          DateTime? firstScanTime;
          if (value['firstScan'] != null) {
            try {
              // Parse the datetime and ensure it's treated as UTC if no timezone info
              final dateTimeString = value['firstScan'];
              if (dateTimeString.contains('Z') ||
                  dateTimeString.contains('+')) {
                // Already has timezone info
                firstScanTime = DateTime.parse(dateTimeString);
              } else {
                // Assume it's UTC if no timezone specified
                firstScanTime = DateTime.parse(dateTimeString + 'Z');
              }
            } catch (e) {
              print('Error parsing datetime: ${value['firstScan']}, error: $e');
              firstScanTime = null;
            }
          }

          return MapEntry(
            user,
            (count: value['count'] ?? 0, firstScan: firstScanTime),
          );
        } else {
          // Handle case where value might be just a number
          return MapEntry(
            user,
            (count: value is int ? value : 0, firstScan: null),
          );
        }
      });
    } catch (e) {
      print('Error in getFirstScanByUser: $e');
      return {}; // Return empty map on error
    }
  }

  //save exported racks
  Future<Map<String, dynamic>> saveExportedRacks(
      List<Map<String, dynamic>> rows) async {
    final response =
        await dio.post('/exported-rack-views/rack-view', data: {"rows": rows});
    return response.data;
  }

  //save exported racks snapshot
  Future<Map<String, dynamic>> saveExportedRacksSnapshot({
    required List<Map<String, dynamic>> snapshotsData,
    required String teamId,
    required String siteName,
  }) async {
    try {
      final response = await dio.post('/exported-racks-snapshot', data: {
        'snapshots': snapshotsData,
        'teamId': teamId,
        'siteName': siteName,
      });
      return response.data;
    } on DioException catch (e) {
      return {
        'success': false,
        'message':
            e.response?.data['message'] ?? 'Server error saving snapshot',
      };
    }
  }

  //complete team work
  Future<Map<String, dynamic>> completeTeamWork(String teamId) async {
    try {
      final response = await dio.put('/teams/$teamId/complete');
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      if (e.response?.data is Map<String, dynamic>) {
        return e.response!.data;
      }
      return {
        'success': false,
        'message': e.message ?? 'Unknown error occurred',
      };
    }
  }

  Future<bool> getTeamWorkStatus(String teamId) async {
    try {
      final response = await dio.get('/teams/$teamId/status');
      if (response.data['success'] == true) {
        return response.data['isSubmitted'] ?? false;
      }
      return false;
    } catch (e) {
      // If the check fails, assume it's not submitted to be safe
      return false;
    }
  }

  Future<Map<String, dynamic>> uploadMasterDescriptions(
      List<Map<String, dynamic>> entries, String filename) async {
    final response = await _dio.post('/masterdesc/upload', data: {
      'entries': entries,
      'filename': filename,
    });
    return response.data;
  }

  Future<Map<String, dynamic>> getUploadedFilesMetadata() async {
    final response = await _dio.get('/masterdesc/files');
    return response.data;
  }

  Future<Map<String, dynamic>> deleteUploadedFile(String fileId) async {
    final response = await _dio.delete('/masterdesc/files/$fileId');
    return response.data;
  }

// In api_service.dart

  Future<Map<String, dynamic>?> getRackByPartNo(
      String siteName, String partNo) async {
    try {
      final response = await _dio.get('/racks/team/$siteName/part/$partNo');

      // Check for success and that the response contains the expected structure.
      if (response.statusCode == 200 &&
          response.data != null &&
          response.data['success'] == true) {
        // ✅ CORRECTED: Return the nested 'data' object, which contains the rack details.
        return response.data['data'] as Map<String, dynamic>;
      }

      // If conditions aren't met, it's not a valid rack response.
      return null;
    } on DioException catch (e) {
      // A 404 'Not Found' is expected for new parts, so we just return null.
      if (e.response?.statusCode == 404) {
        return null;
      }
      // For any other error, re-throw it.
      rethrow;
    }
  }

  void dispose() {
    if (_initialized) {
      _dio.close();
    }
  }

  Future getUserStats(String s, {String? date}) async {}
}
