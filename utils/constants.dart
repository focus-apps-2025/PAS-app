class ApiConstants {
  // Replace this with your actual backend URL when you deploy
  static const String baseUrl = 'http://localhost:3000/api';
  
  // For Android emulator, use: http://10.0.2.2:3000/api
  // For iOS simulator, use: http://localhost:3000/api
  // For real device, use your computer's IP: http://192.168.1.x:3000/api
  
  // Auth endpoints
  static const String adminLogin = '$baseUrl/admin/login';
  
  // Admin endpoints
  static const String getTeamLeaders = '$baseUrl/admin/team-leaders';
  static const String addTeamLeader = '$baseUrl/admin/add-team-leader';
  static const String getTeams = '$baseUrl/admin/teams';
}

class AppConstants {
  static const String appName = 'Team Management System';
  static const String adminRole = 'admin';
  static const String teamLeaderRole = 'team_leader';
  static const String teamMemberRole = 'team_member';
}

class StorageKeys {
  static const String authToken = 'auth_token';
  static const String userRole = 'user_role';
  static const String userName = 'user_name';
  static const String userEmail = 'user_email';
}