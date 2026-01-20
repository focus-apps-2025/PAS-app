import 'package:flutter/material.dart';
import 'package:pas/services/api_service.dart';
import 'package:pas/screen/admin/user_management_screen.dart';
import 'package:pas/screen/teamleader/team_management_screen.dart';
import 'package:pas/screen/admin/masterdesc.dart';
import 'package:pas/services/auth_manager.dart';
import 'package:pas/screen/login_screen.dart';

// Colors
class AppColors {
  static const primaryColor = Color(0xFF004F98);
  static const primaryLight = Color(0xFF1976D2);
  static const primaryDark = Color.fromARGB(255, 23, 88, 153);
  static const backgroundColor = Color(0xFFFAFBFC);
  static const cardColor = Colors.white;
  static const surfaceColor = Color(0xFFF8F9FA);
  static const textPrimary = Color(0xFF1A1A1A);
  static const textSecondary = Color(0xFF6B7280);
  static const textMuted = Color(0xFF9CA3AF);
  static const dividerColor = Color(0xFFE5E7EB);
  static const shadowColor = Color.fromRGBO(0, 79, 152, 0.08);
  static const successColor = Color(0xFF10B981);
  static const warningColor = Color(0xFFF59E0B);
  static const errorColor = Color(0xFFEF4444);
}

// Typography
class AppTextStyles {
  static const headline1 = TextStyle(
    fontSize: 34,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
    letterSpacing: -0.5,
  );

  static const headline2 = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
    letterSpacing: -0.2,
  );

  static const subtitle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
    height: 1.4,
  );

  static const body1 = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
  );

  static const body2 = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  static const caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: AppColors.textMuted,
  );
}

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});
  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard>
    with TickerProviderStateMixin {
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  int activeUsers = 0;
  int activeTeams = 0;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 700),
      vsync: this,
    );
    _fadeAnimation =
        CurvedAnimation(parent: _fadeController, curve: Curves.easeInOut);
    _fadeController.forward();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    try {
      setState(() => isLoading = true);
      final apiService = ApiService();
      final users = await apiService.getAllUsers();
      final teams = await apiService.getTeams();
      setState(() {
        activeUsers = users.length;
        activeTeams = teams.length;
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        activeUsers = 0;
        activeTeams = 0;
        isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  Future<void> _logout(BuildContext context) async {
    final bool? shouldLogout = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text("Confirm Logout", style: AppTextStyles.headline2),
        content: const Text(
          "Are you sure you want to logout?",
          style: AppTextStyles.body2,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel", style: AppTextStyles.body2),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryColor,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text("Logout", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (shouldLogout == true) {
      await AuthManager().logout();
      if (mounted) {
        Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const LoginScreen()),
            (route) => false,
          );

      }
    }
  }

  Widget _buildProfileDropdown() {
    return PopupMenuButton<String>(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      offset: const Offset(-10, 45),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.primaryColor.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Icon(
          Icons.account_circle,
          color: AppColors.primaryColor,
          size: 24,
        ),
      ),
      itemBuilder: (BuildContext context) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColors.primaryColor.withOpacity(0.1),
                  child: const Icon(
                    Icons.admin_panel_settings,
                    color: AppColors.primaryColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Administrator',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        'admin@company.com',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'logout',
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.errorColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(
                  Icons.logout_rounded,
                  color: AppColors.errorColor,
                  size: 16,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Logout',
                style: TextStyle(
                  color: AppColors.errorColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
      onSelected: (String value) {
        if (value == 'logout') {
          _logout(context);
        }
      },
    );
  }

  Widget _buildStatsCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    bool isLoading = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.cardColor,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: AppColors.shadowColor, blurRadius: 14, offset: Offset(0, 6))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: color.withOpacity(0.12),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 12),
          isLoading
              ? const CircularProgressIndicator(
                  strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryColor))
              : Text(value, style: AppTextStyles.headline2.copyWith(fontSize: 20)),
          const SizedBox(height: 6),
          Text(title, style: AppTextStyles.body2),
        ],
      ),
    );
  }

  Widget _buildDashboardCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
    required Color iconColor,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.cardColor,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadowColor,
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: iconColor.withOpacity(0.1),
              child: Icon(icon, color: iconColor, size: 26),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTextStyles.body1),
                    const SizedBox(height: 4),
                    Text(subtitle,
                        style: AppTextStyles.body2,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                  ]),
            ),
            Icon(Icons.chevron_right, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }

  Widget _buildWelcomeSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      margin: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          colors: [AppColors.primaryColor, AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
              color: AppColors.primaryColor.withOpacity(0.25),
              blurRadius: 20,
              offset: Offset(0, 6))
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text("Welcome back, Admin!",
                style: AppTextStyles.headline2
                    .copyWith(color: Colors.white, fontSize: 20)),
            const SizedBox(height: 4),
            Text("Manage your workspace efficiently",
                style: AppTextStyles.body2.copyWith(color: Colors.white70)),
          ]),
          const Icon(Icons.admin_panel_settings,
              color: Colors.white, size: 40),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundColor,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                backgroundColor: AppColors.backgroundColor,
                elevation: 0,
                automaticallyImplyLeading: false,
                bottom: PreferredSize(
                  preferredSize: Size.fromHeight(1),
                  child: Divider(height: 1, color: AppColors.dividerColor),
                ),
                title: Text("Admin Dashboard",
                    style: AppTextStyles.headline2
                        .copyWith(color: AppColors.primaryColor)),
                actions: [
                  _buildProfileDropdown(),
                  const SizedBox(width: 16),
                ],
              ),
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    _buildWelcomeSection(),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("Quick Overview",
                                style: AppTextStyles.body1),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                    child: _buildStatsCard(
                                        title: "Active Users",
                                        value: activeUsers.toString(),
                                        icon: Icons.people_alt_outlined,
                                        color: AppColors.primaryColor,
                                        isLoading: isLoading)),
                                const SizedBox(width: 14),
                                Expanded(
                                    child: _buildStatsCard(
                                        title: "Teams",
                                        value: activeTeams.toString(),
                                        icon: Icons.groups_outlined,
                                        color: AppColors.successColor,
                                        isLoading: isLoading)),
                              ],
                            ),
                          ]),
                    ),
                    const SizedBox(height: 24),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("Management Tools",
                                style: AppTextStyles.body1),
                            const SizedBox(height: 14),
                            _buildDashboardCard(
                              title: "User Management",
                              subtitle:
                                  "Create, view, and manage all users and their roles.",
                              icon: Icons.people_alt_rounded,
                              iconColor: AppColors.primaryColor,
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          const UserManagementScreen()),
                                );
                              },
                            ),
                            _buildDashboardCard(
                              title: "Team Management",
                              subtitle:
                                  "Organize teams, assign leaders, and track progress.",
                              icon: Icons.groups,
                              iconColor: AppColors.successColor,
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          const TeamManagementScreen()),
                                );
                              },
                            ),
                            _buildDashboardCard(
                              title: "Master Descriptions",
                              subtitle:
                                  "Maintain part and item master descriptions easily.",
                              icon: Icons.description_outlined,
                              iconColor: AppColors.warningColor,
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => MasterDescriptionScreen()),
                                );
                              },
                            ),
                          ]),
                    ),
                    const SizedBox(height: 40),
                  ],
                ),
              )
            ],
          ),
        ),
      ),
    );
  }
}
