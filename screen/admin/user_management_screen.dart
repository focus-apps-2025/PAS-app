import 'package:flutter/material.dart';
import 'package:pas/models/user.dart';
import 'package:pas/services/api_service.dart';
import 'package:pas/screen/admin/create_edit_user_screen.dart';
import 'package:pas/services/auth_manager.dart';
import 'package:pas/utils/string_extensions.dart';

// Professional color palette matching your brand
class AppColors {
  static const primaryColor = Color(0xFF004F98);
  static const primaryLight = Color(0xFF1976D2);
  static const primaryDark = Color(0xFF003366);
  static const backgroundColor = Color(0xFFFAFBFC);
  static const cardColor = Colors.white;
  static const surfaceColor = Color(0xFFF8F9FA);
  static const textPrimary = Color(0xFF1A1A1A);
  static const textSecondary = Color(0xFF6B7280);
  static const textMuted = Color(0xFF9CA3AF);
  static const dividerColor = Color(0xFFE5E7EB);
  static const shadowColor = Color.fromRGBO(0, 79, 152, 0.08);
  static const successColor = Color.fromARGB(255, 16, 185, 109);
  static const tl = Color.fromRGBO(55, 171, 177, 0.078);
  static const warningColor = Color(0xFFF59E0B);
  static const errorColor = Color(0xFFEF4444);
  static const inactiveColor = Color(0xFF94A3B8);
}

// Professional typography
class AppTextStyles {
  static const headline1 = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
    letterSpacing: -0.6,
    height: 1.2,
  );

  static const headline2 = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
    letterSpacing: -0.3,
    height: 1.3,
  );

  static const body1 = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
    height: 1.4,
  );

  static const body2 = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
    height: 1.4,
  );

  static const caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textMuted,
    height: 1.3,
  );
}

