import 'package:flutter/material.dart';
import 'package:pas/services/api_service.dart';
import 'package:pas/services/auth_manager.dart';
import 'package:pas/models/user.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'package:permission_handler/permission_handler.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'dart:math';
import 'package:fluttertoast/fluttertoast.dart';


// Custom formatter to enforce uppercase text input.
class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    return TextEditingValue(
      text: newValue.text.toUpperCase(),
      selection: newValue.selection,
    );
  }
}

class ParsedProductData {
  final String? partNo;
  ParsedProductData({this.partNo});
}

class RackDetailsScreen extends StatefulWidget {
  final String siteName;
  const RackDetailsScreen({super.key, required this.siteName});

  @override
  State<RackDetailsScreen> createState() => _RackDetailsScreenState();
}

class _RackDetailsScreenState extends State<RackDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  final ApiService _apiService = ApiService();
  User? _currentUser;
  late final TextEditingController _rackNoController,
      _partNoController,
      _nextQtyController;
  String? _selectedLocation;
  final List<String> _locationOptions = ['LUBRICANTS', 'PARTS', 'KIT', 'CONSUMER PRODUCTS', 'LOCAL ITEMS'];
  bool _isSaving = false;
  String? _initialLoadError;

  late final FocusNode _partNoFocusNode;
  bool _isCheckingPartNo = false;
  

  @override
  void initState() {
    super.initState();
    _rackNoController = TextEditingController();
    _partNoController = TextEditingController();
    _nextQtyController = TextEditingController();

        // ✅ Step 2: Initialize the FocusNode and add a listener
    _partNoFocusNode = FocusNode();
    _partNoFocusNode.addListener(_onPartNoFocusChange);
    _loadCurrentUser();
    _requestCameraPermission();
  }

  @override
  void dispose() {

     // ✅ Step 3: Dispose the FocusNode and remove the listener
    _partNoFocusNode.removeListener(_onPartNoFocusChange);
    _partNoFocusNode.dispose();

    _rackNoController.dispose();
    _partNoController.dispose();
    _nextQtyController.dispose();
    super.dispose();
  }
    // ✅ Step 4: Create the function that will be called when the user leaves the Part No. field
  void _onPartNoFocusChange() {
    // Only trigger if the field loses focus and is not empty
    if (!_partNoFocusNode.hasFocus && _partNoController.text.isNotEmpty) {
      _checkPartNo();
    }
  }
