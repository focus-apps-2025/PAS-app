import 'dart:async';
import 'dart:io';

import 'package:excel/excel.dart' as excel;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:pas/models/rack.dart';
import 'package:pas/models/user.dart';
import 'package:pas/screen/teamleader/edit_rack_screen.dart';
import 'package:pas/services/api_service.dart';
import 'package:pas/services/auth_manager.dart';

class ViewRackDetailsScreen extends StatefulWidget {
  final String? teamId;
  const ViewRackDetailsScreen({Key? key, this.teamId}) : super(key: key);

  @override
  State<ViewRackDetailsScreen> createState() => _ViewRackDetailsScreenState();
}

class _ViewRackDetailsScreenState extends State<ViewRackDetailsScreen> {
/* ─────────────────────────────  STATE  ───────────────────────────── */

  final ApiService _apiService = ApiService();
  User? _currentUser;

  // loading / error
  bool _isLoading = true;
  String? _errorMessage;

  // work-flow flags
  bool _isWorkSubmitted = false;

  // server-side total counts and first scan times for each user
  Map<String, ({int totalCount, DateTime? firstScanTime})> _serverUserStats =
      {};

  // pagination
  List<Rack> _currentPageRacks = [];
  int _totalRacks = 0;
  int _currentPage = 1;
  int _rowsPerPage = 20;
  _RackDataSource? _rackDataSource;

  // search and date filters
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  DateTime? _selectedDate;
  Timer? _debounce;

/* ───────────────────────  LIFECYCLE / FETCHING  ─────────────────────── */