class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({super.key});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen>
    with TickerProviderStateMixin {
  final ApiService _apiService = ApiService();
  late Future<List<User>> _usersFuture;
  User? _currentAdminUser;

  List<User>? _allUsers;
  String _searchText = '';
  String _selectedRoleFilter = 'all';
  bool _showActiveOnly = false;

  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.easeInOut),
    );
    _fadeController.forward();
    _loadUsersAndCurrentUser();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  Future<void> _loadUsersAndCurrentUser() async {
    _currentAdminUser = await AuthManager().getCurrentUser();
    setState(() {
      _usersFuture = _apiService.getAllUsers();
    });
  }

  void _refreshUsers() {
    _loadUsersAndCurrentUser();
  }

  Future<void> _showInfoDialog(String title, String message) async {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title, style: AppTextStyles.headline2),
        content: Text(message, style: AppTextStyles.body2),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryColor,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('OK', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteUser(User userToDelete) async {
    if (!mounted) return;

    if (userToDelete.role == 'admin') {
      try {
        final activeAdminsCount = await _apiService.getActiveAdminsCount();
        if (activeAdminsCount <= 1 && userToDelete.isActive) {
          await _showInfoDialog(
            'Deletion Restricted',
            'Cannot delete the last active administrator account.',
          );
          return;
        }
      } catch (e) {
        if (mounted) {
          await _showInfoDialog(
            'Error',
            'Error checking admin count: $e',
          );
        }
        return;
      }
    }

    if (_currentAdminUser == null) {
      _currentAdminUser = await AuthManager().getCurrentUser();
      if (_currentAdminUser == null) {
        if (mounted) {
          await _showInfoDialog(
            'Authentication Error',
            'Could not verify your identity. Please log in again.',
          );
        }
        return;
      }
    }

    if (_currentAdminUser!.id == userToDelete.id) {
      await _showInfoDialog(
        'Deletion Restricted',
        'You cannot delete your own account.',
      );
      return;
    }

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Confirm Deletion', style: AppTextStyles.headline2),
        content: Text(
          'Are you sure you want to delete ${userToDelete.name}? This action cannot be undone.',
          style: AppTextStyles.body2,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Cancel',
                style: AppTextStyles.body1
                    .copyWith(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.errorColor,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        final result = await _apiService.deleteUser(userToDelete.id);
        if (!mounted) return;

        if (result['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result['message'] ?? 'User deleted successfully!'),
              backgroundColor: AppColors.successColor,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
              behavior: SnackBarBehavior.floating,
            ),
          );
          _refreshUsers();
        } else {
          await _showInfoDialog(
            'Deletion Failed',
            result['message'] ?? 'Failed to delete user.',
          );
        }
      } catch (e) {
        if (!mounted) return;
        await _showInfoDialog(
          'Error',
          'Error deleting user: ${e.toString()}',
        );
      }
    }
  }

  void _navigateToCreateEditUser({User? user}) async {
    final result = await Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            CreateEditUserScreen(user: user),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: animation.drive(
              Tween(begin: const Offset(1.0, 0.0), end: Offset.zero)
                  .chain(CurveTween(curve: Curves.easeInOut)),
            ),
            child: child,
          );
        },
      ),
    );
    if (result == true) {
      _refreshUsers();
    }
  }

  Widget _buildFilters() {
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.dividerColor, width: 0.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowColor,
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // Role Filter
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.surfaceColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.dividerColor, width: 0.5),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedRoleFilter,
                  icon: const Icon(Icons.keyboard_arrow_down,
                      color: AppColors.textMuted, size: 20),
                  style: AppTextStyles.body2,
                  items: [
                    DropdownMenuItem(value: 'all', child: Text('All Roles')),
                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                    DropdownMenuItem(
                        value: 'team_leader', child: Text('Team Leader')),
                    DropdownMenuItem(
                        value: 'team_member', child: Text('Team Member')),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _selectedRoleFilter = value!;
                    });
                  },
                ),
              ),
            ),
          ),

          const SizedBox(width: 12),

          // Active Only Toggle
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: _showActiveOnly
                  ? AppColors.primaryColor.withOpacity(0.1)
                  : AppColors.surfaceColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: _showActiveOnly
                      ? AppColors.primaryColor.withOpacity(0.3)
                      : AppColors.dividerColor,
                  width: 0.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.visibility_rounded,
                  size: 18,
                  color: _showActiveOnly
                      ? AppColors.primaryColor
                      : AppColors.textMuted,
                ),
                const SizedBox(width: 6),
                Text(
                  'Active',
                  style: AppTextStyles.caption.copyWith(
                    color: _showActiveOnly
                        ? AppColors.primaryColor
                        : AppColors.textMuted,
                  ),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  width: 32,
                  height: 20,
                  child: Switch(
                    value: _showActiveOnly,
                    onChanged: (value) {
                      setState(() {
                        _showActiveOnly = value;
                      });
                    },
                    activeColor: AppColors.primaryColor,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserCard(User user) {
    final isCurrentUser = _currentAdminUser?.id == user.id;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isCurrentUser
              ? AppColors.primaryColor.withOpacity(0.3)
              : AppColors.dividerColor,
          width: isCurrentUser ? 1 : 0.5,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowColor,
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _navigateToCreateEditUser(user: user),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Avatar
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: _getAvatarColors(user.role),
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: _getAvatarColors(user.role)[0].withOpacity(0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      user.initialLetter,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 16),

                // User Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              user.name,
                              style: AppTextStyles.body1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isCurrentUser) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.primaryColor.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color:
                                      AppColors.primaryColor.withOpacity(0.3),
                                ),
                              ),
                              child: Text(
                                'You',
                                style: AppTextStyles.caption.copyWith(
                                  color: AppColors.primaryColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        user.email,
                        style: AppTextStyles.body2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: _getRoleColor(user.role).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              user.role.replaceAll('_', ' ').toCapitalized(),
                              style: AppTextStyles.caption.copyWith(
                                color: _getRoleColor(user.role),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: user.isActive
                                  ? AppColors.successColor
                                  : AppColors.inactiveColor,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            user.isActive ? 'Active' : 'Inactive',
                            style: AppTextStyles.caption.copyWith(
                              color: user.isActive
                                  ? AppColors.successColor
                                  : AppColors.inactiveColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 12),

                // Action Buttons
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildActionButton(
                      icon: Icons.edit_rounded,
                      color: AppColors.primaryColor,
                      onTap: () => _navigateToCreateEditUser(user: user),
                    ),
                    const SizedBox(width: 8),
                    _buildActionButton(
                      icon: Icons.delete_outline_rounded,
                      color: AppColors.errorColor,
                      onTap: () => _confirmDeleteUser(user),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Icon(icon, color: color, size: 18),
        ),
      ),
    );
  }

  List<Color> _getAvatarColors(String role) {
    switch (role) {
      case 'admin':
        return [AppColors.primaryColor, AppColors.primaryLight];
      case 'team_leader':
        return [
          const Color.fromARGB(255, 35, 80, 31),
          Color.fromARGB(255, 30, 70, 26)
        ];
      case 'team_member':
        return [
          const Color.fromARGB(255, 39, 39, 39),
          Color.fromARGB(255, 43, 42, 42)
        ];
      default:
        return [AppColors.textMuted, AppColors.textSecondary];
    }
  }

  Color _getRoleColor(String role) {
    switch (role) {
      case 'admin':
        return AppColors.primaryColor;
      case 'team_leader':
        return const Color.fromARGB(255, 40, 89, 48);
      case 'team_member':
        return const Color.fromARGB(255, 44, 44, 44);
      default:
        return AppColors.textMuted;
    }
  }

  List<User> _getFilteredUsers(List<User> users) {
    return users.where((user) {
      // Search filter
      final matchesSearch = _searchText.isEmpty ||
          user.name.toLowerCase().contains(_searchText.toLowerCase()) ||
          user.email.toLowerCase().contains(_searchText.toLowerCase());

      // Role filter
      final matchesRole =
          _selectedRoleFilter == 'all' || user.role == _selectedRoleFilter;

      // Active filter
      final matchesActive = !_showActiveOnly || user.isActive;

      return matchesSearch && matchesRole && matchesActive;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundColor,
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Column(
          children: [
            // Custom Navbar like Team Management Screen
            Container(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 10,
                left: 16,
                right: 16,
                bottom: 20,
              ),
              decoration: const BoxDecoration(
                color: AppColors.primaryColor,
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(25),
                  bottomRight: Radius.circular(25),
                ),
              ),
              child: Column(
                children: [
                  // Top row with back button, title and refresh
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.arrow_back_ios_new,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ),
                      const Expanded(
                        child: Center(
                          child: Text(
                            'User Management',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: _refreshUsers,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.refresh,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  
                  // Search Bar
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: TextField(
                      decoration: InputDecoration(
                        prefixIcon: Icon(Icons.search, color: Colors.grey[400], size: 20),
                        hintText: 'Search by name or email...',
                        hintStyle: TextStyle(color: Colors.grey[400], fontSize: 14),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                      onChanged: (val) {
                        setState(() {
                          _searchText = val.trim();
                        });
                      },
                    ),
                  ),
                ],
              ),
            ),
            
            // Content
            Expanded(
              child: CustomScrollView(
                physics: const BouncingScrollPhysics(),
                slivers: [
                  // Filters
                  SliverToBoxAdapter(
                    child: _buildFilters(),
                  ),
                  
                  // Users List
                  SliverToBoxAdapter(
                    child: FutureBuilder<List<User>>(
                      future: _usersFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return Container(
                            margin: const EdgeInsets.symmetric(vertical: 40),
                            child: const Center(
                              child: CircularProgressIndicator(
                                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryColor),
                              ),
                            ),
                          );
                        }

                        if (snapshot.hasError) {
                          return Container(
                            margin: const EdgeInsets.all(20),
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: AppColors.errorColor.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.errorColor.withOpacity(0.3),
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.error_outline_rounded,
                                  color: AppColors.errorColor,
                                  size: 48,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'Error loading users',
                                  style: AppTextStyles.body1.copyWith(
                                    color: AppColors.errorColor,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '${snapshot.error}',
                                  style: AppTextStyles.body2,
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          );
                        }

                        if (!snapshot.hasData || snapshot.data!.isEmpty) {
                          return Container(
                            margin: const EdgeInsets.all(20),
                            padding: const EdgeInsets.all(32),
                            decoration: BoxDecoration(
                              color: AppColors.cardColor,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.dividerColor, width: 0.5),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.people_outline_rounded,
                                  color: AppColors.textMuted,
                                  size: 64,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'No users found',
                                  style: AppTextStyles.body1,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Get started by creating your first user',
                                  style: AppTextStyles.body2,
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          );
                        }

                        _allUsers = snapshot.data!;
                        final filteredUsers = _getFilteredUsers(_allUsers!);

                        if (filteredUsers.isEmpty) {
                          return Container(
                            margin: const EdgeInsets.all(20),
                            padding: const EdgeInsets.all(32),
                            decoration: BoxDecoration(
                              color: AppColors.cardColor,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.dividerColor, width: 0.5),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.search_off_rounded,
                                  color: AppColors.textMuted,
                                  size: 64,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'No users match your search',
                                  style: AppTextStyles.body1,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Try adjusting your filters or search terms',
                                  style: AppTextStyles.body2,
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          );
                        }

                        return Column(
                          children: [
                            // Results count
                            Container(
                              margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                              child: Row(
                                children: [
                                  Text(
                                    '${filteredUsers.length} user${filteredUsers.length == 1 ? '' : 's'}',
                                    style: AppTextStyles.caption.copyWith(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Users list
                            ...filteredUsers.map((user) => _buildUserCard(user)).toList(),

                            const SizedBox(height: 100), // Space for FAB
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryColor.withOpacity(0.3),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: FloatingActionButton.extended(
          onPressed: () => _navigateToCreateEditUser(),
          backgroundColor: AppColors.primaryColor,
          icon: const Icon(Icons.add_rounded, color: Colors.white),
          label: const Text(
            'Add User',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}
