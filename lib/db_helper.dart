import 'dart:io';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DBHelper {
  static final DBHelper _instance = DBHelper._internal();
  factory DBHelper() => _instance;
  DBHelper._internal();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB();
    return _database!;
  }

Future<Database> _initDB() async {
  String path;
  
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    // Desktop path
    var databasePath = await databaseFactory.getDatabasesPath();
    path = join(databasePath, 'minimart_pos.db');
  } else {
    // Mobile path
    path = join(await getDatabasesPath(), 'minimart_pos.db');
  }
    return await openDatabase(
      path,
      version: 2, // Incremented version to trigger onUpgrade if needed
      onCreate: (db, version) async {
        // Products Table
        await db.execute('''
          CREATE TABLE products (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT,
            barcode TEXT,
            flavor TEXT,
            price REAL,
            stock REAL,
            unit TEXT,
            size_value REAL,
            size_unit TEXT
          )
        ''');

        // Sales Table (Header)
        await db.execute('''
          CREATE TABLE sales (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            total REAL,
            change_given REAL,
            date TEXT
          )
        ''');

        // Sale Items Table (Details)
        await db.execute('''
          CREATE TABLE sale_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            sale_id INTEGER,
            name TEXT,
            qty REAL,
            unit TEXT,
            price REAL,
            subtotal REAL,
            FOREIGN KEY (sale_id) REFERENCES sales (id) ON DELETE CASCADE
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // Simple upgrade logic: if you had an old version, this adds the new columns
        if (oldVersion < 2) {
          await db.execute("ALTER TABLE products ADD COLUMN barcode TEXT");
          await db.execute("ALTER TABLE products ADD COLUMN flavor TEXT");
          await db.execute("ALTER TABLE products ADD COLUMN size_value REAL");
          await db.execute("ALTER TABLE products ADD COLUMN size_unit TEXT");
        }
      },
    );
  }

  // --- Product Methods ---

  Future<int> addProduct(String name, double price, double stock, String unit,
      {String? barcode, String? flavor, double? sizeValue, String? sizeUnit}) async {
    final db = await database;
    return await db.insert('products', {
      'name': name,
      'barcode': barcode,
      'flavor': flavor,
      'price': price,
      'stock': stock,
      'unit': unit,
      'size_value': sizeValue,
      'size_unit': sizeUnit,
    });
  }

  Future<List<Map<String, dynamic>>> getProducts() async {
    final db = await database;
    return await db.query('products', orderBy: 'id DESC');
  }

  Future<int> updateProduct(int id, String name, double price, double stock, String unit,
      {String? barcode, String? flavor, double? sizeValue, String? sizeUnit}) async {
    final db = await database;
    return await db.update(
      'products',
      {
        'name': name,
        'barcode': barcode,
        'flavor': flavor,
        'price': price,
        'stock': stock,
        'unit': unit,
        'size_value': sizeValue,
        'size_unit': sizeUnit,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteProduct(int id) async {
    final db = await database;
    return await db.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> updateStock(int id, double newStock) async {
    final db = await database;
    return await db.update('products', {'stock': newStock}, where: 'id = ?', whereArgs: [id]);
  }

  // --- Sales Methods ---

  Future<void> recordSale(double total, double change, String date, List<Map<String, dynamic>> items) async {
    final db = await database;
    await db.transaction((txn) async {
      int saleId = await txn.insert('sales', {
        'total': total,
        'change_given': change,
        'date': date,
      });

      for (var item in items) {
        await txn.insert('sale_items', {
          'sale_id': saleId,
          'name': item['name'],
          'qty': item['qty'],
          'unit': item['unit'],
          'price': item['price'],
          'subtotal': item['subtotal'],
        });
      }
    });
  }

  // --- Reporting Methods ---

  Future<List<Map<String, dynamic>>> getSalesReport(String period) async {
    final db = await database;
    String groupBy;
    String labelFormat;

    switch (period) {
      case 'Week':
        // Group by Day of Week
        groupBy = "strftime('%Y-%m-%d', date)";
        labelFormat = "strftime('%m/%d', date)";
        break;
      case 'Month':
        // Group by Day
        groupBy = "strftime('%Y-%m-%d', date)";
        labelFormat = "strftime('%d', date)";
        break;
      case 'Year':
        // Group by Month
        groupBy = "strftime('%Y-%m', date)";
        labelFormat = "strftime('%b', date)";
        break;
      case 'Day':
      default:
        // Group by Hour
        groupBy = "strftime('%H', date)";
        labelFormat = "strftime('%H:00', date)";
        break;
    }

    final List<Map<String, dynamic>> results = await db.rawQuery('''
      SELECT $labelFormat as label, SUM(total) as total 
      FROM sales 
      GROUP BY $groupBy 
      ORDER BY date ASC
    ''');
    
    return results;
  }
}