  @override
  void initState() {
    super.initState();
    _loadUserDataAndFetchRacks();
    if (widget.teamId != null) _checkWorkStatus();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _loadUserDataAndFetchRacks() async {
    try {
      _currentUser = await AuthManager().getCurrentUser();
      if (_currentUser == null) throw Exception('User not logged in.');

      await Future.wait([
        _fetchUserStats(), // fills _serverUserStats with total counts and first scan times
        _fetchRacks(1), // fills page-wise data table
      ]);
    } catch (e) {
      if (mounted) _handleError('Failed to load user data: $e');
    }
  }

  Future<void> _fetchUserStats() async {
    if (widget.teamId == null) return;

    debugPrint("=== FETCHING USER STATS ===");
    debugPrint("TeamId: ${widget.teamId}");
    debugPrint("Selected Date: $_selectedDate");

    try {
      if (_selectedDate != null) {
        // If date is selected, use getFirstScanByUser API
        debugPrint("Calling getFirstScanByUser API");
        final stats = await _apiService.getFirstScanByUser(
          teamId: widget.teamId!,
          date: _selectedDate!,
        );

        debugPrint("getFirstScanByUser response: $stats");

        if (mounted) {
          setState(() {
            // Convert the API response to match your expected format
            _serverUserStats = stats.map((user, data) {
              debugPrint(
                  "Processing user: $user, count: ${data.count}, firstScan: ${data.firstScan}");
              return MapEntry(user, (
                totalCount: data.count,
                firstScanTime: data.firstScan,
              ));
            });
          });
          debugPrint("Updated _serverUserStats: $_serverUserStats");
        }
      } else {
        // If no date selected, use getTotalScanCounts API
        debugPrint("Calling getTotalScanCounts API");
        final counts = await _apiService.getTotalScanCounts(widget.teamId!);

        debugPrint("getTotalScanCounts response: $counts");

        if (mounted) {
          setState(() {
            // Convert the counts to match your expected format
            _serverUserStats = counts.map((user, count) {
              debugPrint("Processing user: $user, count: $count");
              return MapEntry(user, (
                totalCount: count,
                firstScanTime: null,
              ));
            });
          });
          debugPrint("Updated _serverUserStats: $_serverUserStats");
        }
      }
    } catch (e) {
      debugPrint("ERROR in _fetchUserStats: $e");
      debugPrint("Error details: ${e.toString()}");

      // Add temporary test data to verify UI works
      if (mounted) {
        setState(() {
          _serverUserStats = {
            'Test User 1': (totalCount: 100, firstScanTime: DateTime.now()),
            'Test User 2': (totalCount: 50, firstScanTime: null),
          };
        });
        debugPrint("Set fallback test data: $_serverUserStats");
      }
    }
    debugPrint("=== FETCH COMPLETE ===");
  }

  // Add this helper method to validate page numbers
  /*int _getValidPage(int requestedPage, int totalItems, int itemsPerPage) {
    if (totalItems == 0) return 1;

    final maxPage = (totalItems / itemsPerPage).ceil();
    return requestedPage.clamp(1, maxPage);
  }*/

  Future<void> _fetchRacks(int pageToFetch) async {
    if (!mounted) return;

    // DEBUG: Print current state before fetching
    debugPrint('=== FETCHING RACKS ===');
    debugPrint('Page: $_currentPage, Limit: $_rowsPerPage');
    debugPrint('Search: $_searchQuery');
    debugPrint('Date: $_selectedDate');

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await _apiService.getRacks(
        teamId: widget.teamId,
        page: pageToFetch,
        limit: _rowsPerPage,
        search: _searchQuery.isNotEmpty ? _searchQuery : null,
        date: _selectedDate != null
            ? DateFormat('yyyy-MM-dd').format(_selectedDate!)
            : null,
      );

      // DEBUG: Print response details
      debugPrint('=== RACKS RESPONSE ===');
      debugPrint('Total racks: ${response.totalCount}');
      debugPrint('Current page racks: ${response.racks.length}');

      if (mounted) {
        setState(() {
          _currentPageRacks = response.racks;
          _totalRacks = response.totalCount;

          // Handle case where we're on a page that doesn't exist
          /* if (_currentPageRacks.isEmpty && _currentPage > 1) {
            // If we're on page 2+ but got empty results, go back to page 1
            _currentPage = 1;
            // Don't fetch again here to avoid infinite loop
          }*/

          _rackDataSource = _RackDataSource(
            racks: _currentPageRacks,
            totalRacks: _totalRacks,
            rowsPerPage: _rowsPerPage,
            canEditDelete: _canEditDelete,
            onEdit: _navigateToEditScreen,
            onDelete: _showDeleteConfirmation,
          );
        });
      }
    } catch (e) {
      debugPrint('=== RACKS ERROR ===');
      debugPrint('Error: $e');

      // Handle JSON parsing errors specifically
      if (e.toString().contains('JSON') || e.toString().contains('format')) {
        if (mounted)
          _handleError('Invalid response from server. Please try again.');
      } else {
        if (mounted) _handleError('Failed to load rack details: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

/* ──────────────────────────────  HELPERS  ───────────────────────────── */

  void _handleError(String message) {
    setState(() {
      _errorMessage = message;
      _isLoading = false;
      _currentPageRacks = [];
      _totalRacks = 0;
    });
  }

  // debounced search
  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted || _searchQuery == query) return;
      setState(() {
        _searchQuery = query;
        _currentPage = 1; // RESET TO PAGE 1 WHEN SEARCH CHANGES
      });
      _fetchRacks(1);
    });
  }

