import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:pas/services/api_service.dart';
import 'package:pas/services/auth_manager.dart';
import 'package:pas/models/user.dart';
import 'package:pas/screen/admin/admin_dashboard.dart';
import 'package:pas/screen/teammember/teammember.dart';
import 'package:pas/screen/teamleader/tl_dashboard.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class AppColors {
  static const primaryColor = Color(0xFF004F98);
  static const primaryLight = Color(0xFF1976D2);
  static const primaryDark = Color(0xFF002B5C);
  static const backgroundColor = Color(0xFF004F98);
  static const cardColor = Colors.white;
  static const surfaceColor = Color(0xFFF8F9FA);
  static const accentColor = Color(0xFF06B6D4);
  static const textPrimary = Color(0xFF1A1A1A);
  static const textSecondary = Color(0xFF6B7280);
  static const textMuted = Color(0xFF9CA3AF);
  static const inputFillColor = Color(0xFFF3F4F6);
  static const error = Color(0xFFEF4444);
  static const success = Color(0xFF10B981);
  static const dividerColor = Color(0xFFE5E7EB);
  static const shadowColor = Color.fromRGBO(0, 79, 152, 0.08);
  static const white = Color(0xFFFFFFFF);
}

class _LoginScreenState extends State<LoginScreen> {
  final ApiService _apiService = ApiService();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool isLoading = false;
  bool _isPasswordVisible = false;
  
  // ADDED: Track validation errors
  String? _emailError;
  String? _passwordError;

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    
    // ADDED: Clear previous errors
    setState(() {
      _emailError = null;
      _passwordError = null;
    });
    
    setState(() => isLoading = true);

    try {
      final email = emailController.text.trim();
      final password = passwordController.text.trim();

      final Map<String, dynamic> result = await _apiService.login(email, password);

      if (result['success']) {
        final token = await AuthManager().getAuthToken();
        debugPrint('Token stored after login: $token');

        final User? currentUser = await AuthManager().getCurrentUser();
        if (currentUser != null && mounted) {
          _showToast('Login successful!', isSuccess: true);
          await Future.delayed(const Duration(milliseconds: 1200));
          switch (currentUser.role.toLowerCase()) {
            case 'admin':
              _navigate(const AdminDashboard());
              break;
            case 'team_leader':
              _navigate(const TeamLeaderDashboard());
              break;
            case 'team_member':
              _navigate(const TeamMemberDashboard());
              break;
            default:
              _showToast('Unknown role: ${currentUser.role}', isSuccess: false);
              await AuthManager().logout();
          }
        } else {
          _showToast('Failed to retrieve user data.', isSuccess: false);
          await AuthManager().logout();
        }
      } else {
        // ADDED: Enhanced error handling for specific cases
        final errorMessage = result['message'] ?? 'Login failed';
        _handleLoginError(errorMessage, email);
      }
    } catch (e) {
      // ADDED: Better network error handling
      _handleNetworkError(e.toString());
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  // ADDED: Handle specific login errors
  void _handleLoginError(String errorMessage, String email) {
    String userFriendlyMessage = errorMessage;
    
    // Map backend errors to user-friendly messages
    if (errorMessage.toLowerCase().contains('invalid credentials') ||
        errorMessage.toLowerCase().contains('wrong password') ||
        errorMessage.toLowerCase().contains('incorrect password')) {
      userFriendlyMessage = 'The password you entered is incorrect';
      setState(() {
        _passwordError = 'Incorrect password';
      });
    } else if (errorMessage.toLowerCase().contains('user not found') ||
               errorMessage.toLowerCase().contains('email not found') ||
               errorMessage.toLowerCase().contains('invalid email')) {
      userFriendlyMessage = 'No account found with this email address';
      setState(() {
        _emailError = 'Email not found';
      });
    } else if (errorMessage.toLowerCase().contains('inactive') ||
               errorMessage.toLowerCase().contains('disabled')) {
      userFriendlyMessage = 'Your account has been deactivated. Please contact administrator.';
    } else if (errorMessage.toLowerCase().contains('too many attempts')) {
      userFriendlyMessage = 'Too many failed attempts. Please try again later.';
    }
    
    _showToast(userFriendlyMessage, isSuccess: false);
  }

  // ADDED: Handle network errors
  void _handleNetworkError(String error) {
    String userFriendlyMessage;
    
    if (error.toLowerCase().contains('connection') ||
        error.toLowerCase().contains('network') ||
        error.toLowerCase().contains('unreachable')) {
      userFriendlyMessage = 'Network connection failed. Please check your internet.';
    } else if (error.toLowerCase().contains('timeout')) {
      userFriendlyMessage = 'Connection timeout. Please try again.';
    } else {
      userFriendlyMessage = 'An unexpected error occurred. Please try again.';
    }
    
    _showToast(userFriendlyMessage, isSuccess: false);
  }

  // ADDED: Enhanced email validation
  String? _validateEmail(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter your email';
    }
    
    // Basic email format validation
    final emailRegex = RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');
    if (!emailRegex.hasMatch(value)) {
      return 'Please enter a valid email address';
    }
    
    // Clear custom error if validation passes
    if (_emailError != null) {
      setState(() {
        _emailError = null;
      });
    }
    
    return null;
  }

