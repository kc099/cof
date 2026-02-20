import 'dart:async';
import 'dart:io'; // Import this for File
import 'dart:ui' as ui;
import 'dart:math';
import 'dart:typed_data';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart'
    show getApplicationDocumentsDirectory;
import 'package:fl_chart/fl_chart.dart';
import 'package:pdf/pdf.dart';
// import 'filehelper.dart'; // Import FileHelper
import 'db_file.dart'; // Import DatabaseHelper
//import 'package:excel/excel.dart' as excel;  // Alias the Border class from excel
import 'package:intl/intl.dart';
import 'first_screen.dart'; // Import the first screen (if necessary)
import 'package:permission_handler/permission_handler.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:excel/excel.dart';
import 'package:excel/excel.dart' as excel1;
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:vibration/vibration.dart';
import 'package:flutter/rendering.dart'; // For RenderRepaintBoundary
import 'package:flutter/services.dart'; // For rootBundle

class NewPage extends StatefulWidget {
  final List<String> textBoxEntries;

  // Constructor to receive data
  NewPage({required this.textBoxEntries});

  @override
  _NewPageState createState() => _NewPageState();
}

class _NewPageState extends State<NewPage> {
  List<FlSpot> _graphData = [];
  double _cof = 0.0;
  double _distance = 0.0;
  double prevdistance = 0.0;
  double distanceMoved = 0.0;
  String _brakeStatus = 'OFF';
  int _brakeCount = 0;
  bool _isTestRunning = false;
  // final FileHelper fileHelper = FileHelper();
  final DatabaseHelper dbHelper = DatabaseHelper();
  List<String> times = [];
  WebSocketChannel? _channel;
  List<double> cofValues = [];
  List<double> Cofs = [];
  List<double> dists = [];
  double currentCof = 0.0;
  String currentTime = '';
  int timetobattery = 60; // in seconds
  Timer? _timer;
  Timer? _timer1;
  int _batterypercent = 0;
  int _previousBatteryPercent = 0;
  Map<String, dynamic> _trackConfig = {};
  List<double> _previousCofs = [];
  List<double> _prevdists = [];
  String date = '';
  String time = '';
  String time1 = '';
  double _latestRawDistance = 0.0;
  DateTime? _lastDialogDismissTime;

  // New variables for distance-based brake prompting
  double? _targetLength;
  double? _intervalDistance;
  List<double> _targetDistances = [];
  int _currentTargetIndex = 0;
  bool _showBrakeDialog = false;
  bool _waitingForBrakeOn = false;
  bool _waitingForBrakeOff = false;
  double? _brakeOnDistance;
  double? _brakeOffDistance;
  // New variables for multiple sets
  List<List<double>> _allCofSets = [];
  List<List<double>> _allDistSets = [];
  List<List<String>> _allTimeSets = [];
  int _currentSet = 0;
  double _totalDistanceCovered = 0.0;
  bool _isNewSetStarted = false;
  bool _hasPreviousData = false;

  final GlobalKey _chartKey = GlobalKey();
  final GlobalKey _pdfChartKey = GlobalKey(); // <-- NEW
  @override
  void initState() {
    super.initState();
    _loadTrackConfiguration();
    _startTimers();
    _fetchDataFromServer1();
    _graphData.add(FlSpot(0, 0)); // _initializeDistanceTargets();
  }

  void _startTimers() {
    if (_timer1 == null || !_timer1!.isActive) {
      _timer1 = Timer.periodic(Duration(milliseconds: 10000), (timer) {
        _fetchDataFromServer1();
      });
    }
  }

  void _initializeDistanceTargets() {
    try {
      if (widget.textBoxEntries.length > 8 &&
          widget.textBoxEntries[8].isNotEmpty) {
        _targetLength = double.tryParse(widget.textBoxEntries[8]);
        if (_targetLength != null && _targetLength! > 0) {
          _intervalDistance = _targetLength! / 10;

          // Initialize brake ON distances (3m before measurement points)
          _targetDistances = List.generate(10, (index) {
            double measurementPoint = _intervalDistance! * (index + 1);
            return measurementPoint - 3.0; // Brake ON 3m before measurement
          });

          // print('🎯 Brake ON at distances: $_targetDistances');
          // print('📏 Measurement (Brake OFF) at: ${_targetDistances.map((d) => d + 3.0).toList()}');

          // Reset multiple sets tracking
          _allCofSets.clear();
          _allDistSets.clear();
          _allTimeSets.clear();
          _allCofSets.add([]);
          _allDistSets.add([]);
          _allTimeSets.add([]);
          _currentSet = 0;
          _totalDistanceCovered = 0.0;
          _isNewSetStarted = false;
          _waitingForBrakeOn = false;
          _waitingForBrakeOff = false;
          _showBrakeDialog = false;
        }
      }
    } catch (e) {
      // print('Error initializing distance targets: $e');
    }
  }

  Future<void> _loadTrackConfiguration() async {
    try {
      final config = await dbHelper.getTrackConfiguration();
      setState(() {
        _trackConfig = config;
      });
    } catch (e) {
      // print('Error loading track configuration: $e');
    }
  }

  Future<void> checkAndRequestPermission() async {
    if (await Permission.manageExternalStorage.request().isGranted) {
      // You have permission, proceed with the operation
    } else {
      // Permission is denied, show an appropriate message
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Permission to manage external storage is required.'),
      ));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer1?.cancel();
    _channel?.sink.close();

