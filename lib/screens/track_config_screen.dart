import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'db_file.dart';
import 'package:http/http.dart' as http;

class TrackConfigScreen extends StatefulWidget {
  @override
  _TrackConfigScreenState createState() => _TrackConfigScreenState();
}

class _TrackConfigScreenState extends State<TrackConfigScreen> {
  final DatabaseHelper dbHelper = DatabaseHelper();
  final _formKey = GlobalKey<FormState>();
  String _settingsPassword = "admin123"; // Default password
  bool _isAuthenticated = false;
  bool _isLoading = true;

  // Railway Section Controllers
  final TextEditingController _railwayController = TextEditingController();
  final TextEditingController _loaNumberController = TextEditingController();
  final TextEditingController _tribometerModelController = TextEditingController();
  final TextEditingController _tribometerSerialController = TextEditingController();
  final TextEditingController _calibrationDateController = TextEditingController();
  final TextEditingController _calibrationValidDateController = TextEditingController();

  // Calibration Section Controllers
  final TextEditingController _calibrationValueController = TextEditingController();
  final TextEditingController _cofValueController = TextEditingController();
  final TextEditingController _currentPasswordController = TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _initializeSettings();
  }

  Future<void> _initializeSettings() async {
    await _loadPassword();
    await _loadConfiguration();
    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _loadPassword() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _settingsPassword = prefs.getString('settingsPassword') ?? 'admin123';
      });
    } catch (e) {
      // print('Error loading password: $e');
      _settingsPassword = 'admin123';
    }
  }

  Future<void> _loadConfiguration() async {
    try {
      final config = await dbHelper.getTrackConfiguration();
      if (config.isNotEmpty) {
        setState(() {
          _railwayController.text = config['railway'] ?? '';
          _loaNumberController.text = config['loa_number'] ?? '';
          _tribometerModelController.text = config['tribometer_model'] ?? '';
          _tribometerSerialController.text = config['tribometer_serial'] ?? '';
          _calibrationDateController.text = config['calibration_date'] ?? '';
          _calibrationValidDateController.text = config['calibration_valid_date'] ?? '';
        });
      }
    } catch (e) {
      // print('Error loading configuration: $e');
    }
  }

  Future<void> _saveConfiguration() async {
    if (_formKey.currentState!.validate()) {
      try {
        await dbHelper.saveTrackConfiguration({
          'railway': _railwayController.text,
          'loa_number': _loaNumberController.text,
          'tribometer_model': _tribometerModelController.text,
          'tribometer_serial': _tribometerSerialController.text,
          'calibration_date': _calibrationDateController.text,
          'calibration_valid_date': _calibrationValidDateController.text,
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Configuration saved successfully!')),
        );

        // Reset authentication after saving
        setState(() {
          _isAuthenticated = false;
        });
      } catch (e) {
        // print('Error saving configuration: $e');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving configuration: ${e.toString()}')),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Please fix the validation errors first')),
      );
    }
  }

  Future<void> _pickDate(TextEditingController controller) async {
    DateTime? date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date != null) {
      setState(() {
        controller.text = DateFormat('dd-MM-yyyy').format(date);
      });
    }
  }

  // Modified _buildTextField to handle authentication
  Widget _buildTextField(String label, TextEditingController controller,
      {bool isRequired = false, bool isDateField = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label${isRequired ? ' *' : ''}',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
          ),
          SizedBox(height: 4),
          isDateField
              ? GestureDetector(
            onTap: () => _authenticateAndExecute(() => _pickDate(controller)),
            child: AbsorbPointer(
              child: TextFormField(
                controller: controller,
                readOnly: true, // Make it read-only until authenticated
                decoration: InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'Select Date',
                  suffixIcon: Icon(Icons.calendar_today),
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  filled: !_isAuthenticated,
                  fillColor: !_isAuthenticated ? Colors.grey[200] : null,
                ),
                validator: (value) {
                  if (isRequired && (value == null || value.isEmpty)) {
                    return 'This field is required';
                  }
                  return null;
                },
              ),
            ),
          )
              : GestureDetector(
            onTap: () => _authenticateAndExecute(null),
            child: AbsorbPointer(
              absorbing: !_isAuthenticated,
              child: TextFormField(
                controller: controller,
                readOnly: !_isAuthenticated, // Make it read-only until authenticated
                decoration: InputDecoration(
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  filled: !_isAuthenticated,
                  fillColor: !_isAuthenticated ? Colors.grey[200] : null,
                ),
                validator: (value) {
                  if (isRequired && (value == null || value.isEmpty)) {
                    return 'This field is required';
                  }
                  return null;
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Helper method to authenticate before allowing edits
  Future<void> _authenticateAndExecute(Function? functionToExecute) async {
    if (!_isAuthenticated) {
      final authenticated = await _showPasswordDialog();
      if (authenticated) {
        setState(() {
          _isAuthenticated = true;
        });
        // If there's a function to execute after authentication, execute it
        if (functionToExecute != null) {
          functionToExecute();
        }
      }
    } else {
      // If already authenticated, just execute the function
      if (functionToExecute != null) {
        functionToExecute();
      }
    }
  }

  // Modified start button with authentication
  void _onStartButtonPressed() async {
    if (!_isAuthenticated) {
      final authenticated = await _showPasswordDialog();
      if (!authenticated) {
        return; // Don't proceed if authentication fails
      }
      setState(() {
        _isAuthenticated = true;
      });
    }

    // Now proceed with the start functionality
    try {
      final response = await http.get(Uri.parse('http://192.168.4.1/start'));
    } catch(e) {
      //print('Error starting calibration: $e');
    }

    // Start fetching data from the server every 500ms
    if (_timer == null || !_timer!.isActive) {
      _timer = Timer.periodic(Duration(milliseconds: 500), (timer) {
        _fetchDataFromServer();
      });
    }
  }

  Future<void> _fetchDataFromServer() async {
    try {
      final response = await http.get(Uri.parse('http://192.168.4.1/data'));
      if (response.statusCode == 200) {
        final responseBody = response.body.replaceAll(RegExp(r'[{}"]'), '');
        List<String> values = responseBody.split(',');
        if (values.isNotEmpty && values.length > 9) {
          double weight = double.parse(values[9]);
          double parsedValue = _parseToDouble(values[0]);
          setState(() {
            _calibrationValueController.text = "${weight.toStringAsFixed(2)} Kg";
            _cofValueController.text= parsedValue.toStringAsFixed(2);
          });
        }
      }
    } catch (e) {
      // print('Error fetching calibration data: $e');
    }
  }
  double _parseToDouble(String value) {
    try {
      return double.parse(value);
    } catch (_) {
      return 0.0;
    }
  }

  void _onStopButtonPressed() async {
    try {
      final response = await http.get(Uri.parse('http://192.168.4.1/stop'));
    } catch(e) {
      // print('Error stopping calibration: $e');
    }
    if (_timer != null && _timer!.isActive) {
      _timer!.cancel();
      _timer = null;
    }
    // Only update calibration date if authenticated
    if (_isAuthenticated) {
      setState(() {
        _calibrationDateController.text = DateFormat('dd-MM-yyyy').format(DateTime.now());
      });
    }
  }

  Future<void> _savePassword(String newPassword) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('settingsPassword', newPassword);
      setState(() {
        _settingsPassword = newPassword;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password changed successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      // print('Error saving password: $e');
      if (mounted) {
        _showErrorDialog('Error', 'Failed to change password: $e');
      }
    }
  }

  Future<bool> _showPasswordDialog() async {
    _currentPasswordController.clear();
    return await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Enter Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Please enter the settings password to make changes:'),
            const SizedBox(height: 15),
            TextField(
              controller: _currentPasswordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.lock),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              if (_currentPasswordController.text == _settingsPassword) {
                Navigator.pop(context, true);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Incorrect password'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            child: const Text('Submit'),
          ),
        ],
      ),
    ) ?? false;
  }

  Future<void> _showChangePasswordDialog() async {
    // First authenticate before allowing password change
    final authenticated = await _showPasswordDialog();
    if (!authenticated) {
      return;
    }

    _newPasswordController.clear();
    _confirmPasswordController.clear();

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Change Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _newPasswordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'New Password',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),
            const SizedBox(height: 15),
            TextField(
              controller: _confirmPasswordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Confirm New Password',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              if (_newPasswordController.text.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Password cannot be empty'),
                    backgroundColor: Colors.red,
                  ),
                );
              } else if (_newPasswordController.text != _confirmPasswordController.text) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Passwords do not match'),
                    backgroundColor: Colors.red,
                  ),
                );
              } else {
                _savePassword(_newPasswordController.text);
                Navigator.pop(context);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _showErrorDialog(String title, String message) async {
    return showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: Colors.orangeAccent,
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.orangeAccent,
      appBar: AppBar(

        title: Text('Configuration'),
        actions: [
          IconButton(
            icon: const Icon(Icons.lock_reset),
            onPressed: _showChangePasswordDialog,
            tooltip: 'Change Password',
          ),
          if (_isAuthenticated)
            IconButton(
              icon: const Icon(Icons.save),
              onPressed: _saveConfiguration,
              tooltip: 'Save Configuration',
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Railway Information Section
                Card(
                  elevation: 3,
                  color: Colors.orangeAccent,
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Railway Information',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.blue),
                        ),
                        SizedBox(height: 15),
                        _buildTextField('Railway', _railwayController, isRequired: true),
                        _buildTextField('Railway LOA Number', _loaNumberController, isRequired: true),
                        _buildTextField('Tribometer Model', _tribometerModelController, isRequired: true),
                        _buildTextField('Tribometer Serial Number', _tribometerSerialController, isRequired: true),
                        _buildTextField('Tribometer Calibration Date', _calibrationDateController, isRequired: true, isDateField: true),
                        _buildTextField('Tribometer Calibration Valid Date', _calibrationValidDateController, isRequired: true, isDateField: true),
                      ],
                    ),
                  ),
                ),

                SizedBox(height: 20),

                // Calibration Section
                Card(
                  color: Colors.orangeAccent,
                  elevation: 3,
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Calibration',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.blue),
                        ),
                        SizedBox(height: 15),
                        // Calibration Value field - always read-only
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Calibration Value',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                              ),
                              SizedBox(height: 4),
                              TextFormField(
                                controller: _calibrationValueController,
                                readOnly: true,
                                decoration: InputDecoration(
                                  border: OutlineInputBorder(),
                                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                  filled: true,
                                  fillColor: Colors.grey[200],
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: 15),
                        // Calibration Value field - always read-only
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'COF Value',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                              ),
                              SizedBox(height: 4),
                              TextFormField(
                                controller: _cofValueController,
                                readOnly: true,
                                decoration: InputDecoration(
                                  border: OutlineInputBorder(),
                                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                  filled: true,
                                  fillColor: Colors.grey[200],
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: 20),
                        Center(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              ElevatedButton(
                                onPressed: _onStartButtonPressed,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green,
                                  padding: EdgeInsets.symmetric(horizontal: 40, vertical: 15),
                                ),
                                child: Text(
                                  'Start',
                                  style: TextStyle(fontSize: 18, color: Colors.white),
                                ),
                              ),
                              ElevatedButton(
                                onPressed: _onStopButtonPressed,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red,
                                  padding: EdgeInsets.symmetric(horizontal: 40, vertical: 15),
                                ),
                                child: Text(
                                  'End',
                                  style: TextStyle(fontSize: 18, color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                SizedBox(height: 30),

                // Authentication Status Indicator
                Center(
                  child: Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _isAuthenticated ? Colors.green[100] : Colors.orange[100],
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _isAuthenticated ? Colors.green : Colors.orange,
                      ),
                    ),
                    child: Text(
                      _isAuthenticated ? 'Editing Mode - Changes Enabled' : 'View Mode - Tap any field to edit',
                      style: TextStyle(
                        color: _isAuthenticated ? Colors.green[800] : Colors.orange[800],
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _railwayController.dispose();
    _loaNumberController.dispose();
    _tribometerModelController.dispose();
    _tribometerSerialController.dispose();
    _calibrationDateController.dispose();
    _calibrationValidDateController.dispose();
    _calibrationValueController.dispose();
    _cofValueController.dispose();
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    _timer?.cancel();
    super.dispose();
  }
}