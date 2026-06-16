// lib/data/datasources/local_db_datasource.dart

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/meal.dart';
import '../../core/constants/app_constants.dart';

class LocalDbDatasource {
  static Database? _db;
  static const String _webFavouritesKey = 'web_favourites';

  Future<Database> get database async {
    if (kIsWeb) throw UnsupportedError('SQLite is not supported on Web');
    _db ??= await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux)) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, AppConstants.dbFileName);

    return openDatabase(
      path,
      version: AppConstants.dbVersion,
      onCreate: _createTables,
    );
  }

  Future<void> _createTables(Database db, int version) async {
    await db.execute('''
      CREATE TABLE ${AppConstants.favouritesTable} (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        category TEXT,
        area TEXT,
        instructions TEXT,
        thumbnail TEXT,
        tags TEXT,
        youtubeUrl TEXT,
        sourceUrl TEXT,
        ingredients TEXT,
        savedAt INTEGER DEFAULT (strftime('%s', 'now'))
      )
    ''');
  }

  // Save favourite
  Future<void> saveFavourite(Meal meal) async {
    if (kIsWeb) {
      await _saveWebFavourite(meal);
      return;
    }
    final db = await database;
    await db.insert(
      AppConstants.favouritesTable,
      meal.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // Remove favourite
  Future<void> removeFavourite(String id) async {
    if (kIsWeb) {
      await _removeWebFavourite(id);
      return;
    }
    final db = await database;
    await db.delete(
      AppConstants.favouritesTable,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // Check if favourite
  Future<bool> isFavourite(String id) async {
    if (kIsWeb) {
      final favourites = await _getWebFavouriteMaps();
      return favourites.any((m) => m['id']?.toString() == id);
    }
    final db = await database;
    final result = await db.query(
      AppConstants.favouritesTable,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return result.isNotEmpty;
  }

  // Get all favourites
  Future<List<Meal>> getFavourites() async {
    if (kIsWeb) {
      final favourites = await _getWebFavouriteMaps();
      favourites.sort((a, b) {
        final savedA = a['savedAt'] as int? ?? 0;
        final savedB = b['savedAt'] as int? ?? 0;
        return savedB.compareTo(savedA);
      });
      return favourites.map((m) => Meal.fromDbMap(m)).toList();
    }
    final db = await database;
    final maps = await db.query(
      AppConstants.favouritesTable,
      orderBy: 'savedAt DESC',
    );
    return maps.map((m) => Meal.fromDbMap(m)).toList();
  }

  // Get favourite IDs
  Future<Set<String>> getFavouriteIds() async {
    if (kIsWeb) {
      final favourites = await _getWebFavouriteMaps();
      return favourites.map((m) => m['id'].toString()).toSet();
    }
    final db = await database;
    final maps =
        await db.query(AppConstants.favouritesTable, columns: ['id']);
    return maps.map((m) => m['id'] as String).toSet();
  }

  Future<void> _saveWebFavourite(Meal meal) async {
    final prefs = await SharedPreferences.getInstance();
    final favourites = await _getWebFavouriteMaps();
    favourites.removeWhere((m) => m['id']?.toString() == meal.id);
    favourites.add({
      ...meal.toDbMap(),
      'savedAt': DateTime.now().millisecondsSinceEpoch,
    });
    await prefs.setString(_webFavouritesKey, jsonEncode(favourites));
  }

  Future<void> _removeWebFavourite(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final favourites = await _getWebFavouriteMaps();
    favourites.removeWhere((m) => m['id']?.toString() == id);
    await prefs.setString(_webFavouritesKey, jsonEncode(favourites));
  }

  Future<List<Map<String, dynamic>>> _getWebFavouriteMaps() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_webFavouritesKey);
    if (raw == null || raw.isEmpty) return [];

    final decoded = jsonDecode(raw);
    if (decoded is! List) return [];

    return decoded
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
  }
}
