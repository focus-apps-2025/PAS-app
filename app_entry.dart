// lib/app_entry.dart

import 'package:flutter/material.dart';
import 'package:pas/models/user.dart';
import 'package:pas/screen/admin/admin_dashboard.dart';
import 'package:pas/screen/splash_screen.dart';
import 'package:pas/screen/login_screen.dart';
import 'package:pas/screen/teammember/teammember.dart';
import 'package:pas/screen/teamleader/tl_dashboard.dart';
import 'package:pas/services/auth_manager.dart';

class AppEntry extends StatefulWidget {
  const AppEntry({super.key});

  @override
  State<AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<AppEntry> {
  // We use a Future to handle the async check for the current user
  late Future<User?> _userFuture;

  @override
  void initState() {
    super.initState();
    // Start checking for the user as soon as this widget is created
    _userFuture = AuthManager().getCurrentUser();
  }

  @override
  Widget build(BuildContext context) {
    // FutureBuilder will wait for the user check to complete
    return FutureBuilder<User?>(
      future: _userFuture,
      builder: (context, snapshot) {
        // While we are waiting, we can show a simple loader
        // (The native splash screen will cover this anyway)
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        // Once the check is done, determine the correct home screen
        Widget homeScreen;
        final user = snapshot.data;

        if (user != null) {
          switch (user.role.toLowerCase()) {
            case 'admin':
              homeScreen = const AdminDashboard();
              break;
            case 'team_leader':
              homeScreen = const TeamLeaderDashboard();
              break;
            case 'team_member':
              homeScreen = const TeamMemberDashboard();
              break;
            default:
              homeScreen = const LoginScreen();
          }
        } else {
          homeScreen = const LoginScreen();
        }

        // Finally, show the animated splash screen with the correct
        // home screen passed to it, ready to be revealed.
        return AnimatedSplashScreen(child: homeScreen);
      },
    );
  }
}