  // ADDED: Enhanced password validation
  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter your password';
    }
    
    if (value.length < 3) {
      return 'Password must be at least 3 characters';
    }
    
    // Clear custom error if validation passes
    if (_passwordError != null) {
      setState(() {
        _passwordError = null;
      });
    }
    
    return null;
  }

  void _navigate(Widget destination) {
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      pageBuilder: (_, __, ___) => destination,
      transitionsBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: animation, child: child),
      transitionDuration: const Duration(milliseconds: 500),
    ));
  }

  void _showToast(String message, {required bool isSuccess}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(isSuccess ? Icons.check_circle : Icons.error,
                color: Colors.white, size: 20),
            const SizedBox(width: 12),
            Expanded(
                child: Text(message,
                    style: const TextStyle(color: Colors.white, fontSize: 14))),
          ],
        ),
        backgroundColor: isSuccess ? AppColors.success : AppColors.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 1), // Increased duration for error messages
      ),
    );
  }

  // ADDED: Clear errors when user starts typing
  void _onEmailChanged(String value) {
    if (_emailError != null) {
      setState(() {
        _emailError = null;
      });
    }
  }

  void _onPasswordChanged(String value) {
    if (_passwordError != null) {
      setState(() {
        _passwordError = null;
      });
    }
  }
  
  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: screenHeight,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Column(
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      ClipPath(
                        clipper: CustomShapeClipper(),
                        child: Container(
                          height: screenHeight * 0.53,
                          width: double.infinity,
                          decoration: const BoxDecoration(
                            image: DecorationImage(
                              image: AssetImage("assets/images/warehouse.png"),
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: screenHeight * 0.25,
                        child: Column(
                          children: [
                            Image.asset(
                              "assets/images/logo.png",
                              width: 80,
                            ),
                            const SizedBox(height: 1),
                            const Text(
                              "PAS",
                              style: TextStyle(
                                fontSize: 33,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const Text(
                              "PARTS AUDIT SYSTEM",
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white,
                                letterSpacing: 1.2,
                                decoration: TextDecoration.underline,
                                decorationColor: Colors.white,
                                decorationThickness: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const SizedBox(height: 10),
                        RichText(
                          textAlign: TextAlign.center,
                          text: const TextSpan(
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                              fontFamily: 'Roboto',
                            ),
                            children: <TextSpan>[
                              TextSpan(text: 'Welcome to '),
                              TextSpan(
                                text: 'PAS',
                                style: TextStyle(
                                  color: Color.fromARGB(255, 24, 79, 168),
                                  decoration: TextDecoration.underline,
                                  decorationColor: Color.fromARGB(255, 31, 95, 197),
                                  decorationThickness: 1.5
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          "Smart Auditing Simplified",
                          style: TextStyle(fontSize: 14, color: Colors.grey),
                        ),
                        const SizedBox(height: 30),
                        Form(
                          key: _formKey,
                          child: Column(
                            children: [
                              TextFormField(
                                controller: emailController,
                                decoration: InputDecoration(
                                  labelText: "Email",
                                  errorText: _emailError, // ADDED: Show custom errors
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: _emailError != null 
                                        ? const BorderSide(color: AppColors.error) 
                                        : const BorderSide(),
                                  ),
                                  errorBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(color: AppColors.error),
                                  ),
                                  focusedErrorBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(color: AppColors.error),
                                  ),
                                ),
                                validator: _validateEmail, // UPDATED: Enhanced validation
                                onChanged: _onEmailChanged, // ADDED: Clear errors on type
                              ),
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: passwordController,
                                obscureText: !_isPasswordVisible,
                                decoration: InputDecoration(
                                  labelText: "Password",
                                  errorText: _passwordError, // ADDED: Show custom errors
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: _passwordError != null 
                                        ? const BorderSide(color: AppColors.error) 
                                        : const BorderSide(),
                                  ),
                                  errorBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(color: AppColors.error),
                                  ),
                                  focusedErrorBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(color: AppColors.error),
                                  ),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _isPasswordVisible
                                          ? Icons.visibility_off
                                          : Icons.visibility,
                                      color: _passwordError != null 
                                          ? AppColors.error 
                                          : Colors.grey,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        _isPasswordVisible = !_isPasswordVisible;
                                      });
                                    },
                                  ),
                                ),
                                validator: _validatePassword, // UPDATED: Enhanced validation
                                onChanged: _onPasswordChanged, // ADDED: Clear errors on type
                              ),
                              const SizedBox(height: 24),
                              SizedBox(
                                width: double.infinity,
                                height: 50,
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color.fromARGB(255, 0, 74, 147),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: isLoading ? null : _login,
                                  child: isLoading
                                      ? const CircularProgressIndicator(
                                          color: Colors.white, strokeWidth: 2)
                                      : const Text(
                                          "LOGIN",
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                            color: Colors.white,
                                          ),
                                        ),
                                ),
                              ),
                              // ADDED: Forgot password hint
                              const SizedBox(height: 16),
                              Text(
                                "Having trouble logging in? Contact your administrator",
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                  fontStyle: FontStyle.italic,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const Padding(
                padding: EdgeInsets.only(bottom: 20.0),
                child: Text(
                  "©2025 PAS | All rights reserved",
                  style: TextStyle(
                    fontSize: 10, 
                    color: Color.fromARGB(255, 0, 74, 147),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CustomShapeClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final Path path = Path();
    path.lineTo(0, size.height * 0.80);
    path.quadraticBezierTo(
      size.width * 0.5,
      size.height + 60,
      size.width,
      size.height * 0.80,
    );
    path.lineTo(size.width, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(CustomClipper<Path> oldClipper) => false;
}