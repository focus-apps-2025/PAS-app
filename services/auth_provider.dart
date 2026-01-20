import 'package:flutter/material.dart';
import '../models/user.dart';
import '../services/api_service.dart';
import '../services/auth_manager.dart';

class AuthProvider extends ChangeNotifier {
  final ApiService _apiService = ApiService(); 
  final AuthManager _authManager = AuthManager();

  User? _currentUser;
  bool _isLoading = false;
  String? _errorMessage;

  User? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _currentUser != null;

  // Initialize and try silent refresh on app start
  AuthProvider() {
    _trySilentRefresh();
  }

  Future<void> _trySilentRefresh() async {
    _setLoading(true);
    _clearError();

    try {
      final response = await _apiService.refreshToken(); // Implement this in ApiService
      final newAccessToken = response['accessToken'] as String;
      final userJson = response['user'] as Map<String, dynamic>;
      final user = User.fromJson(userJson);

      await _authManager.saveAuthToken(newAccessToken);
      await _authManager.saveCurrentUser(user);

      _currentUser = user;
    } catch (e) {
      await _authManager.logout();
      _currentUser = null;
    } finally {
      _setLoading(false);
      notifyListeners();
    }
  }

  Future<bool> login(String email, String password) async {
    _setLoading(true);
    _clearError();

    final result = await _apiService.login(email, password);
    _setLoading(false);

    if (result['success']) {
      _currentUser = result['user'] as User;
      notifyListeners();
      return true;
    } else {
      _errorMessage = result['message'];
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    _setLoading(true);
    await _apiService.logout();
    _currentUser = null;
    _clearError();
    _setLoading(false);
    notifyListeners();
  }

  Future<bool> registerUser(User user, String password) async {
    _setLoading(true);
    _clearError();

    final result = await _apiService.registerUser(user, password);
    _setLoading(false);

    if (result['success']) {
      return true;
    } else {
      _errorMessage = result['message'];
      notifyListeners();
      return false;
    }
  }

  Future<List<User>> getAllUsers() async {
    try {
      _setLoading(true);
      _clearError();

      final users = await _apiService.getAllUsers();
      _setLoading(false);

      return users;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      notifyListeners();
      return [];
    }
  }

  Future<List<User>> getUsersByRole(String role) async {
    try {
      _setLoading(true);
      _clearError();

      final users = await _apiService.getUsersByRole(role);
      _setLoading(false);

      return users;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      notifyListeners();
      return [];
    }
  }

  Future<bool> updateUser(String userId, Map<String, dynamic> userData) async {
    _setLoading(true);
    _clearError();

    final result = await _apiService.updateUser(userId, userData);
    _setLoading(false);

    if (result['success']) {
      if (_currentUser != null && _currentUser!.id == userId) {
        _currentUser = result['user'] as User;
        await _authManager.saveCurrentUser(_currentUser!);
      }
      notifyListeners();
      return true;
    } else {
      _errorMessage = result['message'];
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteUser(String userId) async {
    _setLoading(true);
    _clearError();

    final result = await _apiService.deleteUser(userId);
    _setLoading(false);

    if (result['success']) {
      notifyListeners();
      return true;
    } else {
      _errorMessage = result['message'];
      notifyListeners();
      return false;
    }
  }

  void _setLoading(bool value) {
    if (_isLoading == value) return;
    _isLoading = value;
    notifyListeners();
  }

  void _clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }
}
