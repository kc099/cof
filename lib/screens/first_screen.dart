import 'dart:async';
import 'package:cof/screens/track_config_screen.dart';
import 'package:flutter/services.dart';
// import 'filehelper.dart'; // Import FileHelper
import 'package:flutter/material.dart';
import './second_screen.dart';
import 'db_file.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class FirstScreen extends StatefulWidget {
  // final List<double> cof;
  // final List<String> time;
  // final List<double> distance;
  // final int brakecount;

  @override
  _FirstScreenState createState() => _FirstScreenState();

  FirstScreen(
      {super.key}); // Initialize with an empty list or any default values
}

class _FirstScreenState extends State<FirstScreen> {
  // Form key for validation
  final _formKey = GlobalKey<FormState>();

  // Controllers for the text fields
  final List<TextEditingController> _textControllers = List.generate(17,
      (index) => TextEditingController()); // 12: last for Machine Number/Name

  final TextEditingController _dateController = TextEditingController();
  final TextEditingController _timeController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  final TextEditingController _operatorNameController = TextEditingController();
  final TextEditingController _divisionController = TextEditingController();
  final TextEditingController _sectionController = TextEditingController();
  final TextEditingController _trackLubricatorController =
      TextEditingController();
  final TextEditingController _curveNumberController = TextEditingController();
  final TextEditingController _upDownLineController = TextEditingController();
  final TextEditingController _slDlController = TextEditingController();
  final TextEditingController _degreeRadiusController = TextEditingController();
  final TextEditingController _curveTypeController = TextEditingController();
  final TextEditingController _chainageController = TextEditingController();
  final TextEditingController _lhRhController = TextEditingController();
  final TextEditingController _lengthController = TextEditingController();
  final TextEditingController _startingPoleController = TextEditingController();
  final TextEditingController _endPoleController = TextEditingController();
  final TextEditingController _gaugeController = TextEditingController();
  final DatabaseHelper dbHelper = DatabaseHelper();
  // final FileHelper fileHelper = FileHelper();

  // Variables for date and time
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  Timer? _timer;
  int _batterypercent = 0;
  int _previousBatteryPercent = 0;

  @override
  void initState() {
    super.initState();
    _fetchDataFromServer();
    _startTimers();
    _selectedDate = DateTime.now();
    _selectedTime = TimeOfDay.now();
    _dateController.text = _formatDate(_selectedDate!);
    _timeController.text = _formatTime(_selectedTime!);
    _loadSavedData();
  }

  void _startTimers() {
    if (_timer == null || !_timer!.isActive) {
      _timer = Timer.periodic(Duration(milliseconds: 60000), (timer) {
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
        double rawPercentage =
            (((_parseToDouble(values[10]) - 1.2) * 100 / 2.1));
        _batterypercent = ((rawPercentage - 90) * 10).round().clamp(0, 100);
        setState(() {
          _batterypercent = _batterypercent;
        });
        _buildBatteryStatus();
      }
    } catch (e) {
      // print('Error fetching data: $e');
    }
  }

  double _parseToDouble(String value) {
    try {
      return double.parse(value);
    } catch (_) {
      return 0.0;
    }
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}-${date.month.toString().padLeft(2, '0')}-${date.year}';
  }

  String _formatTime(TimeOfDay time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    // Dispose of the controllers when the widget is disposed
    for (var controller in _textControllers) {
      controller.dispose();
    }
    _dateController.dispose();
    _timeController.dispose();
    _timer?.cancel();
    super.dispose();
  }