    // Ensure no setState calls happen after dispose
    _showBrakeDialog = false;
    _waitingForBrakeOn = false;
    _waitingForBrakeOff = false;
    super.dispose();
  }

  Future<void> _fetchDataFromServer1() async {
    try {
      final response = await http.get(Uri.parse('http://192.168.4.1/data'));
      if (response.statusCode == 200) {
        final responseBody = response.body.replaceAll(RegExp(r'[{}"]'), '');
        List<String> values = responseBody.split(',');
        double voltage = _parseToDouble(values[9]);
        _batterypercent = (((voltage - 2.1) / 0.9) * 100).round().clamp(0, 100);
        setState(() {
          _batterypercent = _batterypercent;
        });
        _buildBatteryStatus();
      }
    } catch (e) {
      // print('Error fetching data: $e');
    }
  }

  void _checkDistanceTargets(double currentDistance) {
    if (_targetDistances.isEmpty ||
        _currentTargetIndex >= _targetDistances.length) {
      return;
    }

    double brakeOnTarget = _targetDistances[_currentTargetIndex];
    double brakeOffTarget = brakeOnTarget + 3.0; // Measurement point
    double tolerance = 0.1;

    // Check for brake ON — only prompt once per target
    if (!_waitingForBrakeOn &&
        !_waitingForBrakeOff &&
        !_showBrakeDialog &&
        _brakeStatus == 'OFF' &&
        currentDistance >= (brakeOnTarget)) {
      _showBrakeOnDialog();
    }

    // Check for brake OFF at measurement point — only prompt once
    if (_waitingForBrakeOff &&
        _brakeStatus == 'ON' &&
        _brakeOnDistance != null &&
        currentDistance >= (brakeOffTarget)) {
      _showBrakeOffDialog();
    }

    // Check if we need to start a new set
    while (currentDistance >= (_targetLength! * (_currentSet + 1))) {
      _showBrakeOffDialog();
      if (_waitingForBrakeOff) {
        _onBrakeReleased();
      }
      _startNewSet();
    }
  }

  void _startNewSet() {
    if (_waitingForBrakeOff) {
      _onBrakeReleased();
    }
    _currentSet++;
    _currentTargetIndex = 0;

    // Create new sets for data
    _allCofSets.add([]);
    _allDistSets.add([]);
    _allTimeSets.add([]);

    // Recalculate target distances for new set
    _targetDistances = List.generate(10, (index) {
      double baseDistance = _targetLength! * _currentSet;
      double measurementPoint = _intervalDistance! * (index + 1);
      return baseDistance + measurementPoint - 3.0;
      // double baseDistance = (_targetLength! * _currentSet) + (_intervalDistance! * (index + 1));
      // return baseDistance - 3.0;
    });

    // print('Started new set $_currentSet. Target distances: $_targetDistances');
    // Trigger first brake ON for the new set if we're already past the distance
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_distance >= _targetDistances.first) {
        _showBrakeOnDialog();
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Started measurement set ${_currentSet + 1}'),
        backgroundColor: Colors.blue,
      ),
    );
  }

  void _showBrakeOnDialog() {
    if (_showBrakeDialog) return;
    // Cooldown: don't re-prompt within 3 seconds of last dismiss
    if (_lastDialogDismissTime != null &&
        DateTime.now().difference(_lastDialogDismissTime!).inSeconds < 3)
      return;

    _showBrakeDialog = true;
    _waitingForBrakeOn = true;
    _brakeOnDistance = _distance;

    _triggerVibration();

    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('🚨 Brake Action Required'),
          content: Text('Please PRESS the BRAKE button on screen'),
          backgroundColor: Colors.yellow[100],
          actions: [
            TextButton(
              onPressed: () {
                if (mounted) {
                  _showBrakeDialog = false;
                  _lastDialogDismissTime = DateTime.now();
                  Navigator.of(context, rootNavigator: true).pop();
                }
              },
              child: Text('OK'),
            ),
          ],
        );
      },
    );
  }

  void _showBrakeOffDialog() {
    if (!_waitingForBrakeOff) return;
    if (_showBrakeDialog) return;
    // Cooldown: don't re-prompt within 3 seconds of last dismiss
    if (_lastDialogDismissTime != null &&
        DateTime.now().difference(_lastDialogDismissTime!).inSeconds < 3)
      return;

    _showBrakeDialog = true;
    // Keep _waitingForBrakeOff = true so re-prompting works

    _triggerVibration();

    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('🚨 Brake Action Required'),
          content: Text('Please RELEASE the BRAKE button on screen'),
          backgroundColor: Colors.yellow[100],
          actions: [
            TextButton(
              onPressed: () {
                if (mounted) {
                  _showBrakeDialog = false;
                  _lastDialogDismissTime = DateTime.now();
                  Navigator.of(context, rootNavigator: true).pop();
                }
              },
              child: Text('OK'),
            ),
          ],
        );
      },
    );
  }

  void _onBrakePressed() {
    // Close the dialog if it's open and mounted
    if (_showBrakeDialog && mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }

    if (mounted) {
      setState(() {
        _waitingForBrakeOn = false;
        _waitingForBrakeOff = true;
        _brakeOnDistance = _distance;
        _showBrakeDialog = false;
      });
    }

    // Show snackbar confirmation
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Brake ON at ${_brakeOnDistance?.toStringAsFixed(1) ?? 'unknown'} meters'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  void _onBrakeReleased() {
    // Close the dialog if it's open and mounted
    if (_showBrakeDialog && mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }

    if (mounted) {
      setState(() {
        _waitingForBrakeOn = false;
        _waitingForBrakeOff = false;
        _brakeOffDistance = _distance;
        _showBrakeDialog = false;
      });
    }

    // Move to next target
    _currentTargetIndex++;

    // Show snackbar confirmation
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Brake OFF at ${_brakeOffDistance?.toStringAsFixed(1) ?? 'unknown'} meters - Target ${_currentTargetIndex}/${_targetDistances.length} completed'),
          backgroundColor: Colors.blue,
        ),
      );
    }

    // Check if all targets are completed
    if (_currentTargetIndex >= _targetDistances.length) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('All distance targets completed!'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 3),
          ),
        );
      }
    }
  }

  void _triggerVibration() async {
    if (await Vibration.hasVibrator() ?? false) {
      Vibration.vibrate(duration: 1000);
    }
  }

  Future<void> _sendBrakeCommand(bool brakeOn) async {
    try {
      await http.post(
        Uri.parse('http://192.168.4.1/brake'),
        headers: {'Content-Type': 'application/json'},
        body: '{"status":"${brakeOn ? 'on' : 'off'}"}',
      );
    } catch (e) {
      // Handle error silently
    }
  }

  // Enhanced progress indicator to show actual measurement points
  Widget _buildProgressIndicator() {
    if (_targetDistances.isEmpty) return SizedBox();

    double progress = _currentTargetIndex / _targetDistances.length;
    int totalSets = _allCofSets.length;
    int completedSets = _currentSet;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Column(
        children: [
          // Current set progress
          LinearProgressIndicator(
            value: progress,
            backgroundColor: Colors.grey[300],
            minHeight: 30,
            valueColor: AlwaysStoppedAnimation<Color>(Colors.blue),
          ),
          SizedBox(height: 4),
          Text(
            'Set ${_currentSet + 1}: ${_currentTargetIndex}/10 targets (${(progress * 100).toStringAsFixed(0)}%)',
            style: TextStyle(fontSize: 18),
          ),
          Text(
            'Total Sets: $totalSets | Distance: ${_totalDistanceCovered.toStringAsFixed(1)}m',
            style: TextStyle(fontSize: 18, color: Colors.deepPurple),
          ),

          if (_currentTargetIndex < _targetDistances.length)
            Column(
              children: [
                Text(
                  'Brake ON at: ${_targetDistances[_currentTargetIndex].toStringAsFixed(1)} meters',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.normal,
                      color: Colors.brown),
                ),
                Text(
                  'Brake OFF at: ${(_targetDistances[_currentTargetIndex] + 3.0).toStringAsFixed(1)} meters',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.normal,
                      color: Colors.blueGrey),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _fetchDataFromServer() async {
    //print(count);
    try {
      final response = await http.get(Uri.parse('http://192.168.4.1/data'));
      if (response.statusCode == 200) {
        final responseBody = response.body.replaceAll(RegExp(r'[{}"]'), '');
        List<String> values = responseBody.split(',');
        double parsedValue = _parseToDouble(values[0]);

        if (parsedValue < 0) {
          parsedValue = 0;
        }
        //double totaldistance = _parseToDouble(values[1]);

        time = DateFormat('HH:mm:ss').format(DateTime.now());

        double currentDistance = ((_parseToDouble(values[1]) / 1000));
        String distanced = currentDistance.toStringAsFixed(2);
        _latestRawDistance = _parseToDouble(values[1]);
        _checkDistanceTargets(currentDistance);

        // Only accumulate graph/COF data when brake is ON
        if (parsedValue >= 0.01 && _brakeStatus == 'ON') {
          if (prevdistance == 0) {
            prevdistance = _parseToDouble(values[1]);
          }
          // USE ACTUAL DISTANCE DIRECTLY FOR X-AXIS
          // Check if we already have a point at this distance (with tolerance)
          double tolerance = 0.1;
          int existingIndex = _graphData.indexWhere(
              (spot) => (spot.x - currentDistance).abs() < tolerance);

          if (existingIndex >= 0) {
            // Update existing point
            _graphData[existingIndex] = FlSpot(currentDistance, parsedValue);
          } else {
            // Add new point at actual distance
            _graphData.add(FlSpot(currentDistance, parsedValue));

            // Sort graph data by distance to maintain proper line connection
            _graphData.sort((a, b) => a.x.compareTo(b.x));
          }

          cofValues.add(parsedValue);
        }

        if (_targetDistances.isNotEmpty &&
            _currentTargetIndex < _targetDistances.length) {
          double brakeOnTarget = _targetDistances[_currentTargetIndex];
          double brakeOffTarget = brakeOnTarget + 3.0;

          if (_brakeStatus == 'ON' &&
              _waitingForBrakeOn &&
              currentDistance >= (brakeOnTarget)) {
            if (mounted) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _onBrakePressed();
              });
            }
          } else if (_brakeStatus == 'OFF' &&
              _waitingForBrakeOff &&
              currentDistance >= (brakeOffTarget)) {
            if (mounted) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _onBrakeReleased();
              });
            }
          }
        }

        // Save to Database and CSV
        await dbHelper.saveValues(_parseToDouble(values[0]), currentCof,
            distanceMoved, _brakeStatus, _brakeCount, date, time);

        if (mounted) {
          setState(() {
            // COF displayed only when brake is ON
            _cof = _brakeStatus == 'ON' ? parsedValue : 0.0;
            _distance = _parseToDouble(distanced);
          });
        }
      }
    } catch (e) {
      e;
    }
  }

  Future<void> _savecof() async {
    List<String> entries = widget.textBoxEntries;
    _validateAndAlignData();
    // ✅ Always transfer current data before saving
    await _transferCurrentDataToSets();

    if (entries.length < 18 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'The test results will not be saved. Enter the RDS parameters before start the test to save the test results.')));
      return;
    }

    try {
      // Fix date parsing
      DateTime parsedDate;
      try {
        List<String> dateParts = entries[0].split('-');
        if (dateParts.length == 3) {
          int day = int.parse(dateParts[0]);
          int month = int.parse(dateParts[1]);
          int year = int.parse(dateParts[2]);
          parsedDate = DateTime(year, month, day);
        } else {
          parsedDate = DateTime.now();
        }
      } catch (e) {
        parsedDate = DateTime.now();
      }

      String formattedDate = DateFormat('dd-MM-yyyy').format(parsedDate);
      entries[0] = formattedDate;

      // ✅ FIX: Transfer current test data to _allCofSets if not already there
      if (_allCofSets.isEmpty || _allCofSets.last.isEmpty) {
        // If we haven't added the current test data yet, add it now
        if (Cofs.isNotEmpty) {
          if (_allCofSets.isEmpty) {
            _allCofSets.add([]);
            _allDistSets.add([]);
            _allTimeSets.add([]);
          }
          _allCofSets[_currentSet] = List<double>.from(Cofs);
          _allDistSets[_currentSet] = List<double>.from(dists);
          _allTimeSets[_currentSet] = List<String>.from(times);
        }
      }

      // Calculate total distance covered
      _totalDistanceCovered = dists.isNotEmpty ? dists.last : 0.0;

      // print('📊 Saving ${_allCofSets.length} set(s) of data');
      // print('📈 Current set has ${Cofs.length} COF values');
      // print('📏 Total distance: $_totalDistanceCovered');

      // Save each set separately
      int savedSets = 0;
      for (int setIndex = 0; setIndex < _allCofSets.length; setIndex++) {
        if (_allCofSets[setIndex].isNotEmpty) {
          // print('💾 Saving set ${setIndex + 1}: ${_allCofSets[setIndex].length} values');

          await dbHelper.saveValues1(
            _allCofSets[setIndex],
            _allDistSets[setIndex],
            _brakeCount.toDouble(),
            entries,
            _allTimeSets[setIndex],
            setIndex + 1,
            _totalDistanceCovered,
          );
          savedSets++;
        }
      }

      if (savedSets > 0 && mounted) {
        // ScaffoldMessenger.of(context).showSnackBar(
        //   SnackBar(
        //     content: Text('✅ Saved $savedSets measurement set(s) successfully!'),
        //     backgroundColor: Colors.green,
        //   ),
        // );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('⚠️ No data to save. Please run a test first.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      // print('❌ Error in _savecof: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving to database: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

// ✅ NEW: Helper method to transfer current test data to sets
  Future<void> _transferCurrentDataToSets() async {
    if (Cofs.isEmpty) {
      // print('⚠️ No COF data to transfer');
      return;
    }

    // Initialize sets if empty
    if (_allCofSets.isEmpty) {
      _allCofSets.add([]);
      _allDistSets.add([]);
      _allTimeSets.add([]);
    }

    // If current set is empty, fill it with collected data
    if (_allCofSets[_currentSet].isEmpty) {
      _allCofSets[_currentSet] = List<double>.from(Cofs);
      _allDistSets[_currentSet] = List<double>.from(dists);
      _allTimeSets[_currentSet] = List<String>.from(times);

      // print('✅ Transferred ${Cofs.length} COF values to set ${_currentSet + 1}');
    }
  }

// Helper function to safely parse doubles, defaulting to 0 if parsing fails
  double _parseToDouble(String value) {
    try {
      return double.parse(value);
    } catch (_) {
      return 0.0;
    }
  }

  void _validateAndAlignData() {
    // Ensure all arrays have the same length
    int minLength = min(Cofs.length, dists.length);

    if (Cofs.length != minLength) {
      Cofs = Cofs.sublist(0, minLength);
    }

    if (dists.length != minLength) {
      dists = dists.sublist(0, minLength);
    }

    if (_previousCofs.length > minLength) {
      _previousCofs = _previousCofs.sublist(0, minLength);
    }

    // print('✅ Data aligned: $minLength points');
    // print('📊 COF values: $Cofs');
    // print('📏 Distances: $dists');
    // print('📈 Previous COF: $_previousCofs');
  }

  Future<void> _loadPreviousTestData() async {
    try {
      if (widget.textBoxEntries.length >= 18) {
        // Create a map of all current test parameters with proper trimming
        Map<String, dynamic> currentTestParams = {
          'division': widget.textBoxEntries[2].trim(),
          'section': widget.textBoxEntries[3].trim(),
          'curve_number': widget.textBoxEntries[5].trim(),
          'up_down_line': widget.textBoxEntries[13].trim(),
          'sl_dl': widget.textBoxEntries[14].trim(),
          'degree_radius': widget.textBoxEntries[6].trim(),
          'curve_type': widget.textBoxEntries[11].trim(),
          'chainage': widget.textBoxEntries[7].trim(),
          'lh_rh': widget.textBoxEntries[12].trim(),
          'length': widget.textBoxEntries[8].trim(),
          'starting_pole': widget.textBoxEntries[9].trim(),
          'end_pole': widget.textBoxEntries[10].trim(),
          'railtype': widget.textBoxEntries[15].trim(),
        };

        // Check if all required parameters are present and not empty
        bool allParamsPresent = currentTestParams.values.every(
            (value) => value != null && value.toString().trim().isNotEmpty);

        if (allParamsPresent) {
          //print('🔍 Searching for previous test with params: $currentTestParams');

          final previousData =
              await dbHelper.getPreviousIdenticalTest(currentTestParams);

          // Handle type conversion safely
          List<double> previousCofs = [];
          List<double> previousDists = [];

          if (previousData['previousCofs'] != null) {
            if (previousData['previousCofs'] is List<double>) {
              previousCofs = previousData['previousCofs'] as List<double>;
            } else if (previousData['previousCofs'] is List) {
              previousCofs = (previousData['previousCofs'] as List)
                  .map((e) {
                    if (e is double) return e;
                    if (e is int) return e.toDouble();
                    return double.tryParse(e.toString()) ?? 0.0;
                  })
                  .toList()
                  .cast<double>();
            }
          }

          if (previousData['previousDists'] != null) {
            if (previousData['previousDists'] is List<double>) {
              previousDists = previousData['previousDists'] as List<double>;
            } else if (previousData['previousDists'] is List) {
              previousDists = (previousData['previousDists'] as List)
                  .map((e) {
                    if (e is double) return e;
                    if (e is int) return e.toDouble();
                    return double.tryParse(e.toString()) ?? 0.0;
                  })
                  .toList()
                  .cast<double>();
            }
          }

          setState(() {
            _previousCofs = previousCofs;
            _prevdists = previousDists;
            _hasPreviousData = previousData['exists'] ?? false;
          });

          if (_hasPreviousData) {
            if (previousCofs.isNotEmpty) {
              //print('✅ Found identical previous test with all parameters matching');
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Previous test data loaded for comparison'),
                  backgroundColor: Colors.green,
                ),
              );
            } else {
              //print('⚠️ Found test record but no COF data available');
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content:
                      Text('Previous test found but no COF data available'),
                  backgroundColor: Colors.orange,
                ),
              );
            }
          } else {
            //print('❌ No identical previous test found');
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content:
                    Text('No previous test found with identical parameters'),
                backgroundColor: Colors.blue,
              ),
            );
          }
        } else {
          //print('⚠️ Some parameters are missing or empty');
          currentTestParams.forEach((key, value) {
            if (value == null || value.toString().trim().isEmpty) {
              // print('   Missing: $key');
            }
          });

          setState(() {
            _previousCofs = [];
            _prevdists = [];
            _hasPreviousData = false;
          });
        }
      } else {
        setState(() {
          _previousCofs = [];
          _prevdists = [];
          _hasPreviousData = false;
        });
      }
    } catch (e) {
      //print('❌ Error loading previous test data: $e');
      setState(() {
        _previousCofs = [];
        _prevdists = [];
        _hasPreviousData = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error loading previous test data: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<Uint8List?> _captureChartImage() async {
    try {
      final boundary =
          _chartKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (e) {
      return null;
    }
  }

  Future<Uint8List?> _captureImage(LineChartData chartData) async {
    try {
      final boundary = _chartKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?; // If using existing key, but customize
      if (boundary == null) return null;
      ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (e) {
      print('Error capturing chart: $e');
      return null;
    }
  }

  Future<void> downloadCurrentTestPdf() async {
    try {
      await checkAndRequestPermission();
      _prepareDataForPdf();
      await downloadTribometerExcelReport();
      final directory = '/storage/emulated/0/Download/RDSO';
      final currentDate = DateTime.now();
      final formattedDateTime =
          DateFormat('ddMMyyyy_HHmmss').format(currentDate);
      final formattedDateForDisplay =
          DateFormat('dd-MM-yyyy').format(currentDate);

      final testId = await dbHelper.getLastInsertedId();
      final testIdFormatted = testId.toString().padLeft(4, '0');
      double averageCof =
          Cofs.isNotEmpty ? Cofs.reduce((a, b) => a + b) / Cofs.length : 0.00;
      String finalResult = averageCof <= 0.25 ? "PASS" : "FAIL";
      // Create PDF document
      final pdf = pw.Document();
      // Load logo images
      final ByteData headerLogoData =
          await rootBundle.load('assets/machfox_logo.png');
      final Uint8List headerLogoBytes = headerLogoData.buffer.asUint8List();

      final ByteData footerLogoData =
          await rootBundle.load('assets/footer_logo.png');
      final Uint8List footerLogoBytes = footerLogoData.buffer.asUint8List();

      final chartBytes = await _captureChartImage();

      // Enhanced Header with Logo
      pw.Widget _buildHeader(pw.Context context) {
        return pw.Container(
          margin: pw.EdgeInsets.only(bottom: 10),
          child: pw.Column(
            children: [
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.SizedBox(width: 10),
                  // Company info in the center
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Container(
                          width: 120,
                          height: 80,
                          child: pw.Image(
                            pw.MemoryImage(headerLogoBytes),
                            fit: pw.BoxFit.contain,
                          ),
                        ),
                        pw.Text(
                          'MachFox Group of Companies',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 7),
                          textAlign: pw.TextAlign.end,
                        ),
                        pw.Text(
                          'An ISO 9001:2015, ISO 14001:2015, ISO 45001:2018 Certified',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 7),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }

      // Enhanced Footer with Logo
      pw.Widget _buildFooter(pw.Context context) {
        return pw.Container(
          margin: pw.EdgeInsets.only(top: 10),
          child: pw.Column(
            children: [
              pw.SizedBox(height: 8),
              // Footer logo centered
              pw.Center(
                child: pw.Container(
                  height: 110,
                  child: pw.Image(
                    pw.MemoryImage(footerLogoBytes),
                    fit: pw.BoxFit.contain,
                  ),
                ),
              ),
              pw.SizedBox(height: 5),
            ],
          ),
        );
      }

      final graphWidget = await _buildPdfGraph();
      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.only(top: 20, bottom: 5, right: 50, left: 50),
          header: _buildHeader,
          footer: _buildFooter,
          build: (pw.Context context) => [
            pw.Center(
              // Wrap with Center widget
              child: pw.Column(
                mainAxisAlignment: pw.MainAxisAlignment.center,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Text(
                    // _trackConfig['company_name'] ?? 'Machfox Hydraulics and Lubrication Systems Private Limited',
                    "India's First Company To Provide IoT & AI-Enabled Systems in Railways",
                    style: pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue800,
                      decoration: pw.TextDecoration.underline, // Add underline
                      decorationColor:
                          PdfColors.blue800, // Optional: set underline color
                      decorationThickness:
                          2.0, // Optional: set underline thickness
                    ),
                    textAlign: pw.TextAlign.center,
                  ),
                  // pw.Divider(thickness: 1, color: PdfColors.blue900),
                  pw.SizedBox(height: 10),
                  pw.Text(
                    // _trackConfig['company_name'] ?? 'Machfox Hydraulics and Lubrication Systems Private Limited',
                    'Machfox Hydraulics and Lubrication Systems Private Limited',
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue800,
                    ),
                    textAlign: pw.TextAlign.center,
                  ),
                  pw.SizedBox(height: 5),
                  pw.Text(
                    // _trackConfig['company_address'] ?? '4th phase, 307/308, 5th Main Rd, Ganapathy Nagar, Phase 3, Peenya, Bengaluru, Karnataka 560058',
                    '4th phase, 307/308, 5th Main Rd, Ganapathy Nagar, Phase 3, Peenya, Bengaluru, Karnataka 560058',
                    style: pw.TextStyle(fontSize: 10),
                    textAlign: pw.TextAlign.center,
                  ),
                ],
              ),
            ),
            pw.Divider(thickness: 1, color: PdfColors.blue900),
            pw.SizedBox(height: 10),
            pw.Column(
              children: [
                pw.Center(
                  child: pw.Text(
                    "Rail Dynamic Friction Coefficient Report",
                    style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.blue900),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.SizedBox(height: 10),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text("Report No: TRB-$testId-$formattedDateTime",
                        style: pw.TextStyle(
                            fontSize: 9, fontWeight: pw.FontWeight.normal)),
                    //style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                    pw.Text("Date: $formattedDateForDisplay",
                        style: pw.TextStyle(
                            fontSize: 9, fontWeight: pw.FontWeight.normal)),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 20),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  "Equipment Details",
                  style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue800),
                ),
                pw.SizedBox(height: 5),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Tribometer Model:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(_trackConfig['tribometer_model'] ?? '',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Tribometer Serial:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(_trackConfig['tribometer_serial'] ?? '',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Tribometer Calibration Date:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(_trackConfig['calibration_date'] ?? '',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Tribometer Calibration Valid Date:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(
                            _trackConfig['calibration_valid_date'] ?? '',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Track Lubricator Serial Number:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(
                            widget.textBoxEntries.length > 4
                                ? widget.textBoxEntries[4]
                                : 'N/A',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.SizedBox(height: 10),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  "Railway & Track Details",
                  style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue800),
                ),
                pw.SizedBox(height: 5),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Railways LOA Number:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(_trackConfig['loa_number'] ?? '',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Railway:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(_trackConfig['railway'] ?? 'N/A',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Division:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(
                            widget.textBoxEntries.length > 2
                                ? widget.textBoxEntries[2]
                                : 'N/A',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Section:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(
                            widget.textBoxEntries.length > 3
                                ? widget.textBoxEntries[3]
                                : 'N/A',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Curve Number:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(
                            widget.textBoxEntries.length > 5
                                ? widget.textBoxEntries[5]
                                : 'N/A',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Curve Type",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(
                            widget.textBoxEntries.length > 11
                                ? widget.textBoxEntries[11]
                                : 'N/A',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Up/Down Line:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(
                            widget.textBoxEntries.length > 13
                                ? widget.textBoxEntries[13]
                                : 'N/A',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Degree/Radius:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(
                            widget.textBoxEntries.length > 6
                                ? widget.textBoxEntries[6]
                                : 'N/A',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("SL/DL:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(
                            widget.textBoxEntries.length > 14
                                ? widget.textBoxEntries[14]
                                : 'N/A',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("RH/LH",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(
                            widget.textBoxEntries.length > 12
                                ? widget.textBoxEntries[12]
                                : 'N/A',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("From Pole:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(
                            widget.textBoxEntries.length > 9
                                ? widget.textBoxEntries[9]
                                : 'N/A',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("To Pole:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(
                            widget.textBoxEntries.length > 10
                                ? widget.textBoxEntries[10]
                                : 'N/A',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Chainage:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text(
                            widget.textBoxEntries.length > 7
                                ? widget.textBoxEntries[7]
                                : 'N/A',
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.Row(
                  children: [
                    pw.Expanded(
                        child: pw.Text("Length:",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                    pw.Expanded(
                        child: pw.Text("${widget.textBoxEntries[8] ?? '350'} m",
                            style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.normal))),
                  ],
                ),
                pw.SizedBox(height: 10),
              ],
            ),
            pw.Text(
              'CoEfficient of Friction Record',
              style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.blue800),
            ),
            // pw.Text("Date: $formattedDateForDisplay", style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.normal)),
            pw.SizedBox(height: 10),
            // _buildPdfCofData(formattedDateForDisplay),
            Cofs.isEmpty
                ? pw.Padding(
                    padding: pw.EdgeInsets.only(bottom: 10),
                    child: pw.Text(
                      "No COF data available",
                      style:
                          pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
                    ),
                  )
                : pw.Table.fromTextArray(
                    context: context,
                    headers: <String>[
                      'Sr No',
                      'Distance (m)',
                      'Current COF',
                      'Previous COF',
                      'Differential'
                    ],
                    data: List<List<String>>.generate(
                      max(Cofs.length, Cofs.length),
                      (i) {
                        if (i < Cofs.length && i < dists.length) {
                          double differential = _previousCofs.isNotEmpty &&
                                  i < _previousCofs.length
                              ? _previousCofs[i] - Cofs[i]
                              : 0.00;
                          return [
                            (i + 1).toString(),
                            dists[i].toStringAsFixed(2),
                            Cofs[i].toStringAsFixed(2),
                            (_previousCofs.isNotEmpty &&
                                        i < _previousCofs.length
                                    ? _previousCofs[i]
                                    : 0.00)
                                .toStringAsFixed(2),
                            // formattedDateForDisplay,
                            differential.toStringAsFixed(2),
                          ];
                        } else {
                          return <String>['', '', '', '', '', ''];
                        }
                      },
                    ),
                    headerStyle: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold, fontSize: 10),
                    cellStyle: pw.TextStyle(fontSize: 10),
                    cellAlignment: pw.Alignment.center,
                    border: pw.TableBorder.all(),
                  ),
            pw.SizedBox(height: 20),
            // _buildPdfGraph(),
            graphWidget,
            pw.SizedBox(height: 20),
            pw.Text(
              'TEST RESULTS',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 20),
            pw.Table(
              border: pw.TableBorder.all(),
              columnWidths: {
                0: pw.FlexColumnWidth(0.5),
                1: pw.FlexColumnWidth(0.5),
              },
              children: [
                pw.TableRow(
                  children: [
                    pw.Container(
                      padding: pw.EdgeInsets.all(6),
                      child: pw.Text('RDSO MAX LIMIT',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                    ),
                    pw.Container(
                      padding: pw.EdgeInsets.all(6),
                      child: pw.Text('0.25'),
                    ),
                  ],
                ),
                pw.TableRow(
                  children: [
                    pw.Container(
                      padding: pw.EdgeInsets.all(6),
                      child: pw.Text('TEST RESULT',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                    ),
                    pw.Container(
                      padding: pw.EdgeInsets.all(6),
                      child: pw.Text(averageCof.toStringAsFixed(2)),
                    ),
                  ],
                ),
                pw.TableRow(
                  children: [
                    pw.Container(
                      padding: pw.EdgeInsets.all(6),
                      child: pw.Text('FINAL RESULT',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                    ),
                    pw.Container(
                      padding: pw.EdgeInsets.all(6),
                      child: pw.Text(finalResult,
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            color: finalResult == "PASS"
                                ? PdfColors.green
                                : PdfColors.red,
                          )),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 20),
            pw.Text(
              'Operator Name: ${widget.textBoxEntries.length > 16 ? widget.textBoxEntries[16] : ''}',
              style: pw.TextStyle(fontSize: 10),
            ),
            pw.Text(
              'Place: ${widget.textBoxEntries.length > 17 ? widget.textBoxEntries[17] : ''}',
              style: pw.TextStyle(fontSize: 10),
            ),
            pw.SizedBox(height: 20),
            pw.Center(
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text(
                    '*This report is automatically generated by the system and does not require a signature or stamp*',
                    style: pw.TextStyle(fontSize: 8, color: PdfColors.grey),
                    textAlign: pw.TextAlign.center,
                  ),
                  pw.SizedBox(height: 5),
                  pw.Text(
                    '*End of Report*',
                    style: pw.TextStyle(fontSize: 8, color: PdfColors.grey),
                    textAlign: pw.TextAlign.center,
                  ),
                ],
              ),
            ),

            // pw.Text(
            //
            //   '*This report is automatically generated by the system and does not require a signature or stamp*',
            //   style: pw.TextStyle( fontSize: 8, color: PdfColors.grey),
            //     textAlign: pw.TextAlign.center,
            // ),
            // pw.Text(
            //   '*End of Report*',
            //   style: pw.TextStyle(fontSize: 8, color: PdfColors.grey),
            //   textAlign: pw.TextAlign.center,
            // ),
          ],
        ),
      );

      // Save PDF file
      final pdfFilePath =
          '$directory/MachFox-Tribometer_Report_${testIdFormatted}_$formattedDateTime.pdf';
      final pdfFile = File(pdfFilePath);
      await pdfFile.writeAsBytes(await pdf.save());

      // Generate Excel report as well
      // await downloadTribometerExcelReport();
      //
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF and Excel reports saved successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving PDF: $e')),
        );
      }
    }
  }

  pw.Widget _buildPdfCofData(String formattedDate) {
    _prepareDataForPdf();

    if (Cofs.isEmpty) {
      return pw.Padding(
        padding: pw.EdgeInsets.only(bottom: 10),
        child: pw.Text(
          "No COF data available",
          style: pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
        ),
      );
    }
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // pw.Text(
        //   "COEFFICIENT OF FRICTION RECORD",
        //   style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.blue800),
        // ),
        // pw.SizedBox(height: 5),
        // pw.Text("Date: $formattedDate"),
        pw.SizedBox(height: 5),

        // COF Table with Previous Values and Differentials
        pw.Table(
          border: pw.TableBorder.all(),
          columnWidths: {
            0: pw.FlexColumnWidth(0.1),
            1: pw.FlexColumnWidth(0.25),
            2: pw.FlexColumnWidth(0.15),
            3: pw.FlexColumnWidth(0.3),
            4: pw.FlexColumnWidth(0.2),
          },
          children: [
            pw.TableRow(
              children: [
                pw.Container(
                    padding: pw.EdgeInsets.all(6),
                    child: pw.Text('Sr.No',
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 10),
                        textAlign: pw.TextAlign.center)),
                pw.Container(
                    padding: pw.EdgeInsets.all(6),
                    child: pw.Text('Distance (m)',
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 10),
                        textAlign: pw.TextAlign.center)),
                pw.Container(
                    padding: pw.EdgeInsets.all(6),
                    child: pw.Text('Value',
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 10),
                        textAlign: pw.TextAlign.center)),
                pw.Container(
                    padding: pw.EdgeInsets.all(6),
                    child: pw.Text('Previous Value',
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 10),
                        textAlign: pw.TextAlign.center)),
                pw.Container(
                    padding: pw.EdgeInsets.all(6),
                    child: pw.Text('Differential',
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 10),
                        textAlign: pw.TextAlign.center)),
              ],
            ),
            ...List.generate(Cofs.length, (index) {
              // Safe differential calculation
              double previousValue = 0.0;
              if (_previousCofs.isNotEmpty && index < _previousCofs.length) {
                previousValue = _previousCofs[index];
              }

              double currentValue = Cofs[index];
              double differential = previousValue - Cofs[index];

              return pw.TableRow(
                children: [
                  pw.Container(
                      padding: pw.EdgeInsets.all(6),
                      child: pw.Text('${index + 1}',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.normal, fontSize: 9),
                          textAlign: pw.TextAlign.center)),
                  pw.Container(
                      padding: pw.EdgeInsets.all(6),
                      child: pw.Text(dists[index].toStringAsFixed(2),
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.normal, fontSize: 9),
                          textAlign: pw.TextAlign.center)),
                  pw.Container(
                      padding: pw.EdgeInsets.all(6),
                      child: pw.Text(currentValue.toStringAsFixed(2),
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.normal, fontSize: 9),
                          textAlign: pw.TextAlign.center)),
                  pw.Container(
                      padding: pw.EdgeInsets.all(6),
                      child: pw.Text(previousValue.toStringAsFixed(2),
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.normal, fontSize: 9),
                          textAlign: pw.TextAlign.center)),
                  pw.Container(
                    padding: pw.EdgeInsets.all(6),
                    child: pw.Text(differential.toStringAsFixed(2),
                        style: pw.TextStyle(
                          fontSize: 9,
                          color: differential > 0
                              ? PdfColors.red
                              : (differential < 0
                                  ? PdfColors.green
                                  : PdfColors.black),
                        ),
                        textAlign: pw.TextAlign.center),
                  ),
                ],
              );
            }),
          ],
        ),
        pw.SizedBox(height: 10),
      ],
    );
  }

  // Add this method to validate and align data before generating PDF
  void _prepareDataForPdf() {
    // Ensure all arrays have the same length
    int minLength = min(Cofs.length, dists.length);

    if (Cofs.length > minLength) {
      Cofs = Cofs.sublist(0, minLength);
    }

    if (dists.length > minLength) {
      dists = dists.sublist(0, minLength);
    }

    if (_previousCofs.length > minLength) {
      _previousCofs = _previousCofs.sublist(0, minLength);
    }

    //print('📊 PDF Data Prepared:');
    // print('   Points: $minLength');
    // print('   Distances: $dists');
    // print('   Current COF: $Cofs');
    // print('   Previous COF: $_previousCofs');
  }

  Widget _buildPdfOnlyChart() {
    if (Cofs.isEmpty) {
      return const Center(child: Text('No COF data'));
    }

    // --- Prepare spots (start at 0,0) ---
    final List<FlSpot> currentSpots = [const FlSpot(0, 0)];
    final List<FlSpot> previousSpots = [const FlSpot(0, 0)];
    final List<FlSpot> diffSpots = [const FlSpot(0, 0)];

    for (int i = 0; i < Cofs.length; i++) {
      final double x = dists[i];
      final double currentY = Cofs[i];
      final double prevY = _previousCofs.isNotEmpty && i < _previousCofs.length
          ? _previousCofs[i]
          : 0.0;
      final double diffY = prevY - currentY;

      currentSpots.add(FlSpot(x, currentY));
      previousSpots.add(FlSpot(x, prevY));
      diffSpots.add(FlSpot(x, diffY));
    }

    // --- Find min/max for Y-axis ---
    double maxCurrent =
        currentSpots.map((s) => s.y).reduce((a, b) => a > b ? a : b);
    double minCurrent =
        currentSpots.map((s) => s.y).reduce((a, b) => a < b ? a : b);
    double maxPrev =
        previousSpots.map((s) => s.y).reduce((a, b) => a > b ? a : b);
    double minPrev =
        previousSpots.map((s) => s.y).reduce((a, b) => a < b ? a : b);
    double maxDiffAbs =
        diffSpots.map((s) => s.y.abs()).reduce((a, b) => a > b ? a : b);

    double dataMax =
        [maxCurrent, maxPrev, maxDiffAbs].reduce((a, b) => a > b ? a : b);
    double dataMin =
        [minCurrent, minPrev, -maxDiffAbs].reduce((a, b) => a < b ? a : b);

    double padding = (dataMax - dataMin) * 0.1 + 0.005;
    double yMax = dataMax + padding;
    double yMin = dataMin - padding;

    double yRange = yMax - yMin;
    if (yRange < 0.05) {
      yMax = yMin + 0.05;
      yRange = 0.05;
    }

    double maxX = dists.reduce((a, b) => a > b ? a : b);

    return RepaintBoundary(
      key: _pdfChartKey,
      child: Container(
        color: Colors.white,
        width: 500,
        height: 280,
        child: LineChart(
          LineChartData(
            gridData: const FlGridData(show: true),
            titlesData: FlTitlesData(
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 40,
                  interval: yRange / 5,
                  getTitlesWidget: (value, meta) {
                    return Text(
                      value.toStringAsFixed(2),
                      style: const TextStyle(fontSize: 12),
                    );
                  },
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 30,
                  interval: maxX / 10,
                  getTitlesWidget: (value, meta) {
                    return Text(
                      value.toInt().toString(),
                      style: const TextStyle(fontSize: 12),
                    );
                  },
                ),
              ),
              topTitles:
                  const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles:
                  const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            ),
            borderData: FlBorderData(show: true),
            minX: 0,
            maxX: maxX,
            minY: yMin,
            maxY: yMax,
            lineBarsData: [
              // Current COF (blue)
              LineChartBarData(
                spots: currentSpots,
                isCurved: true,
                barWidth: 2,
                color: Colors.blue,
                dotData: const FlDotData(show: true),
              ),
              // Previous COF (green)
              LineChartBarData(
                spots: previousSpots,
                isCurved: true,
                barWidth: 2,
                color: Colors.green,
                dotData: const FlDotData(show: true),
              ),
              // Differential (red)
              LineChartBarData(
                spots: diffSpots,
                isCurved: true,
                barWidth: 2,
                color: Colors.red,
                dotData: const FlDotData(show: true),
              ),
            ],
            lineTouchData: const LineTouchData(enabled: false),
          ),
        ),
      ),
    );
  }

  Future<Uint8List?> _capturePdfChart() async {
    try {
      // Trigger build of the hidden chart
      final chartWidget = _buildPdfOnlyChart();
      final completer = Completer<void>();

      // Use Overlay to render off-screen
      final overlay = OverlayEntry(
        builder: (_) => Material(
          child: Container(
            color: Colors.white,
            child: chartWidget,
          ),
        ),
      );

      // Insert into overlay
      Overlay.of(context).insert(overlay);
      await Future.delayed(
          const Duration(milliseconds: 100)); // wait for layout

      final boundary = _pdfChartKey.currentContext!.findRenderObject()
          as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);

      overlay.remove();
      return byteData?.buffer.asUint8List();
    } catch (e) {
      debugPrint('Chart capture failed: $e');
      return null;
    }
  }

  Future<pw.Widget> _buildPdfGraph() async {
    _prepareDataForPdf();
    Uint8List _fallbackImageBytes = Uint8List.fromList([
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
      0x00,
      0x00,
      0x00,
      0x0D,
      0x49,
      0x48,
      0x44,
      0x52,
      0x00,
      0x00,
      0x00,
      0x01,
      0x00,
      0x00,
      0x00,
      0x01,
      0x08,
      0x06,
      0x00,
      0x00,
      0x00,
      0x1F,
      0x15,
      0xC4,
      0x89,
      0x00,
      0x00,
      0x00,
      0x0A,
      0x49,
      0x44,
      0x41,
      0x54,
      0x78,
      0x9C,
      0x63,
      0x00,
      0x01,
      0x00,
      0x00,
      0x05,
      0x00,
      0x01,
      0x0D,
      0x0A,
      0x2D,
      0xB4,
      0x00,
      0x00,
      0x00,
      0x00,
      0x49,
      0x45,
      0x4E,
      0x44,
      0xAE,
      0x42,
      0x60,
      0x82
    ]);
    final Uint8List? capturedBytes = await _capturePdfChart();
    final Uint8List imageBytes = capturedBytes ?? _fallbackImageBytes;

    if (Cofs.isEmpty || dists.isEmpty) {
      return pw.Container(
        height: 200,
        child: pw.Center(
          child: pw.Text(
            "No COF data available for graph\nRun test to collect measurements",
            style: pw.TextStyle(fontSize: 12, color: PdfColors.grey600),
            textAlign: pw.TextAlign.center,
          ),
        ),
      );
    }

    return pw.Container(
        margin: pw.EdgeInsets.only(top: 10),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300, width: 1),
          borderRadius: pw.BorderRadius.circular(5),
        ),
        padding: pw.EdgeInsets.all(10),
        child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                "COEFFICIENT OF FRICTION ANALYSIS GRAPH",
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.blue800,
                ),
              ),
              pw.SizedBox(height: 8),

              // Main Graph Container
              pw.Image(
                pw.MemoryImage(imageBytes),
                width: 450,
                height: 280,
                fit: pw.BoxFit.fill,
              ),
              pw.SizedBox(height: 8),
              _buildGraphLegend(),
            ]));
  }

  // pw.Widget _buildGraphLegend() {
  //   return pw.Row(
  //     mainAxisAlignment: pw.MainAxisAlignment.center,
  //     children: [
  //       _legendItem(PdfColors.blue, "Current COF"),
  //       pw.SizedBox(width: 20),
  //       _legendItem(PdfColors.green, "Previous COF"),
  //       pw.SizedBox(width: 20),
  //       _legendItem(PdfColors.red, "Differential"),
  //     ],
  //   );
  // }
  //
  // pw.Widget _legendItem(PdfColor color, String text) {
  //   return pw.Row(
  //     children: [
  //       pw.Container(width: 16, height: 3, color: color),
  //       pw.SizedBox(width: 6),
  //       pw.Text(text, style: const pw.TextStyle(fontSize: 9)),
  //     ],
  //   );
  // }

  pw.Widget _buildCompleteGraph() {
    if (Cofs.isEmpty || dists.isEmpty) {
      return pw.Center(child: pw.Text("No data available"));
    }

    // Calculate ranges - use actual data
    double maxDistance = dists.reduce((a, b) => a > b ? a : b);
    double maxCof =
        Cofs.isNotEmpty ? Cofs.reduce((a, b) => a > b ? a : b) : 0.0;
    double maxPrevCof = _previousCofs.isNotEmpty
        ? _previousCofs.reduce((a, b) => a > b ? a : b)
        : 0.0;

    // Calculate differentials
    List<double> differentials = [];
    for (int i = 0; i < Cofs.length; i++) {
      double prevValue = _previousCofs.isNotEmpty && i < _previousCofs.length
          ? _previousCofs[i]
          : 0.0;
      differentials.add(prevValue - Cofs[i]);
    }

    double maxDiff = differentials.isNotEmpty
        ? differentials.map((d) => d.abs()).reduce((a, b) => a > b ? a : b)
        : 0.0;

    // Determine Y-axis range - use fixed range for COF values since they're small
    double yAxisMax =
        0.05; // Fixed maximum for better visibility of small COF values
    double yAxisMin = -0.02; // Allow some space for differentials
    double yAxisRange = yAxisMax - yAxisMin;

    return pw.Container(
      height: 250,
      child: pw.Row(
        children: [
          // Y-axis labels
          pw.Container(
            width: 30,
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(yAxisMax.toStringAsFixed(2),
                    style: pw.TextStyle(fontSize: 8)),
                pw.Text("0.03", style: pw.TextStyle(fontSize: 8)),
                pw.Text("0.02", style: pw.TextStyle(fontSize: 8)),
                pw.Text("0.01", style: pw.TextStyle(fontSize: 8)),
                pw.Text("0.00", style: pw.TextStyle(fontSize: 8)),
              ],
            ),
          ),

          // Graph area
          pw.Expanded(
            child: pw.Container(
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400),
              ),
              child: _drawMainGraph(
                  yAxisMin, yAxisMax, yAxisRange, maxDistance, differentials),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _drawMainGraph(double yAxisMin, double yAxisMax, double yAxisRange,
      double maxDistance, List<double> differentials) {
    return pw.Container(
      width: 500,
      height: 250,
      child: pw.Stack(
        children: [
          // Grid background
          _drawGrid(),

          // Zero line (X-axis)
          pw.Positioned(
            top: 250 - ((0 - yAxisMin) / yAxisRange) * 250,
            left: 0,
            right: 0,
            child: pw.Container(height: 1, color: PdfColors.black),
          ),

          // Current COF line (Blue)
          _drawDataLine(dists, Cofs, maxDistance, yAxisMin, yAxisRange,
              PdfColors.blue400, 2),

          // Previous COF line (Green) - if available
          if (_previousCofs.isNotEmpty && _previousCofs.length >= Cofs.length)
            _drawDataLine(dists, _previousCofs, maxDistance, yAxisMin,
                yAxisRange, PdfColors.green400, 2),

          // Differential line (Red)
          _drawDifferentialLine(dists, differentials, maxDistance, yAxisMin,
              yAxisRange, PdfColors.red400, 2),

          // X-axis labels
          _drawXAxisLabels(maxDistance),

          // Data points
          _drawDataPoints(dists, Cofs, maxDistance, yAxisMin, yAxisRange,
              PdfColors.blue400),

          // Previous data points
          if (_previousCofs.isNotEmpty)
            _drawDataPoints(dists, _previousCofs, maxDistance, yAxisMin,
                yAxisRange, PdfColors.green400),
        ],
      ),
    );
  }

  pw.Widget _drawGrid() {
    return pw.Stack(
      children: [
        // Horizontal grid lines
        ...List.generate(6, (i) {
          double yPos = 250 * i / 5;
          return pw.Positioned(
            left: 0,
            top: yPos,
            right: 0,
            child: pw.Container(height: 0.5, color: PdfColors.grey300),
          );
        }),
        // Vertical grid lines
        ...List.generate(6, (i) {
          double xPos = 500 * i / 5;
          return pw.Positioned(
            left: xPos,
            top: 0,
            bottom: 0,
            child: pw.Container(width: 0.5, color: PdfColors.grey300),
          );
        }),
      ],
    );
  }

  pw.Widget _drawDataLine(
      List<double> distances,
      List<double> values,
      double maxDistance,
      double yMin,
      double yRange,
      PdfColor color,
      double width) {
    if (distances.isEmpty || values.isEmpty) return pw.Container();

    List<pw.Widget> segments = [];

    for (int i = 0; i < distances.length - 1; i++) {
      if (i >= values.length - 1) continue;

      double x1 = (distances[i] / maxDistance) * 500;
      double y1 = 250 - ((values[i] - yMin) / yRange) * 250;
      double x2 = (distances[i + 1] / maxDistance) * 500;
      double y2 = 250 - ((values[i + 1] - yMin) / yRange) * 250;

      // Only draw if we have valid points
      if (x1.isFinite && y1.isFinite && x2.isFinite && y2.isFinite) {
        segments.add(_drawLineSegment(x1, y1, x2, y2, color, width));
      }
    }

    return pw.Stack(children: segments);
  }

  pw.Widget _drawDifferentialLine(
      List<double> distances,
      List<double> differentials,
      double maxDistance,
      double yMin,
      double yRange,
      PdfColor color,
      double width) {
    if (distances.isEmpty || differentials.isEmpty) return pw.Container();

    List<pw.Widget> segments = [];
    double zeroY = 250 - ((0 - yMin) / yRange) * 250;

    for (int i = 0; i < distances.length; i++) {
      if (i >= differentials.length) continue;

      double x = (distances[i] / maxDistance) * 500;
      double diffY = zeroY - (differentials[i] / yRange) * 250;

      // Draw from zero line to differential value
      segments.add(_drawLineSegment(x, zeroY, x, diffY, color, 1));

      // Draw differential point
      segments.add(pw.Positioned(
        left: x - 2,
        top: diffY - 2,
        child: pw.Container(
          width: 4,
          height: 4,
          decoration: pw.BoxDecoration(
            color: color,
            shape: pw.BoxShape.circle,
          ),
        ),
      ));
    }

    return pw.Stack(children: segments);
  }

  pw.Widget _drawDataPoints(List<double> distances, List<double> values,
      double maxDistance, double yMin, double yRange, PdfColor color) {
    List<pw.Widget> points = [];

    for (int i = 0; i < distances.length; i++) {
      if (i >= values.length) continue;

      double x = (distances[i] / maxDistance) * 500;
      double y = 250 - ((values[i] - yMin) / yRange) * 250;

      points.add(pw.Positioned(
        left: x - 3,
        top: y - 3,
        child: pw.Container(
          width: 6,
          height: 6,
          decoration: pw.BoxDecoration(
            color: color,
            shape: pw.BoxShape.circle,
          ),
        ),
      ));
    }

    return pw.Stack(children: points);
  }

  pw.Widget _drawXAxisLabels(double maxDistance) {
    List<pw.Widget> labels = [];
    int numberOfLabels = 6;

    for (int i = 0; i < numberOfLabels; i++) {
      double distance = (maxDistance * i / (numberOfLabels - 1));
      double xPos = (500 * i / (numberOfLabels - 1)) - 10; // Center the label

      labels.add(pw.Positioned(
        left: xPos,
        top: 235,
        child: pw.Container(
          width: 20,
          child: pw.Text(
            distance.toStringAsFixed(0),
            style: pw.TextStyle(fontSize: 8),
            textAlign: pw.TextAlign.center,
          ),
        ),
      ));
    }

    return pw.Stack(children: labels);
  }

  pw.Widget _drawLineSegment(double x1, double y1, double x2, double y2,
      PdfColor color, double width) {
    double dx = x2 - x1;
    double dy = y2 - y1;
    double angle = atan2(dy, dx);
    double length = sqrt(dx * dx + dy * dy);

    // Don't draw lines that are too short (might be drawing artifacts)
    if (length < 0.5) {
      return pw.Container();
    }

    return pw.Positioned(
      left: x1,
      top: y1,
      child: pw.Transform.rotate(
        angle: angle,
        child: pw.Container(
          width: length,
          height: width,
          color: color,
        ),
      ),
    );
  }

  pw.Widget _buildGraphLegend() {
    return pw.Container(
      padding: pw.EdgeInsets.all(5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
        children: [
          _buildLegendItem(PdfColors.blue400, "Current COF"),
          _buildLegendItem(PdfColors.green400, "Previous COF"),
          _buildLegendItem(PdfColors.red400, "Differential"),
        ],
      ),
    );
  }

  pw.Widget _buildLegendItem(PdfColor color, String text) {
    return pw.Row(
      children: [
        pw.Container(
          width: 12,
          height: 3,
          color: color,
          margin: pw.EdgeInsets.only(right: 5),
        ),
        pw.Text(text, style: pw.TextStyle(fontSize: 8)),
      ],
    );
  }

// Excel Report Generation
  Future<void> downloadTribometerExcelReport() async {
    try {
      await checkAndRequestPermission();

      final directory = '/storage/emulated/0/Download/RDSO';
      final dir = Directory(directory);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      final currentDate = DateTime.now();
      final formattedDateTime =
          DateFormat('ddMMyyyy_HHmmss').format(currentDate);
      final formattedDateForDisplay =
          DateFormat('dd-MM-yyyy').format(currentDate);
      final formattedTime = DateFormat('HH:mm:ss').format(currentDate);

      final testId = await dbHelper.getLastInsertedId();
      final testIdFormatted = testId.toString().padLeft(4, '0');

      // Create Excel workbook
      final excel = Excel.createExcel();

      // Create main report sheet
      final Sheet reportSheet = excel['Sheet1'];

      // Define border style
      final border = excel1.Border(
          borderColorHex: "#000000", borderStyle: excel1.BorderStyle.Thin);

      // Define base cell style with borders
      final baseStyleWithBorders = CellStyle(
        topBorder: border,
        bottomBorder: border,
        leftBorder: border,
        rightBorder: border,
      );

      // Define styles with borders
      final companyHeaderStyle = baseStyleWithBorders.copyWith(
        boldVal: true,
        fontSizeVal: 14,
        horizontalAlignVal: HorizontalAlign.Center,
        verticalAlignVal: VerticalAlign.Center,
        topBorderVal: border,
        bottomBorderVal: border,
        leftBorderVal: border,
        rightBorderVal: border,
      );

      final companyAddressStyle = baseStyleWithBorders.copyWith(
        fontSizeVal: 10,
        horizontalAlignVal: HorizontalAlign.Center,
        verticalAlignVal: VerticalAlign.Center,
        topBorderVal: border,
        bottomBorderVal: border,
        leftBorderVal: border,
        rightBorderVal: border,
      );

      final sectionHeaderStyle = baseStyleWithBorders.copyWith(
        boldVal: true,
        fontSizeVal: 10,
        horizontalAlignVal: HorizontalAlign.Left,
        verticalAlignVal: VerticalAlign.Center,
      );

      final dataHeaderStyle = baseStyleWithBorders.copyWith(
        boldVal: true,
        fontSizeVal: 10,
        horizontalAlignVal: HorizontalAlign.Center,
        verticalAlignVal: VerticalAlign.Center,
      );

      final dataStyle = baseStyleWithBorders.copyWith(
        fontSizeVal: 10,
        horizontalAlignVal: HorizontalAlign.Center,
        verticalAlignVal: VerticalAlign.Center,
      );

      // Helper function to set cell value and style with borders
      void setCell(int row, int col, String value, [CellStyle? style]) {
        if (col < 0 || col > 5) {
          // Ensure column is within 0-5 range (A-F)
          // print('⚠️ Column index $col out of bounds for row $row');
          return;
        }
        try {
          final cellIndex =
              CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row);
          reportSheet.cell(cellIndex).value = value;
          reportSheet.cell(cellIndex).cellStyle = style ?? baseStyleWithBorders;
        } catch (e) {
          // print('❌ Error setting cell at row $row, col $col: $e');
        }
      }

      // Helper function to safely get text box entry with bounds checking
      String getTextBoxEntry(int index, [String defaultValue = '']) {
        if (widget.textBoxEntries.length > index) {
          return widget.textBoxEntries[index].isEmpty
              ? defaultValue
              : widget.textBoxEntries[index];
        }
        return defaultValue;
      }

      // Helper function to safely get track config with fallback
      String getTrackConfig(String key, [String defaultValue = '']) {
        return _trackConfig[key]?.toString() ?? defaultValue;
      }

      // Helper function to merge cells and apply proper borders
      void mergeAndStyle(int startRow, int startCol, int endRow, int endCol,
          String value, CellStyle style) {
        try {
          // Ensure column indices are within bounds
          startCol = startCol.clamp(0, 5);
          endCol = endCol.clamp(0, 5);

          reportSheet.merge(
              CellIndex.indexByColumnRow(
                  columnIndex: startCol, rowIndex: startRow),
              CellIndex.indexByColumnRow(
                  columnIndex: endCol, rowIndex: endRow));

          // Set value and style to the top-left cell
          setCell(startRow, startCol, value, style);

          // Apply borders to all individual cells in the merged range
          for (int r = startRow; r <= endRow; r++) {
            for (int c = startCol; c <= endCol; c++) {
              final cellIndex =
                  CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r);
              reportSheet.cell(cellIndex).cellStyle =
                  baseStyleWithBorders.copyWith(
                boldVal: true,
                fontSizeVal: 10,
                horizontalAlignVal: HorizontalAlign.Center,
                verticalAlignVal: VerticalAlign.Center,
              );
            }
          }
        } catch (e) {
          // print('❌ Error merging cells: $e');
        }
      }

      // Set column widths by setting width on individual cells
      void setColumnWidths() {
        // We'll set widths by making the first row cells have specific widths
        // This is a workaround since direct column width setting isn't available
        final columnWidthConfig = [
          {"col": 0, "width": 25}, // Column A - Labels
          {"col": 1, "width": 25}, // Column B - Values
          {"col": 2, "width": 5}, // Column C - Spacer
          {"col": 3, "width": 20}, // Column D - Labels
          {"col": 4, "width": 25}, // Column E - Values
          {"col": 5, "width": 5}, // Column F - Spacer
        ];

        // Create a hidden first row to set column widths
        for (var config in columnWidthConfig) {
          int col = config["col"]!;
          double width = config["width"]!.toDouble();

          // Set a cell with spaces to influence column width
          String spacing =
              ' ' * (width ~/ 2).toInt(); // Approximate width using spaces
          setCell(
              0, col, spacing, baseStyleWithBorders.copyWith(fontSizeVal: 10));
        }
      }

      // Set column widths first
      setColumnWidths();
      int currentRow = 1;
      // Row 1: Company Information (merged A1-F1)
      mergeAndStyle(
          1,
          0,
          1,
          5,
          'Machfox Hydraulics and Lubrication Systems Private Limited',
          companyHeaderStyle);

      // Row 2: Company Address (merged A2-F2)
      mergeAndStyle(
          2,
          0,
          2,
          5,
          '4th phase, 307/308, 5th Main Rd, Ganapathy Nagar, Phase 3, Peenya, Bengaluru, Karnataka 560058',
          companyAddressStyle);

      // Row 3: Empty row with borders (merged A3-F3)
      mergeAndStyle(3, 0, 3, 5, '', baseStyleWithBorders);

      // Row 4: Date and Time
      setCell(4, 0, "Date", sectionHeaderStyle);
      setCell(4, 1, formattedDateForDisplay, dataStyle);
      setCell(4, 2, "", baseStyleWithBorders);
      setCell(4, 3, "Time", sectionHeaderStyle);
      setCell(4, 4, formattedTime, dataStyle);
      setCell(4, 5, "", baseStyleWithBorders);

      // Continue with the rest of your existing code...
      // Equipment Configuration - Row 5
      setCell(5, 0, "Railways LOA Num", sectionHeaderStyle);
      setCell(5, 1, _trackConfig['loa_number'] ?? '', dataStyle);
      setCell(5, 2, "", baseStyleWithBorders);
      setCell(5, 3, "Location", sectionHeaderStyle);
      setCell(
          5,
          4,
          widget.textBoxEntries.length > 17 ? widget.textBoxEntries[17] : '',
          dataStyle);
      setCell(5, 5, "", baseStyleWithBorders);

      // Row 6
      setCell(6, 0, "Track Lubricator Serial Number", sectionHeaderStyle);
      setCell(
          6,
          1,
          widget.textBoxEntries.length > 4 ? widget.textBoxEntries[4] : '',
          dataStyle);
      setCell(6, 2, "", baseStyleWithBorders);
      setCell(6, 3, "Railway", sectionHeaderStyle);
      setCell(6, 4, _trackConfig['railway'] ?? '', dataStyle);
      setCell(6, 5, "", baseStyleWithBorders);

      // Row 7
      setCell(7, 0, "Tribometer Model", sectionHeaderStyle);
      setCell(7, 1, _trackConfig['tribometer_model'] ?? '', dataStyle);
      setCell(7, 2, "", baseStyleWithBorders);
      setCell(7, 3, "Division", sectionHeaderStyle);
      setCell(
          7,
          4,
          widget.textBoxEntries.length > 2 ? widget.textBoxEntries[2] : '',
          dataStyle);
      setCell(7, 5, "", baseStyleWithBorders);

      // Row 8
      setCell(8, 0, "Tribometer Serial Number", sectionHeaderStyle);
      setCell(8, 1, _trackConfig['tribometer_serial'] ?? '', dataStyle);
      setCell(8, 2, "", baseStyleWithBorders);
      setCell(8, 3, "Section", sectionHeaderStyle);
      setCell(
          8,
          4,
          widget.textBoxEntries.length > 3 ? widget.textBoxEntries[3] : '',
          dataStyle);
      setCell(8, 5, "", baseStyleWithBorders);

      // Row 9
      setCell(9, 0, "Tribometer Calibration Valid Date", sectionHeaderStyle);
      setCell(9, 1, _trackConfig['calibration_valid_date'] ?? '', dataStyle);
      setCell(9, 2, "", baseStyleWithBorders);
      setCell(9, 3, "Tribometer Calibration date", sectionHeaderStyle);
      setCell(9, 4, _trackConfig['calibration_date'] ?? '', dataStyle);
      setCell(9, 5, "", baseStyleWithBorders);

      // // Row 10: Empty row with borders
      // for (int col = 0; col <= 5; col++) {
      //   setCell(10, col, "", baseStyleWithBorders);
      // }

      // Track Configuration - Row 11
      setCell(10, 0, "Curve Number", sectionHeaderStyle);
      setCell(
          10,
          1,
          widget.textBoxEntries.length > 5 ? widget.textBoxEntries[5] : '',
          dataStyle);
      setCell(10, 2, "", baseStyleWithBorders);
      setCell(10, 3, "Up/Down Line", sectionHeaderStyle);
      setCell(
          10,
          4,
          widget.textBoxEntries.length > 13 ? widget.textBoxEntries[13] : '',
          dataStyle);
      setCell(10, 5, "", baseStyleWithBorders);

      // Row 12
      setCell(11, 0, "SL/DL", sectionHeaderStyle);
      setCell(
          11,
          1,
          widget.textBoxEntries.length > 14 ? widget.textBoxEntries[14] : '',
          dataStyle);
      setCell(11, 2, "", baseStyleWithBorders);
      setCell(11, 3, "Degree/ Radius", sectionHeaderStyle);
      setCell(
          11,
          4,
          widget.textBoxEntries.length > 6 ? widget.textBoxEntries[6] : '',
          dataStyle);
      setCell(11, 5, "", baseStyleWithBorders);

      // Row 13
      setCell(12, 0, "Curve Type", sectionHeaderStyle);
      setCell(
          12,
          1,
          widget.textBoxEntries.length > 11 ? widget.textBoxEntries[11] : '',
          dataStyle);
      setCell(12, 2, "", baseStyleWithBorders);
      setCell(12, 3, "Chainage", sectionHeaderStyle);
      setCell(
          12,
          4,
          widget.textBoxEntries.length > 7 ? widget.textBoxEntries[7] : '',
          dataStyle);
      setCell(12, 5, "", baseStyleWithBorders);

      // Row 14
      setCell(13, 0, "RH / LH", sectionHeaderStyle);
      setCell(
          13,
          1,
          widget.textBoxEntries.length > 12 ? widget.textBoxEntries[12] : '',
          dataStyle);
      setCell(13, 2, "", baseStyleWithBorders);
      setCell(13, 3, "Length (m)", sectionHeaderStyle);
      setCell(
          13,
          4,
          widget.textBoxEntries.length > 8 ? widget.textBoxEntries[8] : '350',
          dataStyle);
      setCell(13, 5, "", baseStyleWithBorders);

      // Row 15
      setCell(14, 0, "Starting Pole Number", sectionHeaderStyle);
      setCell(
          14,
          1,
          widget.textBoxEntries.length > 9 ? widget.textBoxEntries[9] : '',
          dataStyle);
      setCell(14, 2, "", baseStyleWithBorders);
      setCell(14, 3, "Last Pole Number", sectionHeaderStyle);
      setCell(
          14,
          4,
          widget.textBoxEntries.length > 10 ? widget.textBoxEntries[10] : '',
          dataStyle);
      setCell(14, 5, "", baseStyleWithBorders);

      // Empty rows with borders - Rows 16-17
      for (int row = 15; row <= 16; row++) {
        for (int col = 0; col <= 5; col++) {
          setCell(row, col, "", baseStyleWithBorders);
        }
      }

      // COF Record Header - Row 18 (merged A18-F18)
      mergeAndStyle(
          18, 0, 18, 5, "Co-efficient of Friction Record", dataHeaderStyle);

      // Applicable Upto 1 KM Curve - Row 19 (merged A19-F19)
      mergeAndStyle(
          19, 0, 19, 5, "Applicable Upto 1 KM Curve", dataHeaderStyle);

      // Headers for COF data - Row 20
      final headers = [
        "Sr.no",
        "Distance From Applicator in Meter",
        "Value",
        "Previous Value at Same Point",
        "Date",
        "Differential"
      ];
      for (int i = 0; i < headers.length; i++) {
        setCell(20, i, headers[i], dataHeaderStyle);
      }

      // Fill COF data for 1 KM - Rows 21-30
      for (int i = 0; i < 10; i++) {
        int row = 21 + i;

        if (i < Cofs.length && i < dists.length) {
          double differential =
              _previousCofs.isNotEmpty && i < _previousCofs.length
                  ? _previousCofs[i] - Cofs[i]
                  : 0.00;

          setCell(row, 0, (i + 1).toString(), dataStyle);
          setCell(row, 1, dists[i].toStringAsFixed(2), dataStyle);
          setCell(row, 2, Cofs[i].toStringAsFixed(2), dataStyle);
          setCell(
              row,
              3,
              (_previousCofs.isNotEmpty && i < _previousCofs.length
                      ? _previousCofs[i]
                      : 0.00)
                  .toStringAsFixed(2),
              dataStyle);
          setCell(row, 4, formattedDateForDisplay, dataStyle);
          setCell(row, 5, differential.toStringAsFixed(2), dataStyle);
        } else {
          // Fill empty cells with borders for consistent formatting
          for (int col = 0; col <= 5; col++) {
            setCell(row, col, "", baseStyleWithBorders);
          }
        }
      }

      // Applicable Upto 2 KM Curve - Row 31 (merged A31-F31)
      int start2km = 31;
      mergeAndStyle(start2km, 0, start2km, 5, "Applicable Upto 2 KM Curve",
          dataHeaderStyle);

      // Fill COF data for 2 KM - Rows 32-41
      for (int i = 10; i < 20; i++) {
        int row = start2km + 1 + (i - 10);

        if (i < Cofs.length && i < dists.length) {
          double differential =
              _previousCofs.isNotEmpty && i < _previousCofs.length
                  ? _previousCofs[i] - Cofs[i]
                  : 0.00;

          setCell(row, 0, (i + 1).toString(), dataStyle);
          setCell(row, 1, dists[i].toStringAsFixed(2), dataStyle);
          setCell(row, 2, Cofs[i].toStringAsFixed(2), dataStyle);
          setCell(
              row,
              3,
              (_previousCofs.isNotEmpty && i < _previousCofs.length
                      ? _previousCofs[i]
                      : 0.00)
                  .toStringAsFixed(2),
              dataStyle);
          setCell(row, 4, formattedDateForDisplay, dataStyle);
          setCell(row, 5, differential.toStringAsFixed(2), dataStyle);
        } else {
          // Fill empty cells with borders for consistent formatting
          for (int col = 0; col <= 5; col++) {
            setCell(row, col, "", baseStyleWithBorders);
          }
        }
      }

      // Empty rows before results - Rows 42-43
      for (int row = 42; row <= 43; row++) {
        for (int col = 0; col <= 5; col++) {
          setCell(row, col, "", baseStyleWithBorders);
        }
      }

      // Results section - Row 44
      int resultsRow = 44;
      setCell(resultsRow, 0, "RESULT", sectionHeaderStyle);
      setCell(resultsRow, 1, "", baseStyleWithBorders);
      setCell(resultsRow, 2, "", baseStyleWithBorders);
      setCell(resultsRow, 3, "", baseStyleWithBorders);
      setCell(resultsRow, 4, "", baseStyleWithBorders);
      setCell(resultsRow, 5, "", baseStyleWithBorders);

      // Results headers - Row 45
      setCell(resultsRow + 1, 0, "", baseStyleWithBorders);
      setCell(resultsRow + 1, 1, "", baseStyleWithBorders);
      setCell(resultsRow + 1, 2, "RDSO MAX LIMIT", dataHeaderStyle);
      setCell(resultsRow + 1, 3, "TEST RESULT", dataHeaderStyle);
      setCell(resultsRow + 1, 4, "FINAL RESULT", dataHeaderStyle);
      setCell(resultsRow + 1, 5, "", baseStyleWithBorders);

      // Results values - Row 46
      double averageCof =
          Cofs.isNotEmpty ? Cofs.reduce((a, b) => a + b) / Cofs.length : 0.0;
      String finalResult = averageCof <= 0.25 ? "PASS" : "FAIL";

      setCell(resultsRow + 2, 0, "", baseStyleWithBorders);
      setCell(resultsRow + 2, 1, "", baseStyleWithBorders);
      setCell(resultsRow + 2, 2, "0.25", dataStyle);
      setCell(resultsRow + 2, 3, averageCof.toStringAsFixed(0), dataStyle);
      setCell(
          resultsRow + 2, 4, finalResult, dataStyle.copyWith(boldVal: true));
      setCell(resultsRow + 2, 5, "", baseStyleWithBorders);

      // Empty rows after results - Rows 47-48
      for (int row = 47; row <= 48; row++) {
        for (int col = 0; col <= 5; col++) {
          setCell(row, col, "", baseStyleWithBorders);
        }
      }

      // Report reference and operator info - Row 49
      int infoRow = 49;
      setCell(infoRow, 0, "Report Reference Number", sectionHeaderStyle);
      setCell(infoRow, 1, "", baseStyleWithBorders);

      // Generate report reference number
      String railwayCode =
          _trackConfig['railway'] != null && _trackConfig['railway']!.isNotEmpty
              ? _trackConfig['railway']!.length >= 3
                  ? _trackConfig['railway']!.substring(0, 3).toUpperCase()
                  : 'ECR'
              : 'ECR';
      String divisionCode = widget.textBoxEntries.length > 2 &&
              widget.textBoxEntries[2].isNotEmpty
          ? widget.textBoxEntries[2].length >= 3
              ? widget.textBoxEntries[2].substring(0, 3).toUpperCase()
              : 'DIV'
          : 'DIV';
      String sectionCode = widget.textBoxEntries.length > 3 &&
              widget.textBoxEntries[3].isNotEmpty
          ? widget.textBoxEntries[3].length >= 3
              ? widget.textBoxEntries[3].substring(0, 3).toUpperCase()
              : 'SEC'
          : 'SEC';
      String machineNumber = _trackConfig['tribometer_serial'] != null &&
              _trackConfig['tribometer_serial']!.isNotEmpty
          ? _trackConfig['tribometer_serial']!.substring(0, 3).toUpperCase()
          : 'TBM';
      String curveNumber = widget.textBoxEntries.length > 5 &&
              widget.textBoxEntries[5].isNotEmpty
          ? widget.textBoxEntries[5].padLeft(2, '0')
          : '01';

      String reportRef =
          "$railwayCode-$divisionCode-$sectionCode-$machineNumber-$curveNumber-${currentDate.day}-${currentDate.month}-${currentDate.year}";

      // Merge cells for report reference (C49-F49)
      mergeAndStyle(infoRow, 2, infoRow, 5, reportRef, dataHeaderStyle);

      // Operator info - Row 50
      setCell(infoRow + 1, 0, "Operator Name", sectionHeaderStyle);
      setCell(
          infoRow + 1,
          1,
          widget.textBoxEntries.length > 16 ? widget.textBoxEntries[16] : '',
          dataStyle);
      setCell(infoRow + 1, 2, "", baseStyleWithBorders);
      setCell(infoRow + 1, 3, "Date", sectionHeaderStyle);
      setCell(infoRow + 1, 4, formattedDateForDisplay, dataStyle);
      setCell(infoRow + 1, 5, "", baseStyleWithBorders);

      // Place info - Row 51
      setCell(infoRow + 2, 0, "Place", sectionHeaderStyle);
      setCell(
          infoRow + 2,
          1,
          widget.textBoxEntries.length > 17 ? widget.textBoxEntries[17] : '',
          dataStyle);
      for (int col = 2; col <= 5; col++) {
        setCell(infoRow + 2, col, "", baseStyleWithBorders);
      }

      // Empty rows before footer - Rows 52-53
      for (int row = 52; row <= 53; row++) {
        for (int col = 0; col <= 5; col++) {
          setCell(row, col, "", baseStyleWithBorders);
        }
      }

      // Footer - Row 54 (merged A54-F54)
      mergeAndStyle(
          54,
          0,
          54,
          5,
          "*This report is automatically generated by the system and does not require a signature or stamp*",
          dataHeaderStyle.copyWith(
              fontSizeVal: 7,
              horizontalAlignVal: HorizontalAlign.Center,
              topBorderVal: border,
              bottomBorderVal: border,
              leftBorderVal: border,
              rightBorderVal: border));

      // Footer end - Row 55 (merged A55-F55)
      mergeAndStyle(
          55,
          0,
          55,
          5,
          "*End of Report*",
          dataHeaderStyle.copyWith(
              fontSizeVal: 7,
              horizontalAlignVal: HorizontalAlign.Center,
              topBorderVal: border,
              bottomBorderVal: border,
              leftBorderVal: border,
              rightBorderVal: border));

      // Save Excel file
      final excelFilePath =
          '$directory/MachFox-Tribometer_Report_${testIdFormatted}_$formattedDateTime.xlsx';
      final excelBytes = excel.save();
      if (excelBytes != null) {
        File(excelFilePath)
          ..createSync(recursive: true)
          ..writeAsBytesSync(excelBytes);
      }

      // print('✅ Excel report saved successfully: $excelFilePath');
    } catch (e) {
      // print('❌ Error saving Excel report: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving Excel report: $e')),
        );
      }
    }
  }

  void _showMessageDialog1(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('RDS Test Parameters'),
          content: Text('Test results saved successfully'),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                // Handle "Cancel" action
                Navigator.of(context).pop(); // Close the dialog
              },
              child: Text('Ok'),
            ),
          ],
        );
      },
    );
  }

  void _showMessageDialog2(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Missing RDS Parameters'),
          content: Text(
              'No RDS Parameters found to save the data. Please enter the details before saving.'),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                // Handle "Cancel" action
                Navigator.of(context).pop(); // Close the dialog
              },
              child: Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                // Handle "Ok" action
                //Navigator.of(context).pop(); // Close the current dialog
                //_showFirstScreenDialog(context);
                Navigator.of(context).pop();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => FirstScreen(),
                  ),
                ); // Close the dialog
                // You can add logic to move to another screen or perform other actions here
                // For example, save the data or navigate to another screen
              },
              child: Text('Enter RDS...'),
            ),
          ],
        );
      },
    );
  }

  double _getMaxXAxisValue() {
    if (_graphData.isEmpty) {
      return _targetLength ?? 350.0; // Default to target length or 350m
    }

    double maxDistance = _graphData.map((spot) => spot.x).reduce(max);

    // If current distance exceeds target length, extend the axis
    if (_targetLength != null && maxDistance > _targetLength!) {
      // Round up to next multiple of (_targetLength! / 10) for clean intervals
      double interval = _targetLength! / 10;
      return (maxDistance / interval).ceil() * interval;
    }

    return _targetLength ?? maxDistance * 1.1; // Add 10% padding
  }

