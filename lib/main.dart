import 'package:flutter/material.dart';
import './screens/first_screen.dart';
// import './screens/Intro_Screen.dart';

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
        title: 'Rail TriboMeter',
        theme: ThemeData(
          primarySwatch: Colors.blue,
        ),
    home:          FirstScreen(
          ),
    );
  }
}
