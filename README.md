Second Screen (NewPage) Logic Summary
Data Flow from First Screen
The first screen collects railway/track parameters (date, division, section, chainage, curve number, length, poles, operator, etc.) into a textBoxEntries list of 18 strings and passes it to NewPage. Key indices used by the second screen:

Index	Field
7	Chainage
8	Length (target track length in meters — critical for splitting)
9	Starting Pole
10	End Pole
others	Division, Section, Curve info, etc. (used in reports & DB matching)
START Button Flow
Clears state: graph data, brake count, COF/distance/time arrays, resets brake dialog flags.
_initializeDistanceTargets(): Parses textBoxEntries[8] (Length). Divides the total length into 10 equal intervals. For each interval, computes a "brake ON" distance (3m before each measurement point) and a "brake OFF" distance (the measurement point itself). Initializes _allCofSets, _allDistSets, _allTimeSets for multi-set tracking.
_loadPreviousTestData(): Queries the DB for a previous test with identical track parameters (division, section, curve number, chainage, etc.) to load previous COF values for comparison/differential.
Sends HTTP GET http://192.168.4.1/start to the hardware device (a tribometer).
Starts a 300ms periodic timer that calls _fetchDataFromServer().
Periodic Data Fetch (_fetchDataFromServer)
Fetches http://192.168.4.1/data — response is a comma-separated string: values[0] = COF, values[1] = distance (raw, in mm?), values[2] = brake status (0=OFF, 1=ON).
When brake is ON (values[2] == '1') and COF >= 0.01: adds COF point to the live graph (_graphData) at the actual distance, accumulates into cofValues.
On brake OFF transition (was ON, now OFF): increments _brakeCount, computes average COF from the accumulated cofValues for that brake application, stores it in Cofs, stores the distance in dists, stores timestamp in times, then clears cofValues.
Automated brake prompting via _checkDistanceTargets(): At the pre-computed distances, shows vibration + dialogs telling the user to press/release the brake. If the device itself reports brake state changes matching the targets, it auto-advances.
Multi-set logic: When the total distance exceeds the target length (_targetLength * (_currentSet + 1)), _startNewSet() is called — it increments _currentSet, adds new empty arrays to _allCofSets/_allDistSets/_allTimeSets, recalculates target distances for the new set offset by the set's base distance. This is how multiple COFs in a single report work — each "length" of track produces a separate set of 10 measurements.
STOP Button Flow
Sends HTTP GET http://192.168.4.1/stop to the hardware device.
Cancels the 300ms timer.
Resets brake dialog state.
If textBoxEntries doesn't have all 18 params, shows a dialog prompting to go back and enter RDS parameters.
Save & Download Button Flow
Calls two main operations:

1. _savecof() — Save to Database
Validates/aligns Cofs and dists to equal length.
_transferCurrentDataToSets(): copies current Cofs/dists/times into _allCofSets[_currentSet] if the set is still empty.
Iterates over all sets in _allCofSets and calls dbHelper.saveValues1(...) for each non-empty set, passing the set index + 1.
2. downloadCurrentTestPdf() — PDF + Excel Generation
PDF: Builds a multi-page A4 PDF with:

Company header/logo, address, report number, date.
Equipment details (from _trackConfig DB table) and Railway/Track details (from textBoxEntries).
COF data table: Sr No, Distance, Current COF, Previous COF, Differential (previous − current).
Chart image: Captures the fl_chart widget via RepaintBoundary → renders current COF (blue), previous COF (green), differential (red).
Test results: Average COF, RDSO max limit (0.25), PASS/FAIL.
Saves to /storage/emulated/0/Download/RDSO/.
Excel (downloadTribometerExcelReport()): This is where the row splitting based on first-screen params matters:

Rows 18–30: "Applicable Upto 1 KM Curve" — first 10 COF values (Cofs[0..9]).
Rows 31–41: "Applicable Upto 2 KM Curve" — next 10 COF values (Cofs[10..19]).
So the Length parameter from the first screen (index 8) determines how many measurement points (10 per set) are generated, and the Excel report splits them into "1 KM" and "2 KM" sections. If the track is long enough to produce multiple sets (via _startNewSet()), more COF values accumulate in Cofs/dists, filling both sections.
The Excel also includes all track/equipment metadata, results (PASS/FAIL), operator name, and a generated report reference number.
Key Insight: How Chainage/Length Affect Row Splitting
textBoxEntries[8] (Length) drives _targetLength, which determines how many meters constitute one "set" of 10 measurements. The multi-set system (_allCofSets) creates new sets when distance exceeds each multiple of _targetLength.
In the Excel report, the first 10 COF entries go under "Applicable Upto 1 KM Curve" and entries 10–19 go under "Applicable Upto 2 KM Curve". The actual COF data (collected across sets) is flattened into Cofs[] / dists[] arrays and split at index 10.
In the PDF report, all COF data is shown in a single table (no 1KM/2KM split), but the same underlying data is used.