  // Date picker for selecting filter date
  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            primaryColor: const Color(0xFF004f98),
            colorScheme: const ColorScheme.light(primary: Color(0xFF004f98)),
            buttonTheme:
                const ButtonThemeData(textTheme: ButtonTextTheme.primary),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
        _currentPage = 1; // RESET TO PAGE 1 WHEN DATE CHANGES
      });
      // Refresh both user stats and racks data
      await Future.wait([
        _fetchUserStats(),
        _fetchRacks(1),
      ]);
    }
  }

  // Clear selected date filter
  void _clearSelectedDate() {
    if (_selectedDate != null) {
      setState(() {
        _selectedDate = null;
        _currentPage = 1; // RESET TO PAGE 1 WHEN DATE IS CLEARED
      });
      // Refresh both user stats and racks data
      Future.wait([
        _fetchUserStats(),
        _fetchRacks(1),
      ]);
    }
  }

  Future<void> _checkWorkStatus() async {
    if (widget.teamId == null) return;
    final status = await _apiService.getTeamWorkStatus(widget.teamId!);
    if (mounted) setState(() => _isWorkSubmitted = status);
  }

  /* ----------  USER-COUNT SOURCE - FIXED  ---------- */
  // Return server-side statistics which include total counts and first scan times
  Map<String, ({DateTime? firstScanTime, int totalCount})>
      get _displayCountsWithFirstScan {
    return _serverUserStats;
  }

  // Helper method to get total scanned count across all users
  int get _totalScannedCount {
    return _serverUserStats.values
        .fold(0, (sum, stats) => sum + stats.totalCount);
  }

  Future<void> _handleFinishWork() async {
    if (_totalRacks == 0) {
      _showSnackBar('No racks to finish work for.', Colors.orange);
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Step 1: Fetch all records needed for the submission.
      _showSnackBar('Fetching all records for submission...', Colors.blue);
      final allRacksForSubmission =
          await _apiService.exportAllRacks(teamId: widget.teamId);

      if (allRacksForSubmission.isEmpty) {
        throw Exception('Could not fetch records to submit.');
      }

      // Step 2: Determine the teamId and siteName.
      String teamId =
          widget.teamId ?? allRacksForSubmission.first.team?.id ?? '';
      final String siteName = allRacksForSubmission.first.siteName;

      if (teamId.isEmpty) {
        throw Exception('No teamId found for these racks.');
      }
      if (!mounted) return;
      // Step 3: Show your custom confirmation dialog.
      final bool? confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) {
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                      color: Colors.green.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8)),
                  child: const Icon(Icons.check_circle,
                      color: Colors.green, size: 20),
                ),
                const SizedBox(width: 12),
                const Expanded(
                    child: Text('Confirm Finish Work',
                        style: TextStyle(fontSize: 18))),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RichText(
                  text: TextSpan(
                    style: const TextStyle(
                        fontSize: 14, color: Colors.black87, height: 1.4),
                    children: [
                      const TextSpan(
                          text:
                              'Are you sure you want to finish work for site '),
                      TextSpan(
                          text: '"$siteName"',
                          style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF004f98))),
                      const TextSpan(text: '?'),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.orange.withOpacity(0.3)),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(Icons.warning, color: Colors.orange, size: 16),
                        SizedBox(width: 8),
                        Expanded(
                            child: Text('This action will:',
                                style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: Colors.orange,
                                    fontSize: 13))),
                      ]),
                      SizedBox(height: 8),
                      Text(
                          '• Save a snapshot of all current rack data\n• Clear team members and leader from the team',
                          style: TextStyle(
                              fontSize: 12,
                              color: Colors.black87,
                              height: 1.3)),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              Row(children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: Text('Cancel',
                        style: TextStyle(
                            color: Colors.grey[600],
                            fontWeight: FontWeight.w500)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                        elevation: 0),
                    child: const Text('Finish Work',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
              ]),
            ],
          );
        },
      );

      // Step 4: If confirmed, proceed with the two-step API call.
      if (confirmed == true) {
        // Create the rows in the format expected by the backend
        final List<Map<String, dynamic>> exportRows =
            allRacksForSubmission.asMap().entries.map((entry) {
          int index = entry.key;
          Rack rack = entry.value;
          return {
            'sNo': index + 1, // Create the serial number here
            'location': rack.location,
            'rackNo': rack.rackNo,
            'partNo': rack.partNo,
            'nextQty': rack.nextQty,
            //'mrp': rack.mrp,
            'ndp': rack.ndp,
            'materialDescription': rack.materialDescription,
            'siteName': rack.siteName,
          };
        }).toList();

        // The rest of the function continues as before
        final snapshotResponse = await _apiService.saveExportedRacksSnapshot(
          snapshotsData: exportRows,
          teamId: teamId,
          siteName: siteName,
        );
        if (snapshotResponse['success'] != true) {
          throw Exception(
              snapshotResponse['message'] ?? 'Failed to save rack snapshot.');
        }
        _showSnackBar(snapshotResponse['message'] ?? 'Rack snapshot saved!',
            Colors.green);

        final teamCompletionResponse =
            await _apiService.completeTeamWork(teamId);
        if (teamCompletionResponse['success'] != true) {
          throw Exception(teamCompletionResponse['message'] ??
              'Failed to complete team work.');
        }
        _showSnackBar(
            teamCompletionResponse['message'] ??
                'Team work completed successfully!',
            Colors.green);

        await _fetchRacks(1);
        if (mounted) Navigator.of(context).pop(true);
      }
    } catch (e) {
      _handleError('Error finishing work: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- EXPORT FUNCTIONALITY - EXPORTS CURRENTLY DISPLAYED/FILTERED RACKS ---
  Future<void> _exportRacksToExcel() async {
    setState(() => _isLoading = true);
    try {
      // 1. Permission Handling
      if (Platform.isAndroid) {
        if (!await Permission.manageExternalStorage.request().isGranted) {
          _showSnackBar('Storage permission denied!', Colors.red);
          setState(() => _isLoading = false);
          return;
        }
      }

      _showSnackBar('Fetching filtered data for export...', Colors.blue);

      // 2. Fetch ALL racks that match current filters (search + date)
      // This respects the current search and date filters but gets ALL matching records, not just the current page
      final allRacks = await _apiService.exportAllRacks(
        teamId: widget.teamId,
        search: _searchQuery.isNotEmpty ? _searchQuery : null,
        date: _selectedDate != null
            ? DateFormat('yyyy-MM-dd').format(_selectedDate!)
            : null,
      );

      if (allRacks.isEmpty) {
        _showSnackBar(
            'No data available to export with current filters.', Colors.orange);
        setState(() => _isLoading = false);
        return;
      }

      // 3. Create Excel File and Sheet
      final excelFile = excel.Excel.createExcel();
      final sheet = excelFile['Racks'];

      // 4. Add Header Row
      sheet.appendRow([
        'S.No',
        'Location',
        'Rack No.',
        'Part No.',
        'Qty',
        //'MRP',
        'Material Description',
        'NDP',
        'Scanned By'
      ]);

      // 5. Sort Data by Rack Number
      int compareRackNo(String a, String b) {
        String na = a.trim().toUpperCase();
        String nb = b.trim().toUpperCase();
        if (na.isEmpty && nb.isEmpty) return 0;
        if (na.isEmpty) return 1; // push empties last
        if (nb.isEmpty) return -1;

        final reg = RegExp(r'(\d+|[A-Z]+)');
        final ita = reg.allMatches(na).map((m) => m.group(0)!).toList();
        final itb = reg.allMatches(nb).map((m) => m.group(0)!).toList();

        final len = ita.length < itb.length ? ita.length : itb.length;
        for (int i = 0; i < len; i++) {
          final sa = ita[i];
          final sb = itb[i];
          final da = int.tryParse(sa);
          final db = int.tryParse(sb);
          if (da != null && db != null) {
            final c = da.compareTo(db);
            if (c != 0) return c;
          } else {
            final c = sa.compareTo(sb);
            if (c != 0) return c;
          }
        }
        return ita.length.compareTo(itb.length);
      }

      final sortedRacks = List<Rack>.from(allRacks)
        ..sort((a, b) => compareRackNo(a.rackNo, b.rackNo));

      // 6. Add Data Rows
      for (int i = 0; i < sortedRacks.length; i++) {
        final rack = sortedRacks[i];
        sheet.appendRow([
          i + 1,
          rack.location,
          rack.rackNo,
          rack.partNo,
          rack.nextQty,
          //rack.mrp ?? 0,
          rack.materialDescription ?? '',
          rack.ndp ?? 0,
          rack.scannedBy?.name ?? 'Unknown',
        ]);
      }

      // 7. Generate Filename and Path
      final bytes = excelFile.encode();
      final now = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final String siteName =
          sortedRacks.first.siteName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

      // Include date in filename if date filter is applied
      String filename = siteName;
      if (_selectedDate != null) {
        final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate!);
        filename += "_$dateStr";
      }
      filename += "_$now.xlsx";

      String downloadsPath;
      if (Platform.isAndroid) {
        downloadsPath = "/storage/emulated/0/Download";
        final siteDir = Directory(p.join(downloadsPath, siteName));
        if (!await siteDir.exists()) {
          await siteDir.create(recursive: true);
        }
        downloadsPath = siteDir.path;
      } else {
        final directory = await getApplicationDocumentsDirectory();
        downloadsPath = directory.path;
      }

      final filePath = p.join(downloadsPath, filename);
      final file = File(filePath);
      await file.writeAsBytes(bytes!, flush: true);

      String message = 'Excel exported to $filePath';
      if (_selectedDate != null || _searchQuery.isNotEmpty) {
        message += '\n(${sortedRacks.length} filtered records)';
      }
      _showSnackBar(message, Colors.green);
    } catch (e) {
      _showSnackBar('Failed to export Excel: $e', Colors.red);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- HELPER FUNCTIONS FOR YOUR EXPORT LOGIC ---
  void _showSnackBar(String message, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }

  String _formatDate(DateTime date) {
    return DateFormat('dd-MM-yyyy').format(date);
  }

  /* ----------  PERMISSIONED ACTIONS  ---------- */

  bool _canEditDelete(Rack rack) {
    if (_currentUser == null) return false;

    // Admin can edit/delete everything
    if (_currentUser!.role == 'admin') return true;

    // Team leader can edit/delete racks in their team
    if (_currentUser!.role == 'team_leader') {
      // Check if the rack belongs to this team leader's team
      if (rack.team != null) {
        // Check both teamLeader object and teamLeaderId string
        bool isTeamLeader = (rack.team!.teamLeader != null &&
                rack.team!.teamLeader!.id == _currentUser!.id) ||
            (rack.team!.teamLeaderId?.isNotEmpty == true &&
                rack.team!.teamLeaderId == _currentUser!.id);
        return isTeamLeader;
      }

      // Alternative: if rack doesn't have team info, check by teamId from widget
      if (widget.teamId != null) {
        // Assuming the current user is viewing their own team's racks
        return true;
      }
    }

    return false;
  }

/* ───────────────────────────────  UI  ─────────────────────────────── */

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF004f98);

    return Scaffold(
      body: Column(
        children: [
          _buildHeader(primaryColor),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? _buildErrorState()
                    : _currentPageRacks.isEmpty &&
                            _searchQuery.isEmpty &&
                            _selectedDate == null
                        ? _buildEmptyState()
                        : _buildContent(primaryColor),
          ),
        ],
      ),
    );
  }

  /* ----------  HEADER  ---------- */
  Widget _buildHeader(Color primaryColor) {
    return Container(
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 10,
        left: 16,
        right: 16,
        bottom: 20,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF004f98), Color(0xFF0066CC)],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(25),
          bottomRight: Radius.circular(25),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x26004f98),
            offset: Offset(0, 4),
            blurRadius: 12,
          )
        ],
      ),
      child: Row(
        children: [
          /* back */
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.arrow_back_ios_new,
                  color: Colors.white, size: 18),
            ),
          ),
          const Expanded(
            child: Center(
              child: Text(
                'View Rack Details',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          /* refresh */
          GestureDetector(
            onTap: _isLoading
                ? null
                : () async {
                    await Future.wait([
                      _fetchUserStats(),
                      _fetchRacks(1),
                    ]);
                  },
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.refresh, color: Colors.white, size: 20),
            ),
          ),
        ],
      ),
    );
  }

  /* ----------  MAIN CONTENT  ---------- */
  Widget _buildContent(Color primaryColor) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          /* top-row: record count + buttons */
          Row(
            children: [
              Expanded(
                child: Text(
                  'Showing $_totalRacks records${_selectedDate != null ? ' for ${DateFormat('dd-MM-yyyy').format(_selectedDate!)}' : ''}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                    fontSize: 14,
                  ),
                ),
              ),
              if (_isWorkSubmitted) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.check_circle, color: Colors.green, size: 16),
                      SizedBox(width: 8),
                      Text('Work Submitted',
                          style: TextStyle(
                              color: Colors.green,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ] else if (_totalRacks > 0) ...[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        ElevatedButton.icon(
                          icon: const Icon(Icons.download, size: 16),
                          label: const Text('Export'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.teal,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: _isLoading ? null : _exportRacksToExcel,
                        ),
                        const SizedBox(width: 8),
                        if (_currentUser?.role == 'admin')
                          ElevatedButton.icon(
                            icon: const Icon(Icons.check_circle_outline,
                                size: 16),
                            label: const Text('Submit'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryColor,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8)),
                            ),
                            onPressed: _isLoading ? null : _handleFinishWork,
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),

          /* search box with date picker */
          _buildSearchAndDateFilter(primaryColor),
          const SizedBox(height: 12),

          /* chips with total counts and first scan times for selected date */
          Builder(
            builder: (context) {
              if (_displayCountsWithFirstScan.isNotEmpty) {
                return Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    children: _displayCountsWithFirstScan.entries.map(
                      (entry) {
                        final userName = entry.key;
                        final totalCount = entry.value.totalCount;
                        final firstScanTime = entry.value.firstScanTime;

                        String chipText = '$userName: $totalCount';
                        if (firstScanTime != null) {
                          // Convert UTC to local time and format
                          final localTime = firstScanTime.toLocal();
                          chipText +=
                              ' (${DateFormat('hh:mm a').format(localTime)})';
                        }

                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: primaryColor.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(
                              color: primaryColor.withOpacity(0.3),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.person,
                                size: 14,
                                color: primaryColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                chipText,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: primaryColor,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ).toList(),
                  ),
                );
              } else {
                return const SizedBox
                    .shrink(); // Don't show anything when empty
              }
            },
          ),
          const SizedBox(height: 12),

          /* data table */
          Expanded(
            child: _currentPageRacks.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.search_off,
                            size: 50, color: Colors.grey[400]),
                        const SizedBox(height: 16),
                        Text(
                          _currentPage > 1
                              ? 'No more records found'
                              : 'No results for your search',
                          style:
                              const TextStyle(fontSize: 16, color: Colors.grey),
                        ),
                        if (_currentPage > 1) ...[
                          const SizedBox(height: 8),
                          ElevatedButton(
                            onPressed: () {
                              setState(() {
                                _currentPage = 1;
                              });
                              _fetchRacks(1);
                            },
                            child: const Text('Go to first page'),
                          ),
                        ],
                      ],
                    ),
                  )
                : SingleChildScrollView(
                    child: PaginatedDataTable(
                      initialFirstRowIndex: (_currentPage - 1) *
                          _rowsPerPage, // For correct index
                      rowsPerPage: _rowsPerPage,
                      availableRowsPerPage: const [10, 20, 50],
                      onRowsPerPageChanged: (value) {
                        if (value == null) return;
                        setState(() {
                          _rowsPerPage = value;
                          _currentPage =
                              1; // RESET TO PAGE 1 WHEN PAGE SIZE CHANGES
                        });
                        _fetchRacks(1);
                      },
                      onPageChanged: (rowIndex) {
                        // Calculate the new page number directly from the row index
                        final newPage = (rowIndex ~/ _rowsPerPage) + 1;

                        debugPrint(
                            "Page changed. rowIndex: $rowIndex, newPage: $newPage, currentPage: $_currentPage");

                        // Only fetch if the page has actually changed
                        if (newPage != _currentPage) {
                          setState(() {
                            _currentPage = newPage;
                          });
                          _fetchRacks(newPage);
                        }
                      },
                      columns: const [
                        DataColumn(label: Text('Date')),
                        DataColumn(label: Text('Site')),
                        DataColumn(label: Text('Location')),
                        DataColumn(label: Text('Rack No.')),
                        DataColumn(label: Text('Part No.')),
                        DataColumn(label: Text('Qty'), numeric: true),
                       // DataColumn(label: Text('MRP'), numeric: true),
                        DataColumn(label: Text('NDP'), numeric: true),
                        DataColumn(label: Text('Material')),
                        DataColumn(label: Text('Scanned By')),
                        DataColumn(label: Text('Actions')),
                      ],
                      source: _rackDataSource!,
                      showCheckboxColumn: false,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndDateFilter(Color primaryColor) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.08),
            offset: const Offset(0, 2),
            blurRadius: 8,
          )
        ],
      ),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: _selectedDate != null
              ? 'Search for ${DateFormat('dd-MM-yyyy').format(_selectedDate!)}...'
              : 'Search by rack no, part no, location...',
          prefixIcon: Icon(Icons.search, color: primaryColor),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Clear search query button - FIXED: Now triggers search
              if (_searchQuery.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.clear, size: 20),
                  onPressed: () {
                    _searchController.clear();
                    _onSearchChanged(''); // This will trigger the search
                  },
                  tooltip: 'Clear Search',
                ),
              IconButton(
                icon: Icon(
                  Icons.calendar_today,
                  color: _selectedDate != null
                      ? primaryColor
                      : primaryColor.withOpacity(0.7),
                  size: 20,
                ),
                onPressed: () => _selectDate(context),
                tooltip: "Select Date",
              ),
              if (_selectedDate != null)
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.red, size: 18),
                  onPressed: _clearSelectedDate,
                  tooltip: "Clear Date Filter",
                ),
            ],
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          filled: true,
          fillColor: Colors.white,
        ),
        textInputAction: TextInputAction.search,
        onChanged:
            _onSearchChanged, // This handles real-time search with debounce
        onSubmitted: (value) {
          // Force immediate search on submit
          if (_debounce?.isActive ?? false) _debounce!.cancel();
          setState(() {
            _searchQuery = value;
            _currentPage = 1;
          });
          _fetchRacks(1);
        },
      ),
    );
  }

  void _navigateToEditScreen(Rack rack) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => EditRackScreen(rack: rack)),
    );
    if (result == true) {
      // Refresh both user stats and racks
      await Future.wait([
        _fetchUserStats(),
        _fetchRacks(1),
      ]);
    }
  }

  Future<void> _showDeleteConfirmation(Rack rack) async {
    if (!mounted) return;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Confirm Deletion'),
        content:
            Text('Are you sure you want to delete Rack No: ${rack.rackNo}?'),
        actions: [
          TextButton(
            child: const Text('Cancel'),
            onPressed: () => Navigator.pop(context, false),
          ),
          TextButton(
            child: const Text('Delete'),
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await _apiService.deleteRack(rack.id);
        _showSnackBar('Rack ${rack.rackNo} deleted successfully', Colors.green);
        // Refresh both user stats and racks
        await Future.wait([
          _fetchUserStats(),
          _fetchRacks(1),
        ]);
      } catch (e) {
        _showSnackBar('Failed to delete rack: $e', Colors.red);
      }
    }
  }