// ✅ Step 5: Create the main logic function to call the API
  Future<void> _checkPartNo() async {
    setState(() {
      _isCheckingPartNo = true; // Show loading indicator
    });

    try {
      final partNo = _partNoController.text.trim();
      final existingRack = await _apiService.getRackByPartNo(widget.siteName, partNo);

      if (existingRack != null && mounted) {
        // If a rack is found, auto-fill the form
        _rackNoController.text = existingRack['rackNo'] ?? '';
       // _nextQtyController.text = existingRack['nextQty']?.toString() ?? '';
        setState(() {
          _selectedLocation = existingRack['location'];
        });
        _showToast('Existing data auto-filled.', Colors.blue);
      }
    } catch (e) {
      // Handle potential errors, but don't bother the user for a 404
      _showToast('Could not check part number.', Colors.orange);
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingPartNo = false; // Hide loading indicator
        });
      }
    }
  }

  Future<void> _loadCurrentUser() async {
    try {
      _currentUser = await AuthManager().getCurrentUser();
      if (_currentUser == null) {
        setState(
            () => _initialLoadError = 'User not logged in or session expired.');
      }
    } catch (e) {
      setState(() => _initialLoadError = 'Failed to load user data: $e');
    }
  }

  Future<void> _requestCameraPermission() async {
    var status = await Permission.camera.status;
    if (!status.isGranted) {
      status = await Permission.camera.request();
      if (!status.isGranted) {
        setState(() => _initialLoadError = 'Camera permission denied.');
      }
    }
  }

  // Helper function to show toasts instead of snackbars
  void _showToast(String message, Color backgroundColor, {bool isLong = false}) {
    Fluttertoast.showToast(
      msg: message,
      toastLength: isLong ? Toast.LENGTH_LONG : Toast.LENGTH_SHORT,
      gravity: ToastGravity.TOP,
      timeInSecForIosWeb: isLong ? 3 : 1, // Longer for errors/warnings
      backgroundColor: backgroundColor,
      textColor: Colors.white,
      fontSize: 16.0,
    );
  }

  void _submitForm() async {
    if (_initialLoadError != null) {
      _showToast(_initialLoadError!, Colors.red, isLong: true);
      return;
    }
    if (_currentUser == null) {
      _showToast('User data not available.', Colors.red, isLong: true);
      return;
    }

    if (_selectedLocation == null) {
      _showToast('Please select a location.', Colors.orange);
      return;
    }

    if (_formKey.currentState!.validate()) {
      setState(() => _isSaving = true);
      final rackData = {
        'rackNo': _rackNoController.text,
        'partNo': _partNoController.text,
        'nextQty': int.tryParse(_nextQtyController.text),
        'siteName': widget.siteName,
        'scannedBy': _currentUser!.id,
        'location': _selectedLocation,
      };
      try {
        await _apiService.createRack(rackData);
        _showToast('Rack details saved successfully!', Colors.green);
        final currentSiteName = widget.siteName;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => RackDetailsScreen(siteName: currentSiteName),
          ),
        );
        _clearForm();
      } catch (e) {
        // Enhanced error handling for specific backend validation errors
        String errorMessage = 'Error saving details: $e';
        
        // Check if the error is related to invalid partNo
        if (e.toString().toLowerCase().contains('invalid partno') || 
            e.toString().toLowerCase().contains('part number not found')) {
          errorMessage = 'Invalid Part Number. Please check and try again.';
          // Optionally focus on the part number field
          FocusScope.of(context).requestFocus(FocusNode());
          // Clear the invalid part number
          _partNoController.clear();
        } else if (e.toString().toLowerCase().contains('partnumber already exists')) {
          errorMessage = 'Part Number already exists for this Rack.';
        } else if (e.toString().toLowerCase().contains('not authorized')) {
          errorMessage = 'Not authorized to create rack for this team.';
        } else if (e.toString().toLowerCase().contains('team') && 
                   e.toString().toLowerCase().contains('not found')) {
          errorMessage = 'Team not found for the selected site.';
        }
        
        _showToast(errorMessage, Colors.red, isLong: true);
      } finally {
        if(mounted) {
          setState(() => _isSaving = false);
        }
      }
    }
  }

  void _clearForm() {
    _rackNoController.clear();
    _partNoController.clear();
    _nextQtyController.clear();
    setState(() => _selectedLocation = null);
  }

  ParsedProductData _parseExtractedData(String scannedValue) {
    final trimmed = scannedValue.trim();
    // print('Parsing Scanned Value: $trimmed'); // REMOVED FOR PERFORMANCE

    // Check for number prefix followed by alphanumeric part number
    final regex = RegExp(r'^\d{6,}([A-Z][A-Z0-9]*)?$');
    final match = regex.firstMatch(trimmed);

    if (match != null && match.group(1) != null) {
      final partNo = match.group(1)!;
      // print('Regex-based Part No: $partNo'); // REMOVED FOR PERFORMANCE
      return ParsedProductData(partNo: partNo);
    }

    // Fallback to parsing as URL with iRcode parameter
    final uri = Uri.tryParse(trimmed);
    if (uri != null &&
        uri.hasScheme &&
        uri.queryParameters.containsKey('iRcode')) {
      final iRcodeValue = uri.queryParameters['iRcode'];
      // print('iRcode Value: $iRcodeValue'); // REMOVED FOR PERFORMANCE
      if (iRcodeValue != null) {
        final parts = iRcodeValue.split('-');
        // print('iRcode Parts: $parts'); // REMOVED FOR PERFORMANCE
        for (var part in parts) {
          final trimmedPart = part.trim();
          final match = RegExp(r'[A-Z][A-Z0-9]*').firstMatch(trimmedPart);
          if (match != null) {
            final matchedPart = match.group(0)!;
            // print('Matched Part No from iRcode: $matchedPart'); // REMOVED FOR PERFORMANCE
            return ParsedProductData(partNo: matchedPart);
          }
        }
      }
    }
     // Extract from after last slash if it looks like a part number
     final regexExtract = RegExp(r'([A-Z][A-Z0-9]*)(?=[\s\-]|$)');
     final matchExtract = regexExtract.firstMatch(trimmed);
     if (matchExtract != null) {
      final extractedPart = matchExtract.group(1);
      if (extractedPart != null) {
        return ParsedProductData(partNo: extractedPart);
        }
      }

    // Final fallback for standalone part number
    final partNoMatch = RegExp(r'^[A-Z][A-Z0-9]*$').firstMatch(trimmed);
    if (partNoMatch != null) {
      final partNo = partNoMatch.group(0)!;
      // print('Direct Part No: $partNo'); // REMOVED FOR PERFORMANCE
      return ParsedProductData(partNo: partNo);
    }

    // print('No valid part number found.'); // REMOVED FOR PERFORMANCE
    return ParsedProductData(partNo: null);
  }

  /* void _processScannedAndApply(String scannedValue) {
    final parsed = _parseExtractedData(scannedValue);
    if (parsed.partNo != null) {
      _partNoController.text = parsed.partNo!;
      _showToast('Part No. applied: ${parsed.partNo}', Colors.green);
    } else {
      _partNoController.clear();
      _showToast('No valid Part No. found.', Colors.orange);
    }
  }*/
  void _processScannedAndApply(String scannedValue) {
  final value = scannedValue.trim();

  if (value.isEmpty) {
    _partNoController.clear();
    _showToast('Scanned value is empty.', Colors.orange);
    return;
  }

  _partNoController.text = value.toUpperCase();
  _showToast('Part No. applied.', Colors.green);
}


  void _showScannerBottomSheet() {
    showModalBottomSheet(
      context: context,
      isDismissible: true,
      enableDrag: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _ScannerModal(onScan: _processScannedAndApply),
    );
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF004f98);

    if (_initialLoadError != null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: Column(
          children: [
            // Error State Navbar
            Container(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 10,
                left: 16,
                right: 16,
                bottom: 20,
              ),
              decoration: const BoxDecoration(
                color: Colors.red,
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
                        'Error',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 40),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: Container(
                  margin: const EdgeInsets.all(32),
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withOpacity(0.1),
                        offset: const Offset(0, 4),
                        blurRadius: 12,
                      ),
                    ],
                  ),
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
                        child: const Icon(
                          Icons.error_outline_rounded,
                          color: Colors.red,
                          size: 40,
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Something went wrong',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _initialLoadError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: const Text('Go Back'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Column(
        children: [
          // Enhanced Navbar
          Container(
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
                colors: [
                  Color(0xFF004f98),
                  Color(0xFF0066CC),
                ],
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
                ),
              ],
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
                Expanded(
                  child: Center(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.inventory,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Rack Details',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 40),
              ],
            ),
          ),

          // Content Area
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Site Information Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            primaryColor.withOpacity(0.1),
                            primaryColor.withOpacity(0.05),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border:
                            Border.all(color: primaryColor.withOpacity(0.2)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: primaryColor,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.location_city,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Site Name:',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  widget.siteName,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: primaryColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.grey.withOpacity(0.08),
                            offset: const Offset(0, 4),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: _showScannerBottomSheet,
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [Colors.purple, Colors.deepPurple],
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    Icons.qr_code_scanner,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Scan Barcode/QR Code',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF1E293B),
                                        ),
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        'Scan to auto-fill part number',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.grey.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(
                                    Icons.arrow_forward_ios_rounded,
                                    color: Colors.grey,
                                    size: 16,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 2+3) Part-No & Quantity Fields
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.grey.withOpacity(0.08),
                            offset: const Offset(0, 4),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Part No.
                          _buildTextField(
                            controller: _partNoController,
                            label: 'Part No.',
                            icon: Icons.precision_manufacturing,
                            focusNode: _partNoFocusNode,
                            suffixIcon: _isCheckingPartNo
                                ? const Padding(
                                    padding: EdgeInsets.all(12.0),
                                    child: SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(strokeWidth: 2)),
                                  )
                                : null,
                            inputFormatters: [ UpperCaseTextFormatter() ],
                            validator: (v) =>
                                (v == null || v.isEmpty) ? 'Please enter a Part No.' : null,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 4+5) Location & Rack-No Fields
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.grey.withOpacity(0.08),
                            offset: const Offset(0, 4),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          
                           _buildTextField(
                            controller: _nextQtyController,
                            label: 'Next Quantity',
                            icon: Icons.numbers,
                            keyboardType: TextInputType.number,
                            inputFormatters: [ FilteringTextInputFormatter.digitsOnly ],
                            validator: (v) {
                              if (v == null || v.isEmpty) return 'Please enter a quantity.';
                              final n = int.tryParse(v);
                              return (n == null || n <= 0) ? 'Enter a valid positive number.' : null;
                            },
                          ),
                          const SizedBox(height: 20),

                          // Location Dropdown
                          _buildDropdownField(),

                          const SizedBox(height: 20),

                          // Rack No.
                          _buildTextField(
                            controller: _rackNoController,
                            label: 'RackNo.',
                            icon: Icons.dns,
                            inputFormatters: [ UpperCaseTextFormatter() ],
                            validator: (v) =>
                                (v == null || v.isEmpty) ? 'Please enter a RackNo.' : null,
                          ),
                           const SizedBox(height: 20),

                          // Quantity
                         
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Save Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isSaving ? null : _submitForm,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: _isSaving
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation(Colors.white),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  const Text('Saving...'),
                                ],
                              )
                            : const Text(
                                'Save Rack Details',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
       
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdownField() {
    const primaryColor = Color(0xFF004f98);

    return DropdownButtonFormField<String>(
      value: _selectedLocation,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Location',
        prefixIcon: const Icon(Icons.location_on, color: primaryColor),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: primaryColor),
        ),
        filled: true,
        fillColor: Colors.grey[50],
      ),
      items: _locationOptions
          .map((loc) => DropdownMenuItem(
                value: loc,
                child: Text(loc),
              ))
          .toList(),
      onChanged: (v) => setState(() => _selectedLocation = v),
      validator: (v) =>
          (v == null || v.isEmpty) ? 'Please select a location.' : null,
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,

    FocusNode? focusNode, 
    Widget? suffixIcon, 
  }) {
    const primaryColor = Color(0xFF004f98);

    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,

      focusNode: focusNode, //  Add this
      

      // This provides a hint to the keyboard to show uppercase letters.
      // The formatter above enforces it.
      textCapitalization: TextCapitalization.characters,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: primaryColor),
        suffixIcon: suffixIcon, //  Add this
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: primaryColor),
        ),
        filled: true,
        fillColor: Colors.grey[50],
      ),
      validator: validator,
    );
  }
}

// Enhanced Scanner Modal (implementation remains unchanged)
class _ScannerModal extends StatefulWidget {
  final Function(String) onScan;
  const _ScannerModal({super.key, required this.onScan});

  @override
  State<_ScannerModal> createState() => _ScannerModalState();
}

class _ScannerModalState extends State<_ScannerModal>
    with SingleTickerProviderStateMixin {
  late final MobileScannerController _controller;
  bool _torchOn = false;
  bool _scanSuccess = false;
  double _zoomFactor = 0.0;

  late AnimationController _scanAnimationController;
  late Animation<double> _scanAnimation;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      cameraResolution: const Size(640, 480),
      torchEnabled: _torchOn,
    );

    _scanAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);

    _scanAnimation = Tween(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _scanAnimationController,
        curve: Curves.easeInOut,
      ),
    );
  }

  @override
  void dispose() {
    // print('ScannerModalState dispose called.'); // You can temporarily uncomment this to verify dispose calls in debug mode
    _controller.stop();
    _controller.dispose();
    _scanAnimationController.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) async {
    final List<Barcode> barcodes = capture.barcodes;
    if (!_scanSuccess && barcodes.isNotEmpty) {
      final String? scannedCode = barcodes.first.rawValue;
      if (scannedCode != null) {
        // Stop scanner immediately on first successful detection
        await _controller.stop();
        _scanAnimationController.stop();
        setState(() => _scanSuccess = true);
        // Delay before popping to allow scan success animation/feedback
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted) {
            widget.onScan(scannedCode);
            Navigator.of(context).pop();
          }
        });
      }
    }
  }

  void _toggleTorch() async {
    await _controller.toggleTorch();
    setState(() {
      _torchOn = !_torchOn;
    });
  }

  Future<void> _setZoom(double zoom) async {
    await _controller.setZoomScale(zoom);
    setState(() {
      _zoomFactor = zoom;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      decoration: const BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
            child: MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              scanWindow: _calculateScanWindow(context),
            ),
          ),
          _buildScannerOverlay(context),
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            color: _scanSuccess
                ? Colors.green.withOpacity(0.3)
                : Colors.transparent,
            child: Center(
              child: _scanSuccess
                  ? const Icon(Icons.check_circle_outline,
                      color: Colors.white, size: 80)
                  : Container(),
            ),
          ),

          // Enhanced Header
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black87, Colors.transparent],
                ),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(20),
                  topRight: Radius.circular(20),
                ),
              ),
              child: Row(
                children: [
                  const Text(
                    'QR Code Scanner',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
          ),

          // Enhanced Controls
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black87, Colors.transparent],
                ),
              ),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.7),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Align QR code within the frame',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        // Torch Button
                        Container(
                          decoration: BoxDecoration(
                            color: _torchOn
                                ? Colors.amber
                                : Colors.black.withOpacity(0.7),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: IconButton(
                            icon: Icon(
                              _torchOn ? Icons.flash_on : Icons.flash_off,
                              color: _torchOn ? Colors.black : Colors.white,
                            ),
                            onPressed: _toggleTorch,
                          ),
                        ),
                        const SizedBox(width: 16),
                        // Zoom Control
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.7),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.zoom_out,
                                    color: Colors.white, size: 20),
                                Expanded(
                                  child: Slider(
                                    value: _zoomFactor,
                                    min: 0.0,
                                    max: 1.0,
                                    onChanged: (value) => _setZoom(value),
                                    activeColor: Colors.white,
                                    inactiveColor: Colors.white24,
                                  ),
                                ),
                                const Icon(Icons.zoom_in,
                                    color: Colors.white, size: 20),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Rect _calculateScanWindow(BuildContext context) {
    final constraints = MediaQuery.of(context).size;
    final size = min(constraints.width, constraints.height * 0.8) * 0.7;
    final scanRect = Rect.fromCenter(
      center: Offset(constraints.width / 2, constraints.height * 0.8 / 2),
      width: size,
      height: size,
    );
    return scanRect;
  }

  Widget _buildScannerOverlay(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = min(constraints.maxWidth, constraints.maxHeight) * 0.7;
        final scanRect = Rect.fromCenter(
          center: Offset(constraints.maxWidth / 2, constraints.maxHeight / 2),
          width: size,
          height: size,
        );
        return Stack(
          children: [
            CustomPaint(
              painter: _ScannerOverlayPainter(scanRect),
              child: Container(),
            ),
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _scanAnimationController,
                builder: (context, child) {
                  return CustomPaint(
                    painter: _ScanningLinePainter(
                      scanRect,
                      _scanAnimation.value,
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ScannerOverlayPainter extends CustomPainter {
  final Rect cutoutRect;
  _ScannerOverlayPainter(this.cutoutRect);

  @override
  void paint(Canvas canvas, Size size) {
    final backgroundPaint = Paint()..color = Colors.black.withOpacity(0.6);
    final path = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addRRect(RRect.fromRectAndRadius(cutoutRect, const Radius.circular(20)))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, backgroundPaint);

    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRRect(
      RRect.fromRectAndRadius(cutoutRect, const Radius.circular(20)),
      borderPaint,
    );

    final cornerPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;

    final cornerLength = 30.0;
    final corners = [
      [cutoutRect.topLeft, const Offset(1, 0), const Offset(0, 1)],
      [cutoutRect.topRight, const Offset(-1, 0), const Offset(0, 1)],
      [cutoutRect.bottomLeft, const Offset(1, 0), const Offset(0, -1)],
      [cutoutRect.bottomRight, const Offset(-1, 0), const Offset(0, -1)],
    ];

    for (var corner in corners) {
      final point = corner[0] as Offset;
      final dirX = corner[1] as Offset;
      final dirY = corner[2] as Offset;

      canvas.drawLine(
        point,
        point + dirX * cornerLength,
        cornerPaint,
      );
      canvas.drawLine(
        point,
        point + dirY * cornerLength,
        cornerPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ScanningLinePainter extends CustomPainter {
  final Rect scanRect;
  final double animationValue;

  _ScanningLinePainter(this.scanRect, this.animationValue);

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..shader = const LinearGradient(
        colors: [Colors.transparent, Colors.red, Colors.transparent],
      ).createShader(Rect.fromLTWH(scanRect.left, 0, scanRect.width, 2))
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final startY = scanRect.top + animationValue * scanRect.height;
    canvas.drawLine(
      Offset(scanRect.left + 20, startY),
      Offset(scanRect.right - 20, startY),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return oldDelegate is _ScanningLinePainter &&
        oldDelegate.animationValue != animationValue;
  }
}
