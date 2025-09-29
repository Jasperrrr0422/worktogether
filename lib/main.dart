import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart'; // 为了用 FlutterQuillLocalizations
import 'package:supabase_flutter/supabase_flutter.dart';
import 'features/auth/pages/login_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://slozyqtbixwilbaxzbds.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InNsb3p5cXRiaXh3aWxiYXh6YmRzIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTkwMTc3NzQsImV4cCI6MjA3NDU5Mzc3NH0.nq1opIxqIrl0Df4VLHR1nzcoeHKQvOHkj_nzD_NiRPA',
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Supabase Login Demo',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: const LoginPage(),


      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        FlutterQuillLocalizations
            .delegate, 
      ],
      supportedLocales: const [
        Locale('en'), 
        Locale('zh'), 
      ],
    );
  }
}