/* ─────────────────────  PLACEHOLDER WIDGETS FOR ERROR / EMPTY  ───────────────────── */

  Widget _buildErrorState() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(40),
                ),
                child: const Icon(Icons.error_outline,
                    color: Colors.red, size: 40),
              ),
              const SizedBox(height: 20),
              const Text('Something went wrong',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1E293B))),
              const SizedBox(height: 8),
              Text(_errorMessage ?? '',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey, fontSize: 14)),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () async {
                  await Future.wait([
                    _fetchUserStats(),
                    _fetchRacks(1),
                  ]);
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Try Again'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF004f98),
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _buildEmptyState() => Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Icon(Icons.table_chart_outlined,
                    size: 50, color: Colors.grey[400]),
              ),
              const SizedBox(height: 20),
              const Text('No Rack Details Found',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1E293B))),
              const SizedBox(height: 8),
              Text('No rack details available for this team or site.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey[600], fontSize: 14)),
            ],
          ),
        ),
      );
}

/* ─────────────────────────  DATA-TABLE SOURCE  ───────────────────────── */

class _RackDataSource extends DataTableSource {
  _RackDataSource({
    required this.racks,
    required this.totalRacks,
    required this.canEditDelete,
    required this.rowsPerPage,
    required this.onEdit,
    required this.onDelete,
  });