// Method to get X-axis intervals based on target length
  double _getXAxisInterval() {
    if (_targetLength == null || _targetLength! <= 0) {
      return 35.0; // Default interval for 350m
    }
    return _targetLength! / 10;
  }

  @override
  Widget build(BuildContext context) {
    double maxX = _getMaxXAxisValue();
    double xInterval = _getXAxisInterval();
    return Scaffold(
      backgroundColor: Colors.orangeAccent,
      appBar: AppBar(
        // leading:  IconButton(
        //   icon: Icon(
        //     MdiIcons.chevronLeft,
        //     size: 40.0,
        //     color: Colors.black,
        //   ),
        //   onPressed: () {
        //     // Navigate back to the previous screen
        //     Navigator.pop(context);
        //   },
        // ),
        title: Row(
          children: [
            Text('Real-time Data Monitoring'),
            Spacer(),

            // Display battery percentage in AppBar
            _buildBatteryStatus(),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(10.0),
        child: Column(
          children: [
            SizedBox(
              height: 650,
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: true,
                    drawHorizontalLine: true,
                    getDrawingHorizontalLine: (value) {
                      return FlLine(
                        color: Colors.grey.withOpacity(0.3),
                        strokeWidth: 1,
                      );
                    },
                    getDrawingVerticalLine: (value) {
                      return FlLine(
                        color: Colors.grey.withOpacity(0.3),
                        strokeWidth: 1,
                      );
                    },
                  ),
                  borderData: FlBorderData(show: true),
                  minY: 0.0,
                  maxY: 0.5,
                  minX: 0.0, // Always start from 0
                  maxX: maxX, // Dynamic max based on actual distance
                  lineBarsData: [
                    LineChartBarData(
                      spots: _graphData,
                      isCurved: false, // Straight lines between points
                      color: Colors.blue,
                      barWidth: 3,
                      isStrokeCapRound: true,
                      belowBarData: BarAreaData(show: false),
                      dotData: FlDotData(
                        show: false,
                        getDotPainter: (spot, percent, barData, index) {
                          return FlDotCirclePainter(
                            radius: 4,
                            color: Colors.blue,
                            strokeWidth: 2,
                            strokeColor: Colors.white,
                          );
                        },
                      ),
                    ),
                  ],
                  titlesData: FlTitlesData(
                    show: true,
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 40,
                        getTitlesWidget: (value, meta) {
                          // Show labels at interval points (0, interval, 2*interval, etc.)
                          double interval = xInterval;
                          bool isIntervalPoint = (value % interval) < 0.1;

                          if (isIntervalPoint && value >= 0) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Text(
                                '${value.toStringAsFixed(0)}m',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.black,
                                ),
                              ),
                            );
                          }
                          return SizedBox.shrink();
                        },
                        interval:
                            xInterval, // Dynamic interval based on target length
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 40,
                        getTitlesWidget: (value, meta) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8.0),
                            child: Text(
                              value.toStringAsFixed(2),
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.black,
                              ),
                            ),
                          );
                        },
                        interval: 0.1,
                      ),
                    ),
                    rightTitles: AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    topTitles: AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    enabled: true,
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipItems: (List<LineBarSpot> touchedSpots) {
                        return touchedSpots.map((spot) {
                          return LineTooltipItem(
                            'Distance: ${spot.x.toStringAsFixed(1)}m\nCOF: ${spot.y.toStringAsFixed(2)}',
                            const TextStyle(color: Colors.white),
                          );
                        }).toList();
                      },
                    ),
                  ),
                ),
              ),
            ),

            SizedBox(height: 10),
            _buildDataRow('COF', '$_cof μ'),
            _buildDataRow('Distance', '$_distance m'),
            _buildBrakeToggle(),
            _buildDataRow('Brake Count', '$_brakeCount'),
            _buildProgressIndicator(),
            SizedBox(height: 15), // Space between columns

            // Second Column: Start & Stop Buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Expanded(
                  child:
                      buildButton('Start', Colors.teal, Colors.white, () async {
                    setState(() {
                      _isTestRunning = true;
                      _graphData.clear(); // Clears the graph
                      _graphData.add(FlSpot(0, 0.0));
                      _brakeCount = 0;
                      _currentTargetIndex = 0;
                      _waitingForBrakeOn = false;
                      _waitingForBrakeOff = false;
                      _showBrakeDialog = false; // Reset brake count
                    });
                    dists.clear();
                    times.clear();
                    Cofs.clear();

                    _initializeDistanceTargets();

                    // Initialize target length from text box entry
                    if (widget.textBoxEntries.length > 8 &&
                        widget.textBoxEntries[8].isNotEmpty) {
                      _targetLength = double.tryParse(widget.textBoxEntries[8]);
                    }
                    try {
                      await _loadPreviousTestData();
                    } catch (e) {
                      // Continue even if previous data load fails
                    }
                    try {
                      await http.get(Uri.parse('http://192.168.4.1/start'));
                    } catch (e) {
                      // Continue even if start command fails
                    }
                    date = DateFormat('dd-MM-yyyy').format(DateTime.now());
                    time1 = DateFormat('HH:mm:ss').format(DateTime.now());

                    if (widget.textBoxEntries.length < 18) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(
                              'The test results will not be saved. Enter the RDS parameters before starting the test to save the results.')));
                    }

                    if (_timer == null || !_timer!.isActive) {
                      _timer =
                          Timer.periodic(Duration(milliseconds: 300), (timer) {
                        // timercounts++;
                        _fetchDataFromServer();
                      });
                    }
                  }, isCircular: true),
                ),

                SizedBox(width: 10), // Space between buttons
                Expanded(
                  child:
                      buildButton('Stop', Colors.red, Colors.white, () async {
                    try {
                      await http.get(Uri.parse('http://192.168.4.1/stop'));
                    } catch (e) {
                      // Continue even if stop command fails
                    }
                    if (_timer != null && _timer!.isActive) {
                      _timer!.cancel();
                      _timer = null;
                    }

                    setState(() {
                      _isTestRunning = false;
                      _brakeStatus = 'OFF';
                      _waitingForBrakeOn = false;
                      _waitingForBrakeOff = false;
                      _showBrakeDialog = false;
                    });

                    if (widget.textBoxEntries.length != 18) {
                      _showMessageDialog2(context);
                    } else {
                      // _savecof();
                      // await downloadCurrentTestPdf();
                      // _showMessageDialog1(context);
                    }
                  }, isCircular: true),
                ),

                SizedBox(width: 10),

                Expanded(
                  child: buildButton(
                      'Save & Download', Colors.blue, Colors.white, () async {
                    // Save data and proceed to clear entries and navigate to the first screen

                    _savecof();
                    await downloadCurrentTestPdf();
                    // _showMessageDialog1(context);
                  }, cornerRadius: 30.0),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrakeToggle() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Text(
            'Brake :',
            style: TextStyle(fontSize: 20.0, fontWeight: FontWeight.w500),
          ),
          // Brake toggle button

          Expanded(
            child: Align(
              alignment: Alignment.center,
              child: GestureDetector(
                onTap: () {
                  if (!_isTestRunning) {
                    showDialog(
                      context: context,
                      builder: (BuildContext ctx) {
                        return AlertDialog(
                          title: Text('Test Not Started'),
                          content: Text(
                              'Please press Start before using the brake.'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              child: Text('OK'),
                            ),
                          ],
                        );
                      },
                    );
                    return;
                  }
                  setState(() {
                    if (_brakeStatus == 'OFF') {
                      // Turn brake ON
                      _brakeStatus = 'ON';
                      _sendBrakeCommand(true);
                      if (prevdistance == 0) {
                        prevdistance = _latestRawDistance;
                      }
                      // Advance automated prompting if waiting for brake ON
                      if (_waitingForBrakeOn) {
                        _onBrakePressed();
                      }
                    } else {
                      // Turn brake OFF
                      _brakeStatus = 'OFF';
                      _sendBrakeCommand(false);
                      // Handle brake OFF transition (counting, COF averaging)
                      _brakeCount++;
                      if (prevdistance != 0) {
                        distanceMoved = _latestRawDistance - prevdistance;
                      }
                      dists.add(_distance);
                      times.add(time.isNotEmpty
                          ? time
                          : DateFormat('HH:mm:ss').format(DateTime.now()));
                      if (cofValues.isNotEmpty) {
                        currentCof = cofValues.reduce((a, b) => a + b) /
                            cofValues.length;
                        Cofs.add(currentCof);
                      }
                      cofValues.clear();
                      prevdistance = 0;
                      _cof = 0.00;
                      // Advance automated prompting if waiting for brake OFF
                      if (_waitingForBrakeOff) {
                        _onBrakeReleased();
                      }
                    }
                  });
                },
                child: Container(
                  width: 100,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _brakeStatus == 'ON' ? Colors.green : Colors.red,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  alignment: _brakeStatus == 'ON'
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  padding: EdgeInsets.symmetric(horizontal: 5),
                  child: Text(
                    _brakeStatus,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDataRow(String label, String value,
      {Color color = Colors.black}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$label :',
              style: TextStyle(fontSize: 20.0, fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 20.0, color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildButton(String text, Color backgroundColor, Color textColor,
      VoidCallback onPressed,
      {bool isCircular = false, double cornerRadius = 12.0}) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: backgroundColor,
        padding: isCircular
            ? EdgeInsets.all(30) // Adjust padding to control circle size
            : EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        textStyle: TextStyle(fontSize: 18),
        shape: isCircular
            ? CircleBorder()
            : RoundedRectangleBorder(
                // borderRadius: BorderRadius.circular(cornerRadius), // Apply corner radius for rectangular buttons
                ),
      ),
      onPressed: onPressed,
      child: Text(text, style: TextStyle(color: textColor)),
    );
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
                //border: Border.all(color: Colors.black, width: 1),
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
}