  // Function to pick a date
  Future<void> _pickDate() async {
    DateTime initialDate = _selectedDate ?? DateTime.now();
    DateTime? date = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date != null) {
      setState(() {
        _selectedDate = date;
        _dateController.text = _formatDate(_selectedDate!);
      });
    }
  }

  // Function to pick a time
  Future<void> _pickTime() async {
    TimeOfDay initialTime = _selectedTime ?? TimeOfDay.now();
    TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
    if (time != null) {
      setState(() {
        _selectedTime = time;
        _timeController.text = _formatTime(_selectedTime!);
      });
    }
  }

  String _cleanInput(String input) {
    // Remove leading/trailing spaces
    String cleaned = input.trim();

    // Remove any special characters (keep only alphanumeric and basic punctuation)
    cleaned = cleaned.replaceAll(RegExp(r'[^\w\s.\-]'), '');

    // Remove internal spaces if needed (optional)
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), '');

    return cleaned;
  }

  List<String> _getAllEntries() {
    return [
      _dateController.text, // Index 0: Date
      _timeController.text, // Index 1: Time
      _divisionController
          .text, // Index 2: Location ❌ WRONG - should be Division
      _sectionController
          .text, // Index 3: Operator Name ❌ WRONG - should be Section
      _trackLubricatorController
          .text, // Index 4: Division ❌ WRONG - should be Track Lubricator
      _curveNumberController
          .text, // Index 5: Section ❌ WRONG - should be Curve Number
      _degreeRadiusController
          .text, // Index 6: Track Lubricator ❌ WRONG - should be Degree/Radius
      _chainageController
          .text, // Index 7: Curve Number ❌ WRONG - should be Chainage
      _lengthController
          .text, // Index 8: Up/Down Line ❌ WRONG - should be Length
      _startingPoleController
          .text, // Index 9: SL/DL ❌ WRONG - should be Starting Pole
      _endPoleController
          .text, // Index 10: Degree/Radius ❌ WRONG - should be End Pole
      _curveTypeController.text, // Index 11: Curve Type
      _lhRhController.text, // Index 12: Chainage ❌ WRONG - should be LH/RH
      _upDownLineController
          .text, // Index 13: LH/RH ❌ WRONG - should be Up/Down Line
      _slDlController.text, // Index 14: Length ❌ WRONG - should be SL/DL
      _gaugeController
          .text, // Index 15: Starting Pole ❌ WRONG - should be Rail Type
      _operatorNameController
          .text, // Index 16: End Pole ❌ WRONG - should be Operator Name
      _locationController.text, // Index 17: Gauge ❌ WRONG - should be Location
    ];
  }

  // Load saved data from SharedPreferences
  Future<void> _loadSavedData() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Load specific controllers
      _locationController.text = prefs.getString('location') ?? '';
      _operatorNameController.text = prefs.getString('operator') ?? '';
      _divisionController.text = prefs.getString('division') ?? '';
      _sectionController.text = prefs.getString('section') ?? '';
      _trackLubricatorController.text =
          prefs.getString('track_lubricator_serial') ?? '';
      _curveNumberController.text = prefs.getString('curve_number') ?? '';
      _upDownLineController.text = prefs.getString('up_down_line') ?? '';
      _slDlController.text = prefs.getString('sl_dl') ?? '';
      _degreeRadiusController.text = prefs.getString('degree_radius') ?? '';
      _curveTypeController.text = prefs.getString('curve_type') ?? '';
      _chainageController.text = prefs.getString('chainage') ?? '';
      _lhRhController.text = prefs.getString('lh_rh') ?? '';
      _lengthController.text = prefs.getString('length') ?? '';
      _startingPoleController.text = prefs.getString('starting_pole') ?? '';
      _endPoleController.text = prefs.getString('end_pole') ?? '';
      _gaugeController.text = prefs.getString('gauge') ?? '';

      setState(() {}); // Refresh UI with loaded data
    } catch (e) {
      // print('Error loading saved data: $e');
    }
  }

  // Save form data
  Future<void> _saveFormData() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Save specific controllers
      await prefs.setString('location', _cleanInput(_locationController.text));
      await prefs.setString(
          'operator', _cleanInput(_operatorNameController.text));
      await prefs.setString('division', _cleanInput(_divisionController.text));
      await prefs.setString('section', _cleanInput(_sectionController.text));
      await prefs.setString('track_lubricator_serial',
          _cleanInput(_trackLubricatorController.text));
      await prefs.setString(
          'curve_number', _cleanInput(_curveNumberController.text));
      await prefs.setString(
          'up_down_line', _cleanInput(_upDownLineController.text));
      await prefs.setString('sl_dl', _cleanInput(_slDlController.text));
      await prefs.setString(
          'degree_radius', _cleanInput(_degreeRadiusController.text));
      await prefs.setString(
          'curve_type', _cleanInput(_curveTypeController.text));
      await prefs.setString('chainage', _cleanInput(_chainageController.text));
      await prefs.setString('lh_rh', _cleanInput(_lhRhController.text));
      await prefs.setString('length', _cleanInput(_lengthController.text));
      await prefs.setString(
          'starting_pole', _cleanInput(_startingPoleController.text));
      await prefs.setString('end_pole', _cleanInput(_endPoleController.text));
      await prefs.setString('gauge', _cleanInput(_gaugeController.text));
    } catch (e) {
      // print('Error saving data: $e');
    }
  }

  Widget _buildBatteryStatus() {
    // Determine the battery icon color
    Color batteryIconColor = _batterypercent > 50
        ? Colors.green
        : (_batterypercent > 20 ? Colors.blue : Colors.red);

    // Check if the battery is charging (i.e., current > previous)
    bool isCharging = _batterypercent > _previousBatteryPercent;
    if (_batterypercent < _previousBatteryPercent) {
      isCharging = false;
    }

    // Set the flash icon visible if charging and battery is not full (100%)
    bool showFlash = isCharging && _batterypercent < 100;
    _previousBatteryPercent = _batterypercent;

    // Battery Icon with Fill
    return Row(
      children: [
        Stack(
          alignment: Alignment.centerLeft,
          children: [
            // Battery Background (unfilled part)
            Container(
              width: 50,
              height: 20,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.black, width: 1),
                borderRadius: BorderRadius.circular(4),
                color: Colors.grey[300],
              ),
            ),
            // Battery Fill (filled part)
            Container(
              width: 50 * (_batterypercent / 100),
              height: 18,
              decoration: BoxDecoration(
                color: batteryIconColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            // Charging Indicator (only show when charging)
            if (showFlash)
              Icon(
                MdiIcons.flash,
                color: Colors.white,
                size: 12,
              ),
          ],
        ),
        SizedBox(width: 5),
        Text(
          '${_batterypercent.toInt()}%',
          style: TextStyle(color: Colors.blue, fontSize: 16),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.orangeAccent,
      appBar: AppBar(
        title: Row(
          children: [
            Text('Record Data Entry',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            Spacer(),
            // IconButton(
            //   icon: Icon(Icons.settings),
            //   onPressed: () {
            //     Navigator.push(
            //       context,
            //       MaterialPageRoute(builder: (context) => TrackConfigScreen()),
            //     );
            //   },
            // ),
            // Display battery percentage in AppBar
            _buildBatteryStatus(),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(20.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Date and Time
              _buildDateField('Date', _dateController, onTap: _pickDate),
              _buildTimeField('Time', _timeController, onTap: _pickTime),

              // Division and Section
              _buildTextField('Division', _divisionController,
                  isRequired: true),
              _buildTextField('Section', _sectionController, isRequired: true),

              // Track Lubricator and Curve Number
              _buildTextField(
                  'Track Lubricator Serial No', _trackLubricatorController,
                  isRequired: true),
              _buildTextField('Curve Number', _curveNumberController,
                  isRequired: true),

              // Degree/Radius and Curve Type
              _buildTextField('Degree/Radius', _degreeRadiusController,
                  isRequired: true),

              // Chainage and LH/RH
              _buildTextField('Chainage', _chainageController,
                  isRequired: true),

              // Length and Starting Pole
              _buildTextField('Length (m)', _lengthController,
                  isRequired: true, keyboardType: TextInputType.number),
              _buildTextField('Starting Pole', _startingPoleController,
                  isRequired: true),
              // End Pole
              _buildTextField('End Pole', _endPoleController, isRequired: true),
              _buildDropdownField('Curve Type', _curveTypeController,
                  ['Simple', 'Compound', 'Transition', 'Reverse'],
                  isRequired: true),
              _buildDropdownField('RH/LH', _lhRhController, ['RH', 'LH'],
                  isRequired: true),
              // UP/Down Line and SL/DL
              _buildDropdownField(
                  'Up/Down Line', _upDownLineController, ['Up', 'Down', 'Both'],
                  isRequired: true),
              _buildDropdownField('SL/DL', _slDlController, ['SL', 'DL'],
                  isRequired: true),
              _buildDropdownField('Gauge', _gaugeController,
                  ['GaugeFace', 'GaugeFaceCorner', 'TopofRail'],
                  isRequired: true),
              // Location and Operator
              _buildTextField('Operator Name', _operatorNameController,
                  isRequired: true),
              _buildTextField('Location', _locationController,
                  isRequired: true),

              SizedBox(height: 30),

              // Buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (context) => TrackConfigScreen()),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white70,
                      padding:
                          EdgeInsets.symmetric(horizontal: 30, vertical: 15),
                    ),
                    child: Text('Railway Info',
                        style: TextStyle(fontSize: 18, color: Colors.black)),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      if (_formKey.currentState!.validate()) {
                        List<String> textEntries = _getAllEntries();
                        _saveFormData();
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => NewPage(
                              textBoxEntries: textEntries,
                              // selectedItems: ['Gauge Face', 'Straight'],
                            ),
                          ),
                        );
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.yellowAccent,
                      padding:
                          EdgeInsets.symmetric(horizontal: 30, vertical: 15),
                    ),
                    child:
                        Text('Proceed to Test', style: TextStyle(fontSize: 18)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDateField(String label, TextEditingController controller,
      {required VoidCallback onTap}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 16))),
          Expanded(
            child: GestureDetector(
              onTap: onTap,
              child: AbsorbPointer(
                child: TextFormField(
                  controller: controller,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(),
                    contentPadding:
                        EdgeInsets.symmetric(vertical: 8.0, horizontal: 10.0),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please select date';
                    }
                    return null;
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeField(String label, TextEditingController controller,
      {required VoidCallback onTap}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 16))),
          Expanded(
            child: GestureDetector(
              onTap: onTap,
              child: AbsorbPointer(
                child: TextFormField(
                  controller: controller,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(),
                    contentPadding:
                        EdgeInsets.symmetric(vertical: 8.0, horizontal: 10.0),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please select time';
                    }
                    return null;
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField(String label, TextEditingController controller,
      {bool isRequired = false,
      TextInputType keyboardType = TextInputType.text}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$label${isRequired ? ' *' : ''}',
              style: TextStyle(fontSize: 16),
            ),
          ),
          Expanded(
            child: TextFormField(
              controller: controller,
              decoration: InputDecoration(
                border: OutlineInputBorder(),
                contentPadding:
                    EdgeInsets.symmetric(vertical: 8.0, horizontal: 10.0),
              ),
              keyboardType: keyboardType,
              //
              inputFormatters: [
                // Prevent spaces
                FilteringTextInputFormatter.deny(RegExp(r'\s')),
                // Or allow but clean later - choose one approach
              ],
              onChanged: (value) {
                // Clean the input in real-time
                final cleanedValue = _cleanInput(value);
                if (cleanedValue != value) {
                  controller.value = controller.value.copyWith(
                    text: cleanedValue,
                    selection:
                        TextSelection.collapsed(offset: cleanedValue.length),
                  );
                }
              },
              validator: (value) {
                if (isRequired && (value == null || value.isEmpty)) {
                  return 'This field is required';
                }
                final cleanedValue = _cleanInput(value ?? '');
                if (cleanedValue != value) {
                  return 'Please avoid spaces and special characters';
                }
                return null;
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdownField(
      String label, TextEditingController controller, List<String> options,
      {bool isRequired = false}) {
    // Ensure unique values for dropdown
    final uniqueOptions = options.toSet().toList();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$label${isRequired ? ' *' : ''}',
              style: TextStyle(fontSize: 16),
            ),
          ),
          Expanded(
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              value: controller.text.isEmpty ? null : controller.text,
              decoration: InputDecoration(
                border: OutlineInputBorder(),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
              items: uniqueOptions.map((String value) {
                return DropdownMenuItem<String>(
                  value: value,
                  child: Text(
                    value,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (newValue) {
                if (newValue != null) {
                  setState(() {
                    controller.text = newValue;
                  });
                }
              },
              validator: (value) {
                if (isRequired && (value == null || value.isEmpty)) {
                  return 'Please select $label';
                }
                return null;
              },
              hint: Text('Select $label'),
            ),
          ),
        ],
      ),
    );
  }
}
