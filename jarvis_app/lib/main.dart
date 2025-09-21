import 'dart:async';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

void main() => runApp(JarvisApp());

class JarvisApp extends StatefulWidget {
  @override
  _JarvisAppState createState() => _JarvisAppState();
}

class _JarvisAppState extends State<JarvisApp> {
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();
  bool _isListening = false;
  String _lastWords = '';
  String _status = 'Idle';
  final storage = FlutterSecureStorage();
  Database? _db;

  final List<String> _activationPhrases = [
    'begin jarvis',
    'jarvis',
    'hey jarvis',
  ];

  @override
  void initState() {
    super.initState();
    _initDb();
  }

  Future<void> _initDb() async {
    final documents = await getApplicationDocumentsDirectory();
    final path = join(documents.path, 'jarvis_memory.db');
    _db = await openDatabase(path, version: 1, onCreate: (db, v) {
      db.execute('''
        CREATE TABLE notes (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          text TEXT NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');
    });
  }

  Future<void> _saveNote(String text) async {
    if (_db == null) return;
    await _db!.insert('notes', {'text': text, 'created_at': DateTime.now().toIso8601String()});
  }

  void _startListening() async {
    bool available = await _speech.initialize(onStatus: _onStatus, onError: _onError);
    if (!available) {
      setState(() => _status = 'STT unavailable');
      return;
    }
    setState(() {
      _isListening = true;
      _status = 'Listening...';
    });

    _speech.listen(onResult: (result) {
      final words = result.recognizedWords.toLowerCase();
      setState(() => _lastWords = words);
      _checkForActivation(words);
    }, listenMode: stt.ListenMode.confirmation, partialResults: true);
  }

  void _stopListening() {
    _speech.stop();
    setState(() {
      _isListening = false;
      _status = 'Idle';
    });
  }

  void _onStatus(String status) {}

  void _onError(dynamic e) {
    setState(() => _status = 'Error: $e');
  }

  Future<void> _speak(String text) async {
    await _tts.speak(text);
  }

  void _checkForActivation(String words) {
    for (var phrase in _activationPhrases) {
      if (words.contains(phrase)) {
        _onActivated();
        break;
      }
    }
  }

  Future<void> _onActivated() async {
    _stopListening();
    setState(() => _status = 'Activated');
    await _speak('Yes, Mujtaba?');
    await Future.delayed(Duration(milliseconds: 500));
    _speech.listen(onResult: (result) async {
      final command = result.recognizedWords.toLowerCase();
      if (result.finalResult) {
        await _handleCommand(command);
        _speech.stop();
        setState(() => _status = 'Idle');
      }
    }, listenFor: Duration(seconds: 6));
  }

  Future<void> _handleCommand(String cmd) async {
    if (cmd.contains('note') || cmd.contains('remember')) {
      final note = cmd.replaceAll(RegExp(r'(take|a|note|remember|that|to)'), '').trim();
      await _saveNote(note.isEmpty ? cmd : note);
      await _speak('Saved note.');
      setState(() => _status = 'Saved note');
    } else if (cmd.contains('search for') || cmd.contains('search')) {
      var query = cmd.replaceFirst(RegExp(r'.*search (for )?'), '');
      final url = Uri.encodeFull('https://www.google.com/search?q=$query');
      if (await canLaunch(url)) {
        await launch(url);
        await _speak('Searching for $query');
      } else {
        await _speak('Unable to open browser.');
      }
    } else if (cmd.contains('open youtube') || cmd.contains('youtube')) {
      final url = 'https://youtube.com';
      if (await canLaunch(url)) {
        await launch(url);
        await _speak('Opening YouTube');
      }
    } else {
      await _speak('I heard: $cmd. I can search, save notes, or open sites.');
    }
  }

  @override
  void dispose() {
    _speech.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jarvis',
      home: Scaffold(
        appBar: AppBar(title: Text('Jarvis — Prototype')),
        body: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(children: [
            Text('Status: $_status'),
            SizedBox(height: 8),
            Text('Last heard:'),
            Text(_lastWords, style: TextStyle(fontWeight: FontWeight.bold)),
            SizedBox(height: 20),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              ElevatedButton(
                onPressed: _isListening ? _stopListening : _startListening,
                child: Text(_isListening ? 'Stop Listening' : 'Start Listening'),
              ),
              SizedBox(width: 12),
              ElevatedButton(
                onPressed: () => _speak('Hello Mujtaba, Jarvis ready.'),
                child: Text('Say Hello'),
              )
            ]),
          ]),
        ),
      ),
    );
  }
}
