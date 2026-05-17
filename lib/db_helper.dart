import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:path/path.dart' as p;

class DBHelper {
  static final DBHelper _instance = DBHelper._internal();
  factory DBHelper() => _instance;
  DBHelper._internal();

  final SupabaseClient _supabase = Supabase.instance.client;

  String get _userId {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception("User not logged in");
    return user.id;
  }

  // =====================
  // STORAGE METHODS
  // =====================

  /// Uploads a local file to Supabase Storage and returns the public URL.
  /// Returns null if the upload fails.
  Future<String?> uploadImage({
    required String localPath,
    required String bucket, // e.g. 'product-images' or 'store-logos'
  }) async {
    try {
      final file = File(localPath);
      if (!file.existsSync()) return null;

      final ext = p.extension(localPath).toLowerCase(); // e.g. ".jpg"
      final fileName =
          '${_userId}/${DateTime.now().millisecondsSinceEpoch}$ext';

      await _supabase.storage.from(bucket).upload(
            fileName,
            file,
            fileOptions: const FileOptions(upsert: true),
          );

      final publicUrl =
          _supabase.storage.from(bucket).getPublicUrl(fileName);
      return publicUrl;
    } catch (e) {
      debugPrint('uploadImage error [$bucket]: $e');
      return null;
    }
  }

  /// Deletes an image from Supabase Storage given its public URL.
  Future<void> deleteImageByUrl(String publicUrl, String bucket) async {
    try {
      // Extract the path from the public URL.
      // Public URL format: .../storage/v1/object/public/<bucket>/<path>
      final uri = Uri.parse(publicUrl);
      final segments = uri.pathSegments;
      final bucketIndex = segments.indexOf(bucket);
      if (bucketIndex == -1 || bucketIndex + 1 >= segments.length) return;
      final storagePath = segments.sublist(bucketIndex + 1).join('/');
      await _supabase.storage.from(bucket).remove([storagePath]);
    } catch (e) {
      debugPrint('deleteImageByUrl error: $e');
    }
  }

  // =====================
  // PRODUCT METHODS
  // =====================

  Future<int> addProduct(
    String name,
    double price,
    double stock,
    String unit, {
    String? barcode,
    String? flavor,
    double? sizeValue,
    String? sizeUnit,
    String? imagePath, // local path — will be uploaded
  }) async {
    try {
      String? imageUrl;
      if (imagePath != null && imagePath.isNotEmpty) {
        imageUrl = await uploadImage(
            localPath: imagePath, bucket: 'product-images');
      }

      final response = await _supabase.from('products').insert({
        'user_id': _userId,
        'name': name,
        'barcode': barcode,
        'flavor': flavor,
        'price': price,
        'stock': stock,
        'unit': unit,
        'size_value': sizeValue,
        'size_unit': sizeUnit,
        'image_path': imageUrl, // store URL, not local path
      }).select('id').single();

      return (response['id'] as num).toInt();
    } catch (e) {
      debugPrint('addProduct error: $e');
      return -1;
    }
  }

