import 'dart:io';
import 'dart:isolate';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:excel/excel.dart' as excel;
import 'package:pas/services/api_service.dart';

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
  static const warningColor = Color(0xFFF59E0B);
  static const errorColor = Color(0xFFEF4444);
  static const inactiveColor = Color(0xFF94A3B8);
}

class MasterDescriptionScreen extends StatefulWidget {
  @override
  State<MasterDescriptionScreen> createState() =>
      _MasterDescriptionScreenState();
}

class _MasterDescriptionScreenState extends State<MasterDescriptionScreen>
    with TickerProviderStateMixin {
  List<Map<String, dynamic>> _uploadedFiles = [];
  bool _isLoading = true;
  double _uploadProgress = 0.0;
  final ApiService _apiService = ApiService();

  // Animation controllers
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
    _fetchUploadedFiles();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  Future<void> _fetchUploadedFiles() async {
    setState(() => _isLoading = true);
    try {
      final result = await _apiService.getUploadedFilesMetadata();
      print('Fetch Uploaded Files API result: $result');

      List<Map<String, dynamic>> files = [];
      if (result != null && result['data'] != null && result['data'] is List) {
        files = List<Map<String, dynamic>>.from(result['data']);
      }

      if (mounted) {
        setState(() {
          _uploadedFiles = files;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _uploadedFiles = [];
          _isLoading = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: AppColors.errorColor,

                    behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 1 )
          ),
        );
      }
    }
  }

  Future<void> _handleUpload() async {
    setState(() => _uploadProgress = 0.0);

    // Show progress dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: AppColors.primaryColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: const Icon(
                  Icons.transform,
                  color: AppColors.primaryColor,
                  size: 30,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Converting Excel to JSON',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              const Text(
                'Dynamic header detection and MongoDB storage...',
                style: TextStyle(color: Colors.grey, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              StreamBuilder<double>(
                initialData: _uploadProgress,
                stream: Stream.periodic(
                  const Duration(milliseconds: 150),
                  (_) => _uploadProgress,
                ),
                builder: (_, snapshot) => Column(
                  children: [
                    LinearProgressIndicator(
                      value: snapshot.data,
                      backgroundColor: Colors.grey[300],
                      valueColor: const AlwaysStoppedAnimation(AppColors.primaryColor),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Progress: ${((snapshot.data ?? 0.0) * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                        color: AppColors.primaryColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      // Step 1: Pick Excel file
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xls', 'xlsx'],
      );

      if (result == null || result.files.isEmpty) {
        if (mounted) Navigator.pop(context);
        return;
      }

      final filePath = result.files.first.path;
      final filename = result.files.first.name;

      if (filePath == null) {
        throw Exception("Could not access file path");
      }

      print("========== DYNAMIC EXCEL TO JSON CONVERSION ==========");
      print("File: $filename");
      print("Path: $filePath");

      setState(() => _uploadProgress = 0.3);

      // Step 2: Convert Excel to JSON with header detection in an isolate
      final receivePort = ReceivePort();
      await Isolate.spawn(
          _convertExcelToJsonSmart, [receivePort.sendPort, filePath]);
      final parseResult = await receivePort.first;

      setState(() => _uploadProgress = 0.7);

      // Handle the result from the isolate
      if (parseResult['stats'] != null &&
          parseResult['stats']['error'] != null) {
        throw Exception(
            "Excel Parsing Error: ${parseResult['stats']['error']}");
      }

      List<Map<String, dynamic>> jsonData =
          List<Map<String, dynamic>>.from(parseResult['data'] ?? []);
      Map<String, dynamic> stats = parseResult['stats'] ?? {};

      print("Excel to JSON conversion completed:");
      print("- Total JSON records: ${jsonData.length}");
      print(
          "- Sample record: ${jsonData.isNotEmpty ? jsonData.first : 'No data'}");
      if (stats.isNotEmpty) {
        print("- Mapping used: ${stats['mappingUsed']}");
      }

      if (jsonData.isEmpty) {
        throw Exception("No valid data found in Excel file");
      }

      setState(() => _uploadProgress = 0.9);

      // Step 3: Upload JSON to MongoDB
      final resp =
          await _apiService.uploadMasterDescriptions(jsonData, filename);

      if (resp == null || resp["success"] != true) {
        throw Exception(
            "MongoDB upload failed: ${resp?['message'] ?? 'Unknown error'}");
      }

      final uploadedCount = (resp['insertedCount'] as int?) ?? 0;
      final duplicateCount = (resp['duplicateCount'] as int?) ?? 0;
      final errorCount = (resp['errorCount'] as int?) ?? 0;

      setState(() => _uploadProgress = 1.0);

      print("========== MONGODB UPLOAD COMPLETED ==========");
      print("JSON records: ${jsonData.length}");
      print("MongoDB inserted: $uploadedCount");
      print("Duplicates: $duplicateCount");
      print("Errors: $errorCount");

      if (mounted) {
        String message = "✅ $uploadedCount : Upload Success!\n";
        message += "📁 File: $filename\n";
        if (duplicateCount > 0) message += "\n🔄 Duplicates: $duplicateCount";
        if (errorCount > 0) message += "\n❌ Errors: $errorCount";

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: AppColors.successColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            margin: const EdgeInsets.all(16),
            duration: const Duration(seconds: 1 ),
            
          ),
        );

        await _fetchUploadedFiles();
      }
    } catch (e) {
      print("Excel to JSON to MongoDB error: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("❌ Upload Failed: $e"),
            backgroundColor: AppColors.errorColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            margin: const EdgeInsets.all(16),
            duration: const Duration(seconds: 1 ),
          ),
        );
      }
    } finally {
      if (mounted) Navigator.pop(context);
    }
  }

  // **SMART EXCEL TO JSON CONVERTER WITH HEADER-BASED DYNAMIC MAPPING**
  // SMART EXCEL TO JSON CONVERTER - Extract Only 4 Fields
  static void _convertExcelToJsonSmart(List<dynamic> args) async {
    SendPort sendPort = args[0];
    String filePath = args[1];

    try {
      print("========== STARTING 4-FIELD EXCEL CONVERSION ==========");

      final bytes = await File(filePath).readAsBytes();
      final excelFile = excel.Excel.decodeBytes(bytes);

      if (excelFile.tables.isEmpty) {
        throw Exception('No sheets found in the Excel file');
      }

      final sheet = excelFile.tables[excelFile.tables.keys.first]!;
      print("📊 Excel sheet loaded with ${sheet.maxRows} rows");

      if (sheet.maxRows < 2) {
        throw Exception(
            'Excel must have a header row and at least one data row.');
      }

      /// STEP 1: Build dynamic map for required columns
      final Map<String, int> columnIndexMap = _createColumnIndexMap(sheet);
      print("🔍 Column map: $columnIndexMap");

      // Validate required columns
      if (!columnIndexMap.containsKey('partNo') ||
          !columnIndexMap.containsKey('description') ||
          !columnIndexMap.containsKey('ndp') ||
          !columnIndexMap.containsKey('mrp')) {
        throw Exception(
            'Could not find all required columns (Part No, Description, NDP, MRP) in header.');
      }

      List<Map<String, dynamic>> jsonRecords = [];
      int processedCount = 0, skippedCount = 0;

      /// STEP 2: Loop rows
      for (var rowIndex = 1; rowIndex < sheet.maxRows; rowIndex++) {
        var row = sheet.row(rowIndex);

        if (_isRowEmpty(row)) {
          skippedCount++;
          continue;
        }

        try {
          String partNo = _getCellValue(row, columnIndexMap['partNo']);
          String description =
              _getCellValue(row, columnIndexMap['description']);
          double ndp = _getCellNumericValue(row, columnIndexMap['ndp']);
          double mrp = _getCellNumericValue(row, columnIndexMap['mrp']);

          if (partNo.isEmpty) {
            skippedCount++;
            continue;
          }

          // Only keep the 4 required fields
          Map<String, dynamic> jsonRecord = {
            "partNo": partNo,
            "description": description,
            "ndp": ndp,
            "mrp": mrp,
            // everything else null
            "itemType": null,
            "division": null,
            "sourceRow": rowIndex + 1,
          };

          jsonRecords.add(jsonRecord);
          processedCount++;
        } catch (e) {
          skippedCount++;
          if (skippedCount <= 5) {
            print("❌ Error row ${rowIndex + 1}: $e");
          }
        }
      }

      Map<String, dynamic> stats = {
        'totalRows': sheet.maxRows - 1,
        'processedCount': processedCount,
        'skippedCount': skippedCount,
        'mappingUsed': columnIndexMap,
      };

      print("========== CONVERSION COMPLETED ==========");
      print("✅ Processed: $processedCount | ⚠️ Skipped: $skippedCount");
      print("📄 JSON length: ${jsonRecords.length}");

      sendPort.send({'data': jsonRecords, 'stats': stats});
    } catch (e) {
      print("❌ Critical conversion error: $e");
      sendPort.send({
        'data': [],
        'stats': {'error': e.toString()}
      });
    }
  }

  /// Creates a map from field names (e.g., 'partNo') to their column index
  /// by reading the header row of the Excel sheet. This is flexible and handles
  /// different column names and orders as seen in the user's screenshots.
  static Map<String, int> _createColumnIndexMap(excel.Sheet sheet) {
    final Map<String, int> columnIndexMap = {};
    final headerRow = sheet.row(0);

    final Map<String, List<String>> headerVariations = {
      'partNo': [
        'part no#3',
        'partno',
        'part number',
        'part_no',
        '000000000000002219',
        '000000000000002221'
      ],
      'description': ['material description', 'description', 'desc'],
      'ndp': ['new ndp', 'ndp', 'net dealer price'],
      'mrp': ['new mrp', 'mrp', 'max retail price'],
    };

    for (int i = 0; i < headerRow.length; i++) {
      final cell = headerRow[i];
      if (cell?.value != null) {
        final headerText = cell!.value.toString().trim().toLowerCase();
        for (var entry in headerVariations.entries) {
          if (entry.value.contains(headerText)) {
            columnIndexMap[entry.key] = i;
            break;
          }
        }
      }
    }
    return columnIndexMap;
  }

  // **HELPER FUNCTIONS**
  static bool _isRowEmpty(List<excel.Data?> row) {
    // We add '!' to 'cell' to assert it's not null in the second part of the condition.
    return row.every(
        (cell) => cell?.value == null || cell!.value.toString().trim().isEmpty);
  }

  static String _getCellValue(List<excel.Data?> row, int? columnIndex) {
    if (columnIndex == null ||
        columnIndex >= row.length ||
        row[columnIndex]?.value == null) {
      return '';
    }
    return row[columnIndex]!.value.toString().trim();
  }

  static double _getCellNumericValue(List<excel.Data?> row, int? columnIndex) {
    if (columnIndex == null ||
        columnIndex >= row.length ||
        row[columnIndex]?.value == null) {
      return 0.0;
    }

    String cellValue = row[columnIndex]!.value.toString().trim();
    cellValue = cellValue.replaceAll(',', '');
    return double.tryParse(cellValue) ?? 0.0;
  }

  Future<void> _confirmDelete(Map<String, dynamic> file) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: AppColors.errorColor,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.warning, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            const Text('Confirm Deletion'),
          ],
        ),
        content: Text(
            'Are you sure you want to delete "${file['filename'] ?? 'this file'}"?\n\nThis will remove the file record and all data.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Cancel',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.errorColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final fileId = file['_id']?.toString();
      if (fileId != null) {
        // Show loading indicator
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => const Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryColor),
            ),
          ),
        );

        try {
          final result = await _apiService.deleteUploadedFile(fileId);
          Navigator.pop(context); // Dismiss loading indicator

          if (result['success'] == true) {
            if (mounted) {
              await _fetchUploadedFiles();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Row(
                    children: [
                      Icon(Icons.check_circle, color: Colors.white),
                      SizedBox(width: 8),
                      Text('File deleted successfully'),
                    ],
                  ),
                  backgroundColor: AppColors.successColor,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              );
            }
          } else {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Row(
                    children: [
                      const Icon(Icons.error, color: Colors.white),
                      const SizedBox(width: 8),
                      Text(
                          'Delete failed: ${result['message'] ?? 'Unknown error'}'),
                    ],
                  ),
                  backgroundColor: AppColors.errorColor,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  margin: const EdgeInsets.all(16),
                  duration: const Duration(seconds: 1 )
                ),
              );
            }
          }
        } catch (e) {
          Navigator.pop(context); // Dismiss loading indicator
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(Icons.error, color: Colors.white),
                    const SizedBox(width: 8),
                    Text('Delete failed: $e'),
                  ],
                ),
                backgroundColor: AppColors.errorColor,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                margin: const EdgeInsets.all(16),
                duration: const Duration(seconds: 1 )
              ),
            );
          }
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundColor,
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Column(
          children: [
            // Custom Navbar (same style as UserManagementScreen)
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
              child: Row(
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
                        'Upload Master Descriptions',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: _fetchUploadedFiles,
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
            ),
            
            // Content
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryColor),
                      ),
                    )
                  : _uploadedFiles.isEmpty
                      ? _buildEmptyState()
                      : RefreshIndicator(
                          onRefresh: _fetchUploadedFiles,
                          color: AppColors.primaryColor,
                          child: ListView.builder(
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.all(16),
                            itemCount: _uploadedFiles.length,
                            itemBuilder: (context, index) {
                              final file = _uploadedFiles[index];
                              return _buildFileCard(file);
                            },
                          ),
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
          onPressed: _handleUpload,
          backgroundColor: AppColors.primaryColor,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.upload_file),
          label: const Text('Upload Master File'),
          elevation: 0,
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.primaryColor.withOpacity(0.2),
                    AppColors.primaryColor.withOpacity(0.1),
                  ],
                ),
                borderRadius: BorderRadius.circular(50),
              ),
              child: const Icon(
                Icons.rule_folder,
                size: 50,
                color: AppColors.primaryColor,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Master File Processor',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppColors.primaryColor,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Upload your Excel files to automatically process and store master descriptions in the database.',
              style: TextStyle(fontSize: 16, color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: _handleUpload,
              icon: const Icon(Icons.upload_file),
              label: const Text('Click to Upload'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFileCard(Map<String, dynamic> file) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.dividerColor, width: 0.5),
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
          onTap: () {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(Icons.info, color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                          '📁 ${file['filename'] ?? 'Unknown'} - 📊 ${file['recordCount'] ?? 0} records'),
                    ),
                  ],
                ),
                behavior: SnackBarBehavior.floating,
                backgroundColor: AppColors.primaryColor,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.primaryColor, AppColors.primaryLight],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primaryColor.withOpacity(0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.dataset,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        file['filename']?.toString() ?? 'Unknown File',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppColors.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Records: ${file['recordCount'] ?? 0}',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 14,
                        ),
                      ),
                      if (file['uploadDate'] != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Uploaded: ${_formatDate(file['uploadDate'].toString())}',
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.errorColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.errorColor.withOpacity(0.2)),
                  ),
                  child: PopupMenuButton<String>(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    icon: Icon(
                      Icons.more_vert,
                      color: AppColors.errorColor,
                      size: 20,
                    ),
                    onSelected: (value) {
                      if (value == 'delete') _confirmDelete(file);
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: AppColors.errorColor.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(
                                Icons.delete_outline,
                                color: AppColors.errorColor,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text('Delete File'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatDate(String? dateString) {
    if (dateString == null) return 'Unknown Date';
    try {
      final date = DateTime.parse(dateString);
      return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
    } catch (e) {
      return dateString;
    }
  }
}
