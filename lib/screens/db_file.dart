import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import 'first_screen.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:open_file/open_file.dart';
import 'package:excel/excel.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;

  static Database? _database;
  static Database? _database1;
  static Database? _database3;

  DatabaseHelper._internal();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB();
    return _database!;
  }
  Future<Database> get database1 async {
    if (_database1 != null) return _database1!;
    _database1 = await _initDB1();
    return _database1!;
  }
  Future<Database> get database3 async {
    if (_database3 != null) return _database3!;
    _database3 = await _initDB3();
    return _database3!;
  }
  Future<void> checkAndRequestPermission() async {
    if (await Permission.manageExternalStorage.request().isGranted) return;
  }

  Future<String> get _localPath2 async {
    final directory = await getExternalStorageDirectory();
    final appDirectory = Directory('${directory?.path}');  // Use your app's package name
    if (!await appDirectory.exists()) {
      await appDirectory.create(recursive: true);  // Create directory if it doesn't exist
    }
    return appDirectory.path;
  }

  Future<String> getDatabasePath(String dbName) async {
    final directory = await _localPath2;
    return join(directory, dbName);
  }

  Future<String> get _localPath1 async {
    final path1 = '/storage/emulated/0/Android/data/com.example.cof/Reports';
    final directory1 = Directory(path1);
    if (!await directory1.exists()) {
      await directory1.create(recursive: true); // Create the directory if it doesn't exist
    }
    return path1;
  }
  Future<Database> _initDB() async {
    String path = await getDatabasePath('realtime_Parameters3.db');
    //String path1 = join(await getDatabasesPath(), 'railData.db');
    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''CREATE TABLE S3_values (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          cof REAL,
          avgcof REAL,
          distance REAL,
          brake_status TEXT,
          brake_count INTEGER,
          date TEXT,
          time TEXT
        )''');
      },
    );
  }

  Future<Database> _initDB1() async {
    String path = await getDatabasePath('rail_RDSO_0.db');
    return await openDatabase(
        path,
        version: 2, // Increment version
        onCreate: (db, version) async {
          await db.execute('''CREATE TABLE r0_values (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT,
        time TEXT,
        location TEXT,
        operator_name TEXT,
        division TEXT,
        section TEXT,
        track_lubricator_serial TEXT,
        curve_number TEXT,
        up_down_line TEXT,
        sl_dl TEXT,
        degree_radius TEXT,
        curve_type TEXT,
        chainage TEXT,
        lh_rh TEXT,
        length TEXT,
        starting_pole TEXT,
        end_pole TEXT,
        cof TEXT,
        brakecount REAL,
        distance TEXT,
        railtype TEXT,
        setnumber INTEGER,
        totaldistance REAL
      )''');
        },
        onUpgrade: (db, oldVersion, newVersion) {
          // Handle database upgrades if needed
          if (oldVersion < 2) {
            db.execute('DROP TABLE IF EXISTS r0_values');
          }
        }
    );
  }
  Future<Database> _initDB3() async {
    String path = await getDatabasePath('track_config.db');
    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''CREATE TABLE track_config (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        railway TEXT,
        loa_number TEXT,
        tribometer_model TEXT,
        tribometer_serial TEXT,
        calibration_valid_date TEXT,
        calibration_date TEXT,
        created_at TEXT
      )''');
      },
    );
  }
