// lib/auth_manager.dart (only showing the change, keep the rest as is)

import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert'; // For json.encode and json.decode
import 'package:pas/models/user.dart'; // Import your User model

class AuthManager {
  static final AuthManager _instance = AuthManager._internal();

  factory AuthManager() {
    return _instance;
  }

  AuthManager._internal();

  static const String _authTokenKey = 'jwt_token';
  static const String _currentUserKey = 'user_data';
  static const String _refreshTokenKey = 'refresh_token';

// Save refresh token
Future<void> saveRefreshToken(String token) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_refreshTokenKey, token);
}

// Get refresh token
Future<String?> getRefreshToken() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString(_refreshTokenKey);
}

// Clear refresh token
Future<void> clearRefreshToken() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(_refreshTokenKey);
}

// Extend saveUserSession to save refresh token too
Future<void> saveUserSession(String accessToken, String refreshToken, User user) async {
  await saveAuthToken(accessToken);
  await saveRefreshToken(refreshToken);
  await saveCurrentUser(user);
}

// Extend clearUserSession to clear refresh token
Future<void> clearUserSession() async {
  await clearAuthToken();
  await clearRefreshToken();
  await clearCurrentUser();
}


  // --- Token Management ---
  Future<void> saveAuthToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_authTokenKey, token);
  }

  Future<String?> getAuthToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_authTokenKey);
  }

  Future<void> clearAuthToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_authTokenKey);
  }

  // --- Current User Data Management ---
  Future<void> saveCurrentUser(User user) async {
    final prefs = await SharedPreferences.getInstance();
    final userJson = json.encode(user.toJson());
    await prefs.setString(_currentUserKey, userJson);
  }

  Future<User?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final userJson = prefs.getString(_currentUserKey);
    if (userJson != null) {
      final Map<String, dynamic> userData = json.decode(userJson);
      return User.fromJson(userData);
    }
    return null;
  }

  Future<void> clearCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_currentUserKey);
  }

  // --- Combined Session Management ---

  /// Saves both the authentication token and current user data after successful login.
  // **MODIFIED LINE HERE**
  

  Future<void> logout() async {
    await clearUserSession();
  }

  Future<bool> isLoggedIn() async {
    final token = await getAuthToken();
    final user = await getCurrentUser(); // Check if user data is also present
    return token != null && user != null; // User is logged in if token and user data exist
  }
}