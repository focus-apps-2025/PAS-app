// lib/screens/teamleader/create_edit_team_screen.dart
import 'package:flutter/material.dart';
import 'package:pas/models/team.dart';
import 'package:pas/models/user.dart';
import 'package:pas/services/api_service.dart';
import 'package:pas/services/auth_manager.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

class CreateEditTeamScreen extends StatefulWidget {
  final Team? team;
  const CreateEditTeamScreen({super.key, this.team});

  @override
  State<CreateEditTeamScreen> createState() => _CreateEditTeamScreenState();
}

class _CreateEditTeamScreenState extends State<CreateEditTeamScreen> {
  final _formKey = GlobalKey<FormState>();
  final ApiService _apiService = ApiService();

  late TextEditingController _siteNameController;
  late TextEditingController _locationController;
  late TextEditingController _descriptionController;
  bool _isNewSite = false;

  List<User> _availableTeamMembers = [];
  List<User> _selectedTeamMembers = [];
  User? _currentLoggedInUser;
  User? _selectedTeamLeader;

  List<User> _availableTeamLeaders = [];

  bool _isLoadingMembers = false;
  bool _isLoadingLeaders = false;
  bool _isSaving = false;
  bool _isGettingLocation = false;

  DateTime? _displayCreatedAt;
  DateTime? _displayUpdatedAt;