  Future<List<Map<String, dynamic>>> getProducts() async {
    try {
      final response = await _supabase
          .from('products')
          .select()
          .eq('user_id', _userId)
          .order('id', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getProducts error: $e');
      return [];
    }
  }

  Future<int> updateProduct(
    int id,
    String name,
    double price,
    double stock,
    String unit, {
    String? barcode,
    String? flavor,
    double? sizeValue,
    String? sizeUnit,
    String? imagePath, // may be a local path (new pick) or existing URL
  }) async {
    try {
      String? imageUrl;

      if (imagePath != null && imagePath.isNotEmpty) {
        // If it already looks like a URL (http/https), keep it as-is
        if (imagePath.startsWith('http')) {
          imageUrl = imagePath;
        } else {
          // New local file — upload it
          imageUrl = await uploadImage(
              localPath: imagePath, bucket: 'product-images');
        }
      }

      await _supabase.from('products').update({
        'name': name,
        'barcode': barcode,
        'flavor': flavor,
        'price': price,
        'stock': stock,
        'unit': unit,
        'size_value': sizeValue,
        'size_unit': sizeUnit,
        'image_path': imageUrl,
      }).eq('id', id).eq('user_id', _userId);

      return 1;
    } catch (e) {
      debugPrint('updateProduct error: $e');
      return -1;
    }
  }

  Future<int> deleteProduct(int id) async {
    try {
      await _supabase
          .from('products')
          .delete()
          .eq('id', id)
          .eq('user_id', _userId);
      return 1;
    } catch (e) {
      debugPrint('deleteProduct error: $e');
      return -1;
    }
  }

  Future<int> updateStock(int id, double newStock) async {
    try {
      await _supabase
          .from('products')
          .update({'stock': newStock})
          .eq('id', id)
          .eq('user_id', _userId);
      return 1;
    } catch (e) {
      debugPrint('updateStock error: $e');
      return -1;
    }
  }

  // =====================
  // SALES METHODS
  // =====================

  Future<void> recordSale(double total, double change, String date,
      List<Map<String, dynamic>> items) async {
    try {
      final saleResponse = await _supabase.from('sales').insert({
        'user_id': _userId,
        'total': total,
        'change_given': change,
        'date': date,
      }).select('id').single();

      final saleId = (saleResponse['id'] as num).toInt();

      final saleItems = items
          .map((item) => {
                'sale_id': saleId,
                'user_id': _userId,
                'name': item['name'],
                'qty': item['qty'],
                'unit': item['unit'],
                'price': item['price'],
                'subtotal': item['subtotal'],
              })
          .toList();

      await _supabase.from('sale_items').insert(saleItems);
    } catch (e) {
      debugPrint('recordSale error: $e');
    }
  }

  // =====================
  // EXPENSE METHODS
  // =====================

  Future<int> addExpense({
    required String category,
    required String description,
    required double amount,
    required String date,
    String? note,
  }) async {
    try {
      final response = await _supabase.from('expenses').insert({
        'user_id': _userId,
        'category': category,
        'description': description,
        'amount': amount,
        'date': date,
        'note': note,
      }).select('id').single();

      return (response['id'] as num).toInt();
    } catch (e) {
      debugPrint('addExpense error: $e');
      return -1;
    }
  }

  Future<List<Map<String, dynamic>>> getExpenses({String? category}) async {
    try {
      var query =
          _supabase.from('expenses').select().eq('user_id', _userId);
      if (category != null) {
        query = query.eq('category', category);
      }
      final response = await query.order('date', ascending: false);
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('getExpenses error: $e');
      return [];
    }
  }

  Future<int> deleteExpense(int id) async {
    try {
      await _supabase
          .from('expenses')
          .delete()
          .eq('id', id)
          .eq('user_id', _userId);
      return 1;
    } catch (e) {
      debugPrint('deleteExpense error: $e');
      return -1;
    }
  }

  Future<Map<String, double>> getExpenseTotalsByCategory(
      String period) async {
    try {
      final expenses = await _getExpensesForPeriod(period);
      Map<String, double> totals = {
        'utilities': 0.0,
        'restocking': 0.0,
        'payroll': 0.0,
        'miscellaneous': 0.0,
      };
      for (var e in expenses) {
        final cat = e['category'] as String;
        final amount = (e['amount'] as num).toDouble();
        if (totals.containsKey(cat)) {
          totals[cat] = totals[cat]! + amount;
        }
      }
      return totals;
    } catch (e) {
      debugPrint('getExpenseTotalsByCategory error: $e');
      return {
        'utilities': 0.0,
        'restocking': 0.0,
        'payroll': 0.0,
        'miscellaneous': 0.0,
      };
    }
  }

Future<double> getTotalExpenses(String period) async {
  try {
    final expenses = await _getExpensesForPeriod(period);
    return expenses.fold<double>(
        0.0, (s, e) => s + (e['amount'] as num).toDouble());
  } catch (e) {
    debugPrint('getTotalExpenses error: $e');
    return 0.0;
  }
}

  // =====================
  // REPORTING METHODS
  // =====================

  Future<List<Map<String, dynamic>>> getSalesReport(String period) async {
    try {
      final sales = await _getSalesForPeriod(period);
      Map<String, double> groupedData = {};

      for (var sale in sales) {
        final DateTime dt = DateTime.parse(sale['date']);
        String label;
        String sortKey; // zero-padded key for correct ordering

        switch (period) {
          case 'Week':
          case 'Month':
            // display as MM/DD, sort key as YYYY-MM-DD
            label =
                "${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}";
            sortKey =
                "${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}";
            break;
          case 'Year':
            label = _monthName(dt.month);
            sortKey = dt.month.toString().padLeft(2, '0');
            break;
          case 'Day':
          default:
            label = "${dt.hour.toString().padLeft(2, '0')}:00";
            sortKey = dt.hour.toString().padLeft(2, '0');
            break;
        }

        groupedData[sortKey] =
            (groupedData[sortKey] ?? 0.0) + (sale['total'] as num).toDouble();
        // Keep a mapping from sortKey → display label
        _sortKeyToLabel[sortKey] = label;
      }

      // Sort by the zero-padded sort key
      final sortedKeys = groupedData.keys.toList()..sort();

      return sortedKeys
          .map((k) => {
                'label': _sortKeyToLabel[k] ?? k,
                'total': groupedData[k]!,
              })
          .toList();
    } catch (e) {
      debugPrint('getSalesReport error: $e');
      return [];
    }
  }

  // Temporary label map used inside getSalesReport
  final Map<String, String> _sortKeyToLabel = {};

  Future<double> getTotalRevenue(String period) async {
    try {
      final sales = await _getSalesForPeriod(period);
      return sales.fold<double>(
          0.0, (s, sale) => s + (sale['total'] as num).toDouble());
    } catch (e) {
      debugPrint('getTotalRevenue error: $e');
      return 0.0;
    }
  }

  // =====================
  // TRANSACTION HISTORY
  // =====================

  /// Returns all sales with their line items, newest first.
  Future<List<Map<String, dynamic>>> getSalesHistory({int limit = 50}) async {
    try {
      final sales = await _supabase
          .from('sales')
          .select()
          .eq('user_id', _userId)
          .order('date', ascending: false)
          .limit(limit);

      final List<Map<String, dynamic>> result = [];

      for (final sale in List<Map<String, dynamic>>.from(sales)) {
        List<Map<String, dynamic>> items = [];
        try {
          final itemsResponse = await _supabase
              .from('sale_items')
              .select()
              .eq('sale_id', sale['id'])
              .eq('user_id', _userId);
          items = List<Map<String, dynamic>>.from(itemsResponse);
        } catch (e) {
          debugPrint('getSalesHistory items error for sale ${sale['id']}: $e');
        }
        result.add({...sale, 'items': items});
      }

      return result;
    } catch (e) {
      debugPrint('getSalesHistory error: $e');
      return [];
    }
  }

  // =====================
  // SETTINGS METHODS
  // =====================

  Future<void> saveSetting(String key, String value) async {
    try {
      await _supabase.from('settings').upsert({
        'key': key,
        'user_id': _userId,
        'value': value,
      }, onConflict: 'key, user_id');
    } catch (e) {
      debugPrint('saveSetting error [$key]: $e');
    }
  }

  Future<String?> getSetting(String key) async {
    try {
      final response = await _supabase
          .from('settings')
          .select('value')
          .eq('key', key)
          .eq('user_id', _userId)
          .maybeSingle();
      return response?['value'] as String?;
    } catch (e) {
      debugPrint('getSetting error [$key]: $e');
      return null;
    }
  }

  // =====================
  // PRIVATE HELPERS
  // =====================

  DateTime _getStartDate(String period) {
    final now = DateTime.now();
    switch (period) {
      case 'Week':
        return now.subtract(const Duration(days: 7));
      case 'Month':
        return DateTime(now.year, now.month, 1);
      case 'Year':
        return DateTime(now.year, 1, 1);
      case 'Day':
      default:
        return DateTime(now.year, now.month, now.day);
    }
  }

  Future<List<Map<String, dynamic>>> _getExpensesForPeriod(
      String period) async {
    final startDate = _getStartDate(period);
    final response = await _supabase
        .from('expenses')
        .select()
        .eq('user_id', _userId)
        .gte('date', startDate.toIso8601String());
    return List<Map<String, dynamic>>.from(response);
  }

  Future<List<Map<String, dynamic>>> _getSalesForPeriod(
      String period) async {
    final startDate = _getStartDate(period);
    final response = await _supabase
        .from('sales')
        .select()
        .eq('user_id', _userId)
        .gte('date', startDate.toIso8601String());
    return List<Map<String, dynamic>>.from(response);
  }

  String _monthName(int month) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return months[month - 1];
  }
}