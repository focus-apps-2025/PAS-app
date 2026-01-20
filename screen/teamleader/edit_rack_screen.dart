// lib/screens/racks/edit_rack_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pas/models/rack.dart';
import 'package:pas/services/api_service.dart';

class EditRackScreen extends StatefulWidget {
  final Rack rack;

  const EditRackScreen({super.key, required this.rack});

  @override
  State<EditRackScreen> createState() => _EditRackScreenState();
}

class _EditRackScreenState extends State<EditRackScreen> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _rackNoController;
  late TextEditingController _partNoController;
  late TextEditingController _mrpController;
  late TextEditingController _nextQtyController;
  late TextEditingController _locationController;
  late TextEditingController _materialDescController;
  late TextEditingController _ndpController;

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final rack = widget.rack;
    _rackNoController = TextEditingController(text: rack.rackNo);
    _partNoController = TextEditingController(text: rack.partNo);
    _mrpController = TextEditingController(text: rack.mrp?.toString() ?? '');
    _nextQtyController = TextEditingController(text: rack.nextQty.toString());
    _locationController = TextEditingController(text: rack.location);
    _materialDescController = TextEditingController(text: rack.materialDescription ?? '');
    _ndpController = TextEditingController(text: rack.ndp?.toString() ?? '');
  }

  @override
  void dispose() {
    _rackNoController.dispose();
    _partNoController.dispose();
    _mrpController.dispose();
    _nextQtyController.dispose();
    _locationController.dispose();
    _materialDescController.dispose();
    _ndpController.dispose();
    super.dispose();
  }

  void _showSnackBar(String message, Color backgroundColor) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              backgroundColor == Colors.green ? Icons.check_circle : Icons.error,
              color: Colors.white,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  Future<void> _saveChanges() async {
    if (!_formKey.currentState!.validate()) return;
    
    setState(() => _isSaving = true);
    
    try {
      final updatedRack = {
        "rackNo": _rackNoController.text,
        "partNo": _partNoController.text,
        "mrp": double.tryParse(_mrpController.text),
        "nextQty": int.tryParse(_nextQtyController.text) ?? 0,
        "location": _locationController.text,
        "materialDescription": _materialDescController.text.isEmpty ? null : _materialDescController.text,
        "ndp": double.tryParse(_ndpController.text),
      };
      
      final result = await ApiService().updateRack(widget.rack.id, updatedRack);
      
      if (result['success'] == true) {
        if (!mounted) return;
        _showSnackBar('Rack updated successfully!', Colors.green);
        Navigator.pop(context, true);
      } else {
        if (!mounted) return;
        _showSnackBar(result['message'] ?? 'Update failed!', Colors.red);
      }
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Error: $e', Colors.red);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF004f98);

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
                            Icons.edit,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            'Edit Rack ${widget.rack.rackNo}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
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
                child: Container(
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
                        controller: _rackNoController,
                        label: 'Rack No.',
                        icon: Icons.dns,
                        validator: (v) => v == null || v.isEmpty ? 'Rack No. is required' : null,
                      ),
                      const SizedBox(height: 20),
                      
                      _buildTextField(
                        controller: _partNoController,
                        label: 'Part No.',
                        icon: Icons.precision_manufacturing,
                        validator: (v) => v == null || v.isEmpty ? 'Part No. is required' : null,
                      ),
                      const SizedBox(height: 20),
                      
                      _buildTextField(
                        controller: _locationController,
                        label: 'Location',
                        icon: Icons.location_on,
                        validator: (v) => v == null || v.isEmpty ? 'Location is required' : null,
                      ),
                      const SizedBox(height: 20),
                      
                      _buildTextField(
                        controller: _nextQtyController,
                        label: 'Next Quantity',
                        icon: Icons.numbers,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Quantity is required';
                          final qty = int.tryParse(v);
                          if (qty == null || qty <= 0) return 'Enter a valid quantity';
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                      
                      _buildTextField(
                        controller: _mrpController,
                        label: 'MRP (₹)',
                        icon: Icons.currency_rupee,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                        ],
                        validator: (v) {
                          if (v != null && v.isNotEmpty) {
                            final mrp = double.tryParse(v);
                            if (mrp == null || mrp < 0) return 'Enter a valid MRP';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                      
                      _buildTextField(
                        controller: _ndpController,
                        label: 'NDP (₹)',
                        icon: Icons.local_offer,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                        ],
                        validator: (v) {
                          if (v != null && v.isNotEmpty) {
                            final ndp = double.tryParse(v);
                            if (ndp == null || ndp < 0) return 'Enter a valid NDP';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                      
                      _buildTextField(
                        controller: _materialDescController,
                        label: 'Material Description',
                        icon: Icons.description,
                        maxLines: 3,
                        validator: (v) => v == null || v.isEmpty ? 'Material Description is required' : null,
                      ),
                      const SizedBox(height: 30),

                      // Action Buttons
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.close, size: 18),
                              label: const Text('Cancel'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.grey[600],
                                side: BorderSide(color: Colors.grey.withOpacity(0.3)),
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton.icon(
                              onPressed: _isSaving ? null : _saveChanges,
                              icon: _isSaving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        valueColor: AlwaysStoppedAnimation(Colors.white),
                                      ),
                                    )
                                  : const Icon(Icons.save, size: 18),
                              label: Text(_isSaving ? 'Saving...' : 'Save Changes'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryColor,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 0,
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
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
    int maxLines = 1,
  }) {
    const primaryColor = Color(0xFF004f98);
    
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: primaryColor),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: primaryColor, width:1.5),
        ),
        filled: true,
        fillColor: Colors.grey[50],
        contentPadding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: maxLines > 1 ? 16 : 12,
        ),
      ),
      validator: validator,
    );
  }
}