  final List<Rack> racks;
  final int totalRacks;
  final int rowsPerPage;

  final bool Function(Rack) canEditDelete;
  final void Function(Rack) onEdit;
  final void Function(Rack) onDelete;

  @override
  DataRow getRow(int index) {
    final int localIndex = index % rowsPerPage;

    // This check prevents errors if the last page isn't full.
    if (localIndex >= racks.length) {
      return DataRow(cells: List.generate(11, (_) => const DataCell(Text(''))));
    }

    final rack = racks[localIndex];
    final canModify = canEditDelete(rack);

    return DataRow.byIndex(
      index: index,
      cells: [
        DataCell(Text(DateFormat('dd-MM-yyyy').format(rack.createdAt),
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11))),
        DataCell(Text(rack.siteName,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
        DataCell(
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: rack.location == 'Accessories'
                  ? Colors.green.withOpacity(0.1)
                  : Colors.orange.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              rack.location,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: rack.location == 'Accessories'
                    ? Colors.green[700]
                    : Colors.orange,
              ),
            ),
          ),
        ),
        DataCell(Text(rack.rackNo,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
        DataCell(Text(rack.partNo,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
        DataCell(
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.purple.withOpacity(0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('${rack.nextQty}',
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.purple[700],
                    fontSize: 12)),
          ),
        ),
       /* DataCell(Text(
            rack.mrp != null ? '₹${rack.mrp!.toStringAsFixed(2)}' : 'N/A',
            style: TextStyle(
                fontWeight: FontWeight.w600,
                color: rack.mrp != null ? Colors.green[700] : Colors.grey,
                fontSize: 12))),*/
        DataCell(Text(
            rack.ndp != null ? '₹${rack.ndp!.toStringAsFixed(2)}' : 'N/A',
            style: TextStyle(
                fontWeight: FontWeight.w600,
                color: rack.ndp != null ? Colors.green[700] : Colors.grey,
                fontSize: 12))),
        DataCell(
          Container(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Text(rack.materialDescription ?? 'N/A',
                overflow: TextOverflow.ellipsis,
                maxLines: 2,
                style: TextStyle(
                    color: rack.materialDescription != null
                        ? const Color(0xFF1E293B)
                        : Colors.grey,
                    fontSize: 11)),
          ),
        ),
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person, size: 14, color: Colors.grey),
              const SizedBox(width: 4),
              Flexible(
                child: Text(rack.scannedBy?.name ?? 'Unknown',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w500)),
              ),
            ],
          ),
        ),
        DataCell(
          canModify
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    /* edit */
                    ElevatedButton(
                      onPressed: () => onEdit(rack),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        minimumSize: const Size(60, 36),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.edit, size: 14),
                          SizedBox(width: 4),
                          Text('Edit', style: TextStyle(fontSize: 10))
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    /* delete */
                    ElevatedButton(
                      onPressed: () => onDelete(rack),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 8),
                        minimumSize: const Size(60, 36),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.delete, size: 14),
                          SizedBox(width: 4),
                          Text('Del', style: TextStyle(fontSize: 10))
                        ],
                      ),
                    ),
                  ],
                )
              : const Text('—',
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
        ),
      ],
    );
  }

  @override
  int get rowCount => totalRacks;

  @override
  bool get isRowCountApproximate => false;

  @override
  int get selectedRowCount => 0;
}