  @override
  void initState() {
    super.initState();
    print('DEBUG (Flutter): initState: Widget initialized.');
    _siteNameController = TextEditingController(text: widget.team?.siteName ?? '');
    _locationController = TextEditingController(text: widget.team?.location ?? '');
    _descriptionController = TextEditingController(text: widget.team?.description ?? '');
    _isNewSite = widget.team?.isNewSite ?? false;

    if (widget.team != null) {
      _selectedTeamMembers = List<User>.from(widget.team?.members ?? []);
      _selectedTeamLeader = widget.team!.teamLeader;
      _displayCreatedAt = widget.team!.createdAt;
      _displayUpdatedAt = widget.team!.updatedAt;
      print('DEBUG (Flutter): initState: Editing team. _selectedTeamLeader set from widget.team: ${_selectedTeamLeader?.name} (${_selectedTeamLeader?.id})');
    } else {
      _getCurrentLocation();
      _displayCreatedAt = DateTime.now();
      _displayUpdatedAt = DateTime.now();
      print('DEBUG (Flutter): initState: Creating new team. _selectedTeamLeader is currently null.');
    }

    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    print('DEBUG (Flutter): _loadInitialData: Started.');
    final currentUser = await AuthManager().getCurrentUser();
    if (!mounted) return;

    if (currentUser == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error, color: Colors.white),
                const SizedBox(width: 8),
                const Text('Error: Could not retrieve current user. Please log in again.'),
              ],
            ),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            duration: Duration(seconds: 1),
          ),
        );
      }
      if (mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
      }
      return;
    }

    setState(() {
      _currentLoggedInUser = currentUser;
    });

    // Always fetch team members first
    await _fetchAvailableTeamMembers();

    if (_currentLoggedInUser!.role == 'admin') {
      // For admin, always fetch available leaders and allow selection
      await _fetchAvailableTeamLeaders();
      
      if (widget.team == null) {
        // Creating new team as admin - no auto-selection
        setState(() {
          _selectedTeamLeader = null;
        });
      }
      // For editing existing team, _selectedTeamLeader is already set from initState
    } else if (_currentLoggedInUser!.role == 'team_leader') {
      // For team leader creating new team, auto-select themselves
      if (widget.team == null) {
        setState(() {
          _selectedTeamLeader = _currentLoggedInUser;
          _availableTeamLeaders = [_currentLoggedInUser!];
        });
      } else {
        // For editing, keep existing leader
        setState(() {
          _availableTeamLeaders = _selectedTeamLeader != null ? [_selectedTeamLeader!] : [];
        });
      }
    }
  }

  Future<void> _getCurrentLocation() async {
    if (!mounted) return;

    setState(() {
      _isGettingLocation = true;
    });

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          setState(() {
            _isGettingLocation = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.location_off, color: Colors.white),
                  const SizedBox(width: 8),
                  const Text('Location services are disabled.'),
                ],
              ),
              backgroundColor: Colors.orange,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              duration: Duration(seconds: 1),
            ),
          );
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            setState(() {
              _isGettingLocation = false;
            });
          }
          return;
        }
      }

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      List<Placemark> placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (mounted) {
        setState(() {
          _isGettingLocation = false;
        });
        
        if (placemarks.isNotEmpty) {
          Placemark place = placemarks.first;
          String areaName = '';

          if (place.name != null && place.name!.isNotEmpty) {
            areaName = place.name!;
          } else if (place.locality != null && place.locality!.isNotEmpty) {
            areaName = place.locality!;
          }

          if (place.administrativeArea != null && place.administrativeArea!.isNotEmpty && !areaName.contains(place.administrativeArea!)) {
            areaName += (areaName.isNotEmpty ? ', ' : '') + place.administrativeArea!;
          }

          setState(() {
            _locationController.text = areaName;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isGettingLocation = false;
        });
      }
    }
  }

  Future<void> _fetchAvailableTeamMembers() async {
    if (!mounted) return;
    setState(() {
      _isLoadingMembers = true;
    });
      try {
    final List<User> fetchedMembers = await _apiService.getUsersByRole('team_member');

    List<User> availableMembers = [];

    for (User user in fetchedMembers) {
      // Fetch teams assigned to this member
      final List<Team> memberTeams = await _apiService.getTeamsForMember(user.id);
      
      // Check if user is NOT part of any active team
      final bool hasActiveTeam = memberTeams.any((team) => team.status.toLowerCase() == 'active');
      
      if (!hasActiveTeam) {
        availableMembers.add(user);
      }
    }
    if (mounted) {
      setState(() {
        if (_currentLoggedInUser != null) {
          // Exclude current logged in user as before
          _availableTeamMembers = availableMembers.where((user) => user.id != _currentLoggedInUser!.id).toList();
        } else {
          _availableTeamMembers = availableMembers;
        }
      });
    }
  }  catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error, color: Colors.white),
                const SizedBox(width: 8),
                Text('Failed to load team members: $e'),
              ],
            ),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            duration: Duration(seconds: 1),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingMembers = false;
        });
      }
    }
  }

  Future<void> _fetchAvailableTeamLeaders() async {
    if (!mounted) return;
    setState(() {
      _isLoadingLeaders = true;
    });
    try {
      List<User> fetchedLeaders = [];

      final List<User> teamLeaders = await _apiService.getUsersByRole('team_leader');
      fetchedLeaders.addAll(teamLeaders);

      final List<User> admins = await _apiService.getUsersByRole('admin');
      fetchedLeaders.addAll(admins);

      final uniqueLeaders = <User>{};
      final uniqueLeaderIds = <String>{};
      for (var user in fetchedLeaders) {
        if (!uniqueLeaderIds.contains(user.id)) {
          uniqueLeaderIds.add(user.id);
          uniqueLeaders.add(user);
        }
      }

      if (mounted) {
        setState(() {
          _availableTeamLeaders = uniqueLeaders.toList();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error, color: Colors.white),
                const SizedBox(width: 8),
                Text('Failed to load team leaders: $e'),
              ],
            ),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            duration: Duration(seconds: 1),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingLeaders = false;
        });
      }
    }
  }

  Future<void> _showMultiSelectMemberDialog() async {
    List<User> tempSelectedMembers = List.from(_selectedTeamMembers);

    final List<User>? results = await showDialog<List<User>>(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.7,
                  maxWidth: MediaQuery.of(context).size.width * 0.9,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Header
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: const BoxDecoration(
                        color: Color(0xFF004f98),
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(16),
                          topRight: Radius.circular(16),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.group_add,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Select Team Members',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Content
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        child: _isLoadingMembers
                            ? const Center(child: CircularProgressIndicator(color: Color(0xFF004f98)))
                            : _availableTeamMembers.isEmpty
                                ? Center(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.people_outline, size: 50, color: Colors.grey[400]),
                                        const SizedBox(height: 16),
                                        const Text('No available team members to select.'),
                                      ],
                                    ),
                                  )
                                : ListView.builder(
                                    shrinkWrap: true,
                                    itemCount: _availableTeamMembers.length,
                                    itemBuilder: (context, index) {
                                      final user = _availableTeamMembers[index];
                                      final bool isSelected = tempSelectedMembers.any((selectedUser) => selectedUser.id == user.id);
                                      return Card(
                                        margin: const EdgeInsets.only(bottom: 8),
                                        elevation: 1,
                                        child: CheckboxListTile(
                                          activeColor: const Color(0xFF004f98),
                                          title: Text(
                                            user.name,
                                            style: const TextStyle(fontWeight: FontWeight.w500),
                                          ),
                                          subtitle: Text(
                                            user.email,
                                            style: TextStyle(color: Colors.grey[600], fontSize: 12),
                                          ),
                                          value: isSelected,
                                          onChanged: (bool? selected) {
                                            setDialogState(() {
                                              if (selected ?? false) {
                                                tempSelectedMembers.add(user);
                                              } else {
                                                tempSelectedMembers.removeWhere((element) => element.id == user.id);
                                              }
                                            });
                                          },
                                        ),
                                      );
                                    },
                                  ),
                      ),
                    ),
                    // Actions
                    Container(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextButton(
                              onPressed: () {
                                Navigator.of(context).pop();
                              },
                              child: Text(
                                'Cancel',
                                style: TextStyle(color: Colors.grey[600]),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () {
                                Navigator.of(context).pop(tempSelectedMembers);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF004f98),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              child: Text('Done (${tempSelectedMembers.length})'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (results != null) {
      setState(() {
        _selectedTeamMembers = results;
      });
    }
  }

  void _submitForm() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_currentLoggedInUser?.role == 'admin' && _selectedTeamLeader == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.warning, color: Colors.white),
              const SizedBox(width: 8),
              const Text('Please select a Team Leader.'),
            ],
          ),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          duration: Duration(seconds: 1),
        ),
      );
      return;
    }

    if (!mounted) return;
    
    setState(() {
      _isSaving = true;
    });

    try {
      Map<String, dynamic> teamDataForApi = {
        'siteName': _siteNameController.text,
        'location': _locationController.text,
        'description': _descriptionController.text.isEmpty ? null : _descriptionController.text,
        'isNewSite': _isNewSite,
        'status': widget.team?.status ?? 'active',
        'members': _selectedTeamMembers.map((user) => user.id).toList(),
      };

      if (_selectedTeamLeader != null) {
        teamDataForApi['leader'] = _selectedTeamLeader!.id;
      }

      Map<String, dynamic> result;
      if (widget.team == null) {
        result = await _apiService.createTeam(teamDataForApi);
      } else {
        result = await _apiService.updateTeam(widget.team!.id, teamDataForApi);
      }

      if (mounted) {
        if (result['success']) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(result['message'] ?? (widget.team == null ? 'Team created successfully!' : 'Team updated successfully!')),
                ],
              ),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              duration: Duration(seconds: 1),
            ),
          );
          Navigator.pop(context, true);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.error, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(result['message'] ?? (widget.team == null ? 'Failed to create team.' : 'Failed to update team.')),
                ],
              ),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              duration: Duration(seconds: 1),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error, color: Colors.white),
                const SizedBox(width: 8),
                Text('Error: ${e.toString()}'),
              ],
            ),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            duration: Duration(seconds: 1),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _siteNameController.dispose();
    _locationController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF004f98);
    final bool isAdmin = _currentLoggedInUser?.role == 'admin';

    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: Column(
        children: [
          // Enhanced Navbar (simplified - no save button)
          Container(
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + 10,
              left: 16,
              right: 16,
              bottom: 20,
            ),
            decoration: const BoxDecoration(
              color: primaryColor,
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
                Expanded(
                  child: Center(
                    child: Text(
                      widget.team == null ? 'Create New Team' : 'Edit Team',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 40), // Placeholder to center the title
              ],
            ),
          ),

          // Form Content with proper constraints
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Container(
                constraints: BoxConstraints(
                  minWidth: 0,
                  maxWidth: double.infinity,
                  minHeight: 0,
                  maxHeight: double.infinity,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Basic form fields (with proper constraints)
                      SizedBox(
                        width: double.infinity,
                        child: _buildTextField(
                          controller: _siteNameController,
                          label: 'Site Name',
                          hint: 'Enter site name',
                          icon: Icons.business,
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Please enter a site name';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: _buildTextField(
                          controller: _locationController,
                          label: 'Area Name (Location)',
                          hint: 'e.g., Chennai Beach, City Park',
                          icon: Icons.location_on,
                          suffixIcon: _isGettingLocation
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : IconButton(
                                  icon: const Icon(Icons.my_location, color: primaryColor),
                                  onPressed: _getCurrentLocation,
                                  tooltip: 'Get Current Location',
                                ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Please enter a location/area name';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: _buildTextField(
                          controller: _descriptionController,
                          label: 'Description (Optional)',
                          hint: 'Enter description',
                          icon: Icons.description,
                          maxLines: 3,
                        ),
                      ),
                      const SizedBox(height: 16),
                      
                      // New Site Toggle (with proper constraints)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.withOpacity(0.2)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.grey.withOpacity(0.1),
                              spreadRadius: 0,
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: _isNewSite 
                                    ? primaryColor.withOpacity(0.1)
                                    : Colors.grey.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.new_releases,
                                color: _isNewSite ? primaryColor : Colors.grey[600],
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'New Site',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 16,
                                    ),
                                  ),
                                  Text(
                                    'Mark this as a new site location',
                                    style: TextStyle(
                                      color: Colors.grey,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: _isNewSite,
                              onChanged: (value) {
                                setState(() {
                                  _isNewSite = value;
                                });
                              },
                              activeColor: primaryColor,
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Team Leader Section - FIXED WITH PROPER CONSTRAINTS
                      _buildSectionCard(
                        title: 'Team Leader',
                        icon: Icons.person_pin,
                        children: [
                          if (isAdmin)
                            // ADMIN: Show dropdown to select team leader (with proper constraints)
                            Column(
                              children: [
                                if (_isLoadingLeaders)
                                  const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(20),
                                      child: CircularProgressIndicator(color: primaryColor),
                                    ),
                                  )
                                else if (_availableTeamLeaders.isEmpty)
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(20),
                                    decoration: BoxDecoration(
                                      color: Colors.red.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Colors.red.withOpacity(0.3)),
                                    ),
                                    child: const Row(
                                      children: [
                                        Icon(Icons.warning, color: Colors.red),
                                        SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            'No available team leaders found. Please add users with "team_leader" or "admin" roles.',
                                            style: TextStyle(color: Colors.red),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else
                                Container(
                                  width: double.infinity,
                                  child: DropdownButtonFormField<User>(
                                    value: _selectedTeamLeader,
                                    isExpanded: true, // This is crucial to prevent overflow
                                    decoration: InputDecoration(
                                      labelText: 'Select Team Leader',
                                      hintText: 'Choose a Team Leader',
                                      prefixIcon: const Icon(Icons.person, color: primaryColor),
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
                                    items: _availableTeamLeaders.map((leader) {
                                      return DropdownMenuItem<User>(
                                        value: leader,
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 32,
                                              height: 32,
                                              decoration: BoxDecoration(
                                                color: primaryColor.withOpacity(0.1),
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Center(
                                                child: Text(
                                                  leader.name.isNotEmpty ? leader.name[0].toUpperCase() : '?',
                                                  style: const TextStyle(
                                                    color: primaryColor,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Flexible( // Changed from Expanded to Flexible
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    leader.name,
                                                    style: const TextStyle(fontWeight: FontWeight.w500),
                                                    overflow: TextOverflow.ellipsis, // Add this
                                                    maxLines: 1, // Add this
                                                  ),
                                                  Text(
                                                    leader.role.replaceAll('_', ' ').toUpperCase(),
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: Colors.grey[600],
                                                    ),
                                                    overflow: TextOverflow.ellipsis, // Add this
                                                    maxLines: 1, // Add this
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                    // Add selectedItemBuilder to handle selected item overflow
                                    selectedItemBuilder: (BuildContext context) {
                                      return _availableTeamLeaders.map<Widget>((User leader) {
                                        return Row(
                                          children: [
                                            Container(
                                              width: 24,
                                              height: 24,
                                              decoration: BoxDecoration(
                                                color: primaryColor.withOpacity(0.1),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Center(
                                                child: Text(
                                                  leader.name.isNotEmpty ? leader.name[0].toUpperCase() : '?',
                                                  style: const TextStyle(
                                                    color: primaryColor,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Flexible(
                                              child: Text(
                                                leader.name,
                                                style: const TextStyle(fontWeight: FontWeight.w500),
                                                overflow: TextOverflow.ellipsis,
                                                maxLines: 1,
                                              ),
                                            ),
                                          ],
                                        );
                                      }).toList();
                                    },
                                    onChanged: (User? newUser) {
                                      setState(() {
                                        _selectedTeamLeader = newUser;
                                        print('DEBUG (Flutter): Dropdown onChanged: _selectedTeamLeader set to: ${newUser?.name} (${newUser?.id})');
                                      });
                                    },
                                    validator: (User? value) {
                                      if (value == null) {
                                        return 'Please select a team leader';
                                      }
                                      return null;
                                    },
                                  ),
                                ),

                              ],
                            )
                          else
                            // NON-ADMIN: Show selected leader info (with proper constraints)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: primaryColor.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: primaryColor.withOpacity(0.3)),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: primaryColor,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Center(
                                      child: Text(
                                        _selectedTeamLeader?.name.isNotEmpty == true 
                                            ? _selectedTeamLeader!.name[0].toUpperCase() 
                                            : '?',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Team Leader',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: primaryColor,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        Text(
                                          _selectedTeamLeader?.name ?? "Loading...",
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.verified, color: primaryColor),
                                ],
                              ),
                            ),
                        ],
                      ),

                      const SizedBox(height: 20),

                      // Team Members Section (with proper constraints)
                      _buildSectionCard(
                        title: 'Team Members',
                        icon: Icons.group,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${_selectedTeamMembers.length} member${_selectedTeamMembers.length == 1 ? '' : 's'} selected',
                                  style: TextStyle(
                                    color: Colors.grey[600],
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              ElevatedButton.icon(
                                onPressed: _isLoadingMembers ? null : _showMultiSelectMemberDialog,
                                icon: _isLoadingMembers
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.person_add, size: 18),
                                label: const Text('Select Members'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: primaryColor,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          _selectedTeamMembers.isEmpty
                              ? Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(24),
                                  decoration: BoxDecoration(
                                    color: Colors.grey[100],
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.grey.withOpacity(0.3)),
                                  ),
                                  child: Center(
                                    child: Column(
                                      children: [
                                        Icon(Icons.people_outline, size: 40, color: Colors.grey[400]),
                                        const SizedBox(height: 8),
                                        Text(
                                          'No team members selected',
                                          style: TextStyle(color: Colors.grey[600]),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : Container(
                                  width: double.infinity,
                                  child: Wrap(
                                    spacing: 8.0,
                                    runSpacing: 8.0,
                                    children: _selectedTeamMembers.map((user) {
                                      return IntrinsicWidth(
                                        child: Container(
                                          constraints: const BoxConstraints(maxWidth: 200),
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                          decoration: BoxDecoration(
                                            color: primaryColor.withOpacity(0.1),
                                            borderRadius: BorderRadius.circular(20),
                                            border: Border.all(color: primaryColor.withOpacity(0.3)),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 24,
                                                height: 24,
                                                decoration: BoxDecoration(
                                                  color: primaryColor,
                                                  borderRadius: BorderRadius.circular(12),
                                                ),
                                                child: Center(
                                                  child: Text(
                                                    user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  user.name,
                                                  style: const TextStyle(
                                                    color: primaryColor,
                                                    fontWeight: FontWeight.w500,
                                                    fontSize: 14,
                                                  ),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              GestureDetector(
                                                onTap: () {
                                                  setState(() {
                                                    _selectedTeamMembers.removeWhere((element) => element.id == user.id);
                                                  });
                                                },
                                                child: Container(
                                                  padding: const EdgeInsets.all(2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.red.withOpacity(0.2),
                                                    borderRadius: BorderRadius.circular(10),
                                                  ),
                                                  child: const Icon(
                                                    Icons.close,
                                                    size: 14,
                                                    color: Colors.red,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ),
                          
                          // Save Button placed here (under team members)
                          const SizedBox(height: 24),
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
                                elevation: 2,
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
                                        Text(widget.team == null ? 'Creating Team...' : 'Saving Changes...'),
                                      ],
                                    )
                                  : Text(
                                      widget.team == null ? 'Create Team' : 'Save Changes',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),

                      // Timestamps (if editing)
                      if (widget.team != null) ...[
                        const SizedBox(height: 20),
                        _buildSectionCard(
                          title: 'Timestamps',
                          icon: Icons.access_time,
                          children: [
                            if (_displayCreatedAt != null)
                              _buildTimestampRow(
                                icon: Icons.add_circle_outline,
                                label: 'Created At',
                                timestamp: _displayCreatedAt!,
                              ),
                            if (_displayUpdatedAt != null) ...[
                              const SizedBox(height: 8),
                              _buildTimestampRow(
                                icon: Icons.update,
                                label: 'Last Updated',
                                timestamp: _displayUpdatedAt!,
                              ),
                            ],
                          ],
                        ),
                      ],

                      const SizedBox(height: 20),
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

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 0,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF004f98).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    icon,
                    color: const Color(0xFF004f98),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
    String? Function(String?)? validator,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: const Color(0xFF004f98)),
        suffixIcon: suffixIcon,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF004f98), width: 1.5),
        ),
        filled: true,
        fillColor: Colors.grey[50],
      ),
      validator: validator,
    );
  }

  Widget _buildTimestampRow({
    required IconData icon,
    required String label,
    required DateTime timestamp,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Colors.grey[600]),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            fontWeight: FontWeight.w500,
            color: Colors.grey[700],
            fontSize: 13,
          ),
        ),
        Text(
          '${timestamp.toLocal().toIso8601String().substring(0, 10)} ${timestamp.toLocal().toIso8601String().substring(11, 16)}',
          style: TextStyle(
            color: Colors.grey[800],
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}