// Save configuration
  Future<void> saveTrackConfiguration(Map<String, String> config) async {
    final db = await database3;

    // First, check if configuration exists
    final existingConfig = await db.query('track_config');

    final data = {
      'railway': config['railway'] ?? '',
      'loa_number': config['loa_number'] ?? '',
      'tribometer_model': config['tribometer_model'] ?? '',
      'tribometer_serial': config['tribometer_serial'] ?? '',
      'calibration_valid_date': config['calibration_valid_date'] ?? '',
      'calibration_date': config['calibration_date'] ?? '',
      'created_at': DateTime.now().toIso8601String(),
    };

    if (existingConfig.isEmpty) {
      // Insert new configuration
      await db.insert('track_config', data);
    } else {
      // Update existing configuration - use the first record's ID
      final existingId = existingConfig.first['id'] as int;
      await db.update(
        'track_config',
        data,
        where: 'id = ?',
        whereArgs: [existingId],
      );
    }
  }
  // In DatabaseHelper class - fix this method
  Future<Map<String, dynamic>> getPreviousIdenticalTest(
      Map<String, dynamic> currentParams
      ) async {
    try {
      final db = await database1;

      // First, let's debug what's actually in the database
     // print('🔍 Debugging database contents...');
      final allTests = await db.query('r0_values', limit: 10, orderBy: 'id DESC');
      //print('📊 Total tests in database: ${allTests.length}');

      for (var test in allTests) {
        // print('Test ID: ${test['id']}');
        // print('  Division: "${test['division']}"');
        // print('  Section: "${test['section']}"');
        // print('  Curve Number: "${test['curve_number']}"');
        // print('  Up/Down Line: "${test['up_down_line']}"');
        // print('  SL/DL: "${test['sl_dl']}"');
        // print('  Degree/Radius: "${test['degree_radius']}"');
        // print('  Curve Type: "${test['curve_type']}"');
        // print('  Chainage: "${test['chainage']}"');
        // print('  LH/RH: "${test['lh_rh']}"');
        // print('  Length: "${test['length']}"');
        // print('  Starting Pole: "${test['starting_pole']}"');
        // print('  End Pole: "${test['end_pole']}"');
        // print('  Railtype: "${test['railtype']}"');
        // print('  ---');
      }

      // Build the WHERE clause
      String whereClause = '''
      division = ? AND 
      section = ? AND 
      curve_number = ? AND 
      up_down_line = ? AND 
      sl_dl = ? AND 
      degree_radius = ? AND 
      curve_type = ? AND 
      chainage = ? AND 
      lh_rh = ? AND 
      length = ? AND 
      starting_pole = ? AND 
      end_pole = ? AND 
      railtype = ?
    ''';

      List<dynamic> whereArgs = [
        currentParams['division'],
        currentParams['section'],
        currentParams['curve_number'],
        currentParams['up_down_line'],
        currentParams['sl_dl'],
        currentParams['degree_radius'],
        currentParams['curve_type'],
        currentParams['chainage'],
        currentParams['lh_rh'],
        currentParams['length'],
        currentParams['starting_pole'],
        currentParams['end_pole'],
        currentParams['railtype'],
      ];

      // print('🔍 Querying with parameters: $whereArgs');

      final List<Map<String, dynamic>> results = await db.query(
          'r0_values',
          where: whereClause,
          whereArgs: whereArgs,
          orderBy: 'id DESC',
          limit: 1
      );

      // print('📊 Query results count: ${results.length}');

      if (results.isNotEmpty) {
        final previousTest = results.first;
        // print('✅ Found previous test with ID: ${previousTest['id']}');

        List<double> previousCofs = [];
        List<double> previousDists = [];

        try {
          // Parse COF values
          dynamic cofData = previousTest['cof'];
          if (cofData != null && cofData is String && cofData.isNotEmpty) {
            List<dynamic> cofList = jsonDecode(cofData);
            previousCofs = cofList.map((e) {
              if (e is double) return e;
              if (e is int) return e.toDouble();
              return double.tryParse(e.toString()) ?? 0.0;
            }).toList().cast<double>();
          }

          // Parse distance values
          dynamic distData = previousTest['distance'];
          if (distData != null && distData is String && distData.isNotEmpty) {
            List<dynamic> distList = jsonDecode(distData);
            previousDists = distList.map((e) {
              if (e is double) return e;
              if (e is int) return e.toDouble();
              return double.tryParse(e.toString()) ?? 0.0;
            }).toList().cast<double>();
          }

          // print('📈 Previous COFs parsed: $previousCofs');
          // print('📉 Previous distances parsed: $previousDists');

          return {
            'exists': true,
            'previousCofs': previousCofs,
            'previousDists': previousDists,
          };

        } catch (e) {
          // print('❌ Error parsing previous data: $e');
          // print('COF data: $cofData (type: ${cofData.runtimeType})');
          // print('Distance data: $distData (type: ${distData.runtimeType})');

          // Return empty arrays on parse error
          return {
            'exists': true, // The record exists but data is corrupted
            'previousCofs': [],
            'previousDists': [],
          };
        }
      } else {
        // print('❌ No identical test found in database');
        return {
          'exists': false,
          'previousCofs': [],
          'previousDists': [],
        };
      }
    } catch (e) {
      // print('❌ Database error in getPreviousIdenticalTest: $e');
      return {
        'exists': false,
        'previousCofs': [],
        'previousDists': [],
      };
    }
  }
// Get configuration
  Future<Map<String, dynamic>> getTrackConfiguration() async {
    final db = await database3;
    final config = await db.query('track_config');

    if (config.isEmpty) {
      return {};
    }

    return config.first;
  }

  Future<int> getLastInsertedId() async {
    final db = await database1; // Use the appropriate database
    final result = await db.rawQuery('SELECT MAX(id) as max_id FROM r0_values');
    return result.first['max_id'] as int? ?? 0;
  }
  Future<void> saveValues1(List<double> cofValues, List<double> distance, double brake,
      List<String> textBoxEntries, List<String> times,int setNumber,double totalDistance) async {
    final db = await database1;

    await db.insert(
      'r0_values',
      {
        'date': textBoxEntries[0],
        'time': textBoxEntries[1],
        'location': textBoxEntries[17],
        'operator_name': textBoxEntries[16],
        'division': textBoxEntries[2],
        'section': textBoxEntries[3],
        'track_lubricator_serial': textBoxEntries[4],
        'curve_number': textBoxEntries[5],
        'up_down_line': textBoxEntries[13],
        'sl_dl': textBoxEntries[14],
        'degree_radius': textBoxEntries[6],
        'curve_type': textBoxEntries[11],
        'chainage': textBoxEntries[7],
        'lh_rh': textBoxEntries[12],
        'length': textBoxEntries[8],
        'starting_pole': textBoxEntries[9],
        'end_pole': textBoxEntries[10],
        'cof': jsonEncode(cofValues),
        'distance': jsonEncode(distance),
        'brakecount': brake,
        'railtype': textBoxEntries[15],
        'setnumber' : setNumber,
        'totaldistance' : totalDistance

      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> saveValues(double cof, double currentCof, double distance, String brakeStatus,
      int brakeCount, String date, String time) async {
    final db = await database;

    await db.insert(
      'S3_values',
      {
        'cof': cof,
        'avgCof': currentCof,
        'distance': distance,
        'brake_status': brakeStatus,
        'brake_count': brakeCount,
        'date': date,
        'time': time
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
   //print('All values saved');
  }

  Future<List<Map<String, dynamic>>> getValues() async {
    final db = await database;
    return await db.query('S3_values');
  }

}
