import 'dart:io'; // Add this import
import 'package:flutter/material.dart';
import 'db_helper.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'; // Add this import


void main() {
  // 1. Check if we are on Desktop (Windows, macOS, or Linux)
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    // 2. Initialize FFI
    sqfliteFfiInit();
    // 3. Set the database factory to FFI
    databaseFactory = databaseFactoryFfi;
  }

  runApp(const MiniMartApp());
}


// --- Design System Colors ---
const Color slate = Color(0xFF1E2A3A);
const Color slateDeep = Color(0xFF19232F);
const Color sidebarColor = Color(0xFFE8EAED);
const Color teal = Color(0xFF2A7A72);
const Color labelColor = Color(0xFF8A9BB0);

class MiniMartApp extends StatelessWidget {
  const MiniMartApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Mini Mart POS',
      theme: ThemeData(
        scaffoldBackgroundColor: slate,
        colorScheme: ColorScheme.fromSeed(
          seedColor: teal,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        fontFamily: 'Syne',
      ),
      home: const InteractivePosHome(),
    );
  }
}

class InteractivePosHome extends StatefulWidget {
  const InteractivePosHome({super.key});
  @override
  State<InteractivePosHome> createState() => _InteractivePosHomeState();
}

class _InteractivePosHomeState extends State<InteractivePosHome> {
  final DBHelper _db = DBHelper();
  List<Map<String, dynamic>> _products = [];
  Map<int, double> _cart = {};

  bool _isSidebarOpen = true;
  String _activeMenu = 'Dashboard';

  // Dashboard search
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  // Product form controllers
  final _nameCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _stockCtrl = TextEditingController();
  final _barcodeCtrl = TextEditingController();
  final _flavorCtrl = TextEditingController();
  final _sizeValueCtrl = TextEditingController();
  String _selectedUnit = 'pcs';
  String _selectedSizeUnit = 'pcs';

  // Reports filter
  String _reportPeriod = 'Day';

  // Sidebar menu definition: icon + label
  final List<Map<String, dynamic>> _menuItems = [
    {'icon': Icons.dashboard_rounded, 'label': 'Dashboard'},
    {'icon': Icons.inventory_2_rounded, 'label': 'Inventory'},
    {'icon': Icons.bar_chart_rounded, 'label': 'Reports'},
    {'icon': Icons.settings_rounded, 'label': 'Settings'},
  ];

  @override
  void initState() {
    super.initState();
    _refresh();
    _searchCtrl.addListener(() {
      setState(() => _searchQuery = _searchCtrl.text.toLowerCase());
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _stockCtrl.dispose();
    _barcodeCtrl.dispose();
    _flavorCtrl.dispose();
    _sizeValueCtrl.dispose();
    super.dispose();
  }

  void _refresh() async {
    final data = await _db.getProducts();
    setState(() => _products = data);
  }

  // ==========================================
  // POS LOGIC
  // ==========================================
  void _updateCart(int id, double change, double availableStock) {
    setState(() {
      double current = _cart[id] ?? 0.0;
      double next = current + change;
      if (next > availableStock) return;
      (next <= 0) ? _cart.remove(id) : _cart[id] = next;
    });
  }

  double _calculateTotal() {
    return _cart.entries.fold(0, (sum, e) {
      final p = _products.firstWhere((prod) => prod['id'] == e.key);
      return sum + (p['price'] * e.value);
    });
  }

  // ==========================================
  // PRODUCT DIALOG (Add / Edit)
  // ==========================================
  void _showProductDialog({Map<String, dynamic>? product}) {
    bool isEdit = product != null;

    // Size unit options (for product sizing)
    final List<String> sizeUnits = [
      'pcs', 'kg', 'g', 'mg', 'ml', 'l', 'pack', 'box'
    ];
    // Sold-by unit options
    final List<String> soldByUnits = [
      'pcs', 'kg', 'g', 'mg', 'ml', 'l', 'pack', 'box'
    ];

    if (isEdit) {
      _nameCtrl.text = product['name'];
      _priceCtrl.text = product['price'].toString();
      _stockCtrl.text = product['stock'].toString();
      _barcodeCtrl.text = product['barcode'] ?? '';
      _flavorCtrl.text = product['flavor'] ?? '';
      _sizeValueCtrl.text = product['size_value']?.toString() ?? '';
      _selectedSizeUnit = product['size_unit'] ?? 'pcs';
      _selectedUnit = product['unit'];
    } else {
      _nameCtrl.clear();
      _priceCtrl.clear();
      _stockCtrl.clear();
      _barcodeCtrl.clear();
      _flavorCtrl.clear();
      _sizeValueCtrl.clear();
      _selectedSizeUnit = 'pcs';
      _selectedUnit = 'pcs';
    }

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          InputDecoration curvyDecoration(String label, IconData icon) {
            return InputDecoration(
              labelText: label,
              labelStyle: const TextStyle(color: labelColor, fontSize: 13),
              prefixIcon: Icon(icon, color: teal, size: 20),
              filled: true,
              fillColor: slateDeep,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12.0),
                  borderSide: BorderSide.none),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            );
          }

          Widget sectionLabel(String text) => Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 8),
                child: Text(text,
                    style: const TextStyle(
                        color: labelColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.5)),
              );

          return AlertDialog(
            backgroundColor: slate,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(isEdit ? "Edit Product" : "Register New Product",
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16)),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    sectionLabel("BASIC INFO"),
                    TextField(
                        controller: _nameCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration:
                            curvyDecoration("Product Name *", Icons.label)),
                    const SizedBox(height: 10),
                    TextField(
                        controller: _barcodeCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration:
                            curvyDecoration("Barcode (EAN / UPC)", Icons.qr_code)),
                    const SizedBox(height: 10),
                    TextField(
                        controller: _flavorCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration:
                            curvyDecoration("Flavor / Variant (optional)", Icons.local_offer)),

                    sectionLabel("SIZE / WEIGHT PER UNIT"),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                              controller: _sizeValueCtrl,
                              style: const TextStyle(color: Colors.white),
                              keyboardType: TextInputType.number,
                              decoration:
                                  curvyDecoration("Amount (e.g. 250)", Icons.straighten)),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                              color: slateDeep,
                              borderRadius: BorderRadius.circular(12.0)),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _selectedSizeUnit,
                              dropdownColor: slateDeep,
                              style: const TextStyle(color: Colors.white),
                              onChanged: (val) =>
                                  setDialogState(() => _selectedSizeUnit = val!),
                              items: sizeUnits
                                  .map((u) => DropdownMenuItem(
                                      value: u, child: Text(u)))
                                  .toList(),
                            ),
                          ),
                        ),
                      ],
                    ),

                    sectionLabel("PRICING & STOCK"),
                    TextField(
                        controller: _priceCtrl,
                        style: const TextStyle(color: Colors.white),
                        keyboardType: TextInputType.number,
                        decoration:
                            curvyDecoration("Price per unit (₱) *", Icons.payments)),
                    const SizedBox(height: 10),
                    TextField(
                        controller: _stockCtrl,
                        style: const TextStyle(color: Colors.white),
                        keyboardType: TextInputType.number,
                        decoration:
                            curvyDecoration("Stock Quantity *", Icons.inventory)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                          color: slateDeep,
                          borderRadius: BorderRadius.circular(12.0)),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _selectedUnit,
                          isExpanded: true,
                          dropdownColor: slateDeep,
                          style: const TextStyle(color: Colors.white),
                          onChanged: (val) =>
                              setDialogState(() => _selectedUnit = val!),
                          items: soldByUnits
                              .map((u) => DropdownMenuItem(
                                  value: u, child: Text("Sold by: $u")))
                              .toList(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              if (isEdit)
                TextButton(
                  onPressed: () async {
                    await _db.deleteProduct(product['id']);
                    Navigator.pop(context);
                    _refresh();
                  },
                  child: const Text("DELETE",
                      style: TextStyle(color: Colors.redAccent)),
                )
              else
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text("Cancel",
                        style: TextStyle(color: labelColor))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: teal, foregroundColor: Colors.white),
                onPressed: () async {
                  if (_nameCtrl.text.isEmpty ||
                      _priceCtrl.text.isEmpty ||
                      _stockCtrl.text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text("Fill in required fields (*)"),
                        backgroundColor: Colors.redAccent));
                    return;
                  }
                  if (isEdit) {
                    await _db.updateProduct(
                      product['id'],
                      _nameCtrl.text,
                      double.parse(_priceCtrl.text),
                      double.parse(_stockCtrl.text),
                      _selectedUnit,
                      barcode: _barcodeCtrl.text.isNotEmpty ? _barcodeCtrl.text : null,
                      flavor: _flavorCtrl.text.isNotEmpty ? _flavorCtrl.text : null,
                      sizeValue: _sizeValueCtrl.text.isNotEmpty
                          ? double.tryParse(_sizeValueCtrl.text)
                          : null,
                      sizeUnit: _selectedSizeUnit,
                    );
                  } else {
                    await _db.addProduct(
                      _nameCtrl.text,
                      double.parse(_priceCtrl.text),
                      double.parse(_stockCtrl.text),
                      _selectedUnit,
                      barcode: _barcodeCtrl.text.isNotEmpty ? _barcodeCtrl.text : null,
                      flavor: _flavorCtrl.text.isNotEmpty ? _flavorCtrl.text : null,
                      sizeValue: _sizeValueCtrl.text.isNotEmpty
                          ? double.tryParse(_sizeValueCtrl.text)
                          : null,
                      sizeUnit: _selectedSizeUnit,
                    );
                  }
                  if (mounted) Navigator.pop(context);
                  _refresh();
                },
                child: Text(isEdit ? "UPDATE" : "SAVE"),
              ),
            ],
          );
        },
      ),
    );
  }

  // ==========================================
  // CHECKOUT
  // ==========================================
  void _showReceipt() {
    double total = _calculateTotal();
    TextEditingController cashCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: slateDeep,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 24,
            right: 24,
            top: 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text("CHECKOUT",
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 20,
                    color: Colors.white,
                    letterSpacing: 2)),
            const SizedBox(height: 20),
            ..._cart.entries.map((e) {
              final p = _products.firstWhere((prod) => prod['id'] == e.key);
              String displayQty = (p['unit'] == 'pcs' ||
                      p['unit'] == 'pack' ||
                      p['unit'] == 'box')
                  ? e.value.toInt().toString()
                  : e.value.toStringAsFixed(2);
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p['name'],
                    style: const TextStyle(color: Colors.white)),
                subtitle: Text(
                    "$displayQty ${p['unit']} @ ₱${p['price'].toStringAsFixed(2)}",
                    style: const TextStyle(color: labelColor)),
                trailing: Text(
                    "₱${(e.value * p['price']).toStringAsFixed(2)}",
                    style: const TextStyle(
                        color: teal,
                        fontWeight: FontWeight.bold,
                        fontSize: 16)),
              );
            }),
            const Divider(color: labelColor),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text("TOTAL AMOUNT",
                      style: TextStyle(color: labelColor, fontSize: 16)),
                  Text("₱${total.toStringAsFixed(2)}",
                      style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: Colors.white)),
                ],
              ),
            ),
            TextField(
              controller: cashCtrl,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: "Cash Tendered",
                labelStyle: const TextStyle(color: labelColor),
                prefixIcon: const Icon(Icons.money, color: teal),
                filled: true,
                fillColor: slate,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(15.0),
                    borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 55),
                backgroundColor: teal,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15)),
              ),
              onPressed: () {
                double cash = double.tryParse(cashCtrl.text) ?? 0;
                if (cash < total) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text("Insufficient cash!"),
                      backgroundColor: Colors.redAccent));
                  return;
                }
                _completeSale(total, cash);
                Navigator.pop(ctx);
              },
              child: const Text("FINALIZE SALE",
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.5)),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  void _completeSale(double total, double cash) async {
    List<Map<String, dynamic>> saleItems = [];
    for (var e in _cart.entries) {
      final p = _products.firstWhere((prod) => prod['id'] == e.key);
      await _db.updateStock(e.key, p['stock'] - e.value);
      saleItems.add({
        'name': p['name'],
        'qty': e.value,
        'unit': p['unit'],
        'price': p['price'],
        'subtotal': e.value * p['price'],
      });
    }
    // Record the sale in DB
    await _db.recordSale(total, cash - total, DateTime.now().toIso8601String(), saleItems);

    double change = cash - total;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        child: Padding(
          padding: const EdgeInsets.all(25),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("MINI MART GROCERY",
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: Colors.black87,
                      letterSpacing: 1.5)),
              const Text("Official Receipt",
                  style: TextStyle(fontSize: 12, color: Colors.black54)),
              const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(color: Colors.black26)),
              ...saleItems.map((item) {
                String qtyDisplay = (item['unit'] == 'pcs' ||
                        item['unit'] == 'pack' ||
                        item['unit'] == 'box')
                    ? (item['qty'] as double).toInt().toString()
                    : (item['qty'] as double).toStringAsFixed(2);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                          child: Text(
                              "${item['name']} x$qtyDisplay",
                              style:
                                  const TextStyle(color: Colors.black87, fontSize: 13))),
                      Text("₱${item['subtotal'].toStringAsFixed(2)}",
                          style: const TextStyle(
                              color: Colors.black87, fontSize: 13)),
                    ],
                  ),
                );
              }),
              const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(color: Colors.black26)),
              Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text("Total:", style: TextStyle(color: Colors.black87)),
                    Text("₱${total.toStringAsFixed(2)}",
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, color: Colors.black87))
                  ]),
              const SizedBox(height: 5),
              Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text("Cash:", style: TextStyle(color: Colors.black87)),
                    Text("₱${cash.toStringAsFixed(2)}",
                        style: const TextStyle(color: Colors.black87))
                  ]),
              const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(color: Colors.black26)),
              Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text("CHANGE:",
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: Colors.black)),
                    Text("₱${change.toStringAsFixed(2)}",
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: teal))
                  ]),
              const SizedBox(height: 25),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: slateDeep,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10))),
                  onPressed: () {
                    Navigator.pop(ctx);
                    setState(() => _cart.clear());
                    _refresh();
                  },
                  child: const Text("CLOSE & RESET"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // MAIN LAYOUT
  // ==========================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // 1. BACKGROUND GRID
          Positioned.fill(child: CustomPaint(painter: GridPainter())),

          // 2. MAIN CONTENT AREA
          Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutCubic,
                width: _isSidebarOpen ? 180 : 80,
              ),
              Expanded(
                child: SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(
                            top: 20, left: 30, right: 30, bottom: 10),
                        child: Text("MINI MART POS",
                            style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: -0.5)),
                      ),
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.only(
                              left: 30, right: 30, bottom: 30),
                          decoration: BoxDecoration(
                            color: slateDeep.withOpacity(0.5),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(color: slateDeep, width: 2),
                          ),
                          clipBehavior: Clip.hardEdge,
                          child: _buildActiveWindowFrame(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // 3. SIDEBAR PANEL background
          AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutCubic,
            width: _isSidebarOpen ? 180 : 72,
            height: double.infinity,
            decoration: BoxDecoration(
              // CHANGE: Use Colors.transparent when closed
              color: _isSidebarOpen ? sidebarColor : Colors.transparent,
              boxShadow: _isSidebarOpen 
                ? [const BoxShadow(color: Colors.black45, blurRadius: 20, offset: Offset(4, 0))]
                : [], // No shadow when closed
            ),
          ),

          // 4. MENU ITEMS — only show active icon when collapsed
          AnimatedPositioned(
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutCubic,
            top: 60,
            left: 15,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _menuItems.map((item) {
                bool isActive = _activeMenu == item['label'];
                // When collapsed, only show the active item
                if (!_isSidebarOpen && !isActive) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 15),
                  child: _buildSidebarItem(
                      item['icon'] as IconData, item['label'] as String),
                );
              }).toList(),
            ),
          ),

          // 5. TOGGLE BUTTON
// 5. TOGGLE BUTTON
AnimatedPositioned(
  duration: const Duration(milliseconds: 400),
  curve: Curves.easeOutCubic,
  bottom: 30,
  left: _isSidebarOpen ? 125 : 12, // Adjusted left slightly for better centering
  child: InkWell(
    onTap: () => setState(() => _isSidebarOpen = !_isSidebarOpen),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        // CHANGE: Use teal or slate when closed to look "floating"
        color: _isSidebarOpen ? Colors.white : slate.withOpacity(0.8),
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, 4))
        ],
        border: Border.all(
            color: _isSidebarOpen ? Colors.transparent : teal.withOpacity(0.3),
            width: 1),
      ),
      child: Icon(
        _isSidebarOpen ? Icons.arrow_back_ios_new : Icons.menu,
        color: _isSidebarOpen ? slateDeep : Colors.white,
        size: 18,
      ),
    ),
  ),
),
        ],
      ),
    );
  }

  // ==========================================
  // WINDOW FRAME ROUTER
  // ==========================================
  Widget _buildActiveWindowFrame() {
    switch (_activeMenu) {
      case 'Inventory':
        return _buildInventoryFrame();
      case 'Reports':
        return _buildReportsFrame();
      case 'Settings':
        return _buildSettingsFrame();
      case 'Dashboard':
      default:
        return _buildDashboardFrame();
    }
  }

  // ==========================================
  // FRAME 1: DASHBOARD / POS
  // ==========================================
  Widget _buildDashboardFrame() {
    // Filter products by search query (name or barcode)
    final filtered = _products.where((p) {
      if (_searchQuery.isEmpty) return true;
      final nameMatch =
          p['name'].toString().toLowerCase().contains(_searchQuery);
      final barcodeMatch =
          (p['barcode'] ?? '').toString().toLowerCase().contains(_searchQuery);
      return nameMatch || barcodeMatch;
    }).toList();

    return Row(
      children: [
        // LEFT: Product List
        Expanded(
          flex: 3,
          child: Column(
            children: [
              // Search Bar
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                child: TextField(
                  controller: _searchCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: "Search by name or barcode...",
                    hintStyle: TextStyle(color: labelColor.withOpacity(0.6)),
                    prefixIcon:
                        const Icon(Icons.search, color: teal, size: 22),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear,
                                color: labelColor, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: slate,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                  ),
                ),
              ),
              // Product list
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          _products.isEmpty
                              ? "No products available.\nGo to Inventory to add items."
                              : "No results for \"$_searchQuery\"",
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: labelColor),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                        itemCount: filtered.length,
                        itemBuilder: (ctx, i) {
                          final p = filtered[i];
                          double qty = _cart[p['id']] ?? 0.0;
                          bool isDecimal = p['unit'] == 'kg' ||
                              p['unit'] == 'g' ||
                              p['unit'] == 'mg' ||
                              p['unit'] == 'ml' ||
                              p['unit'] == 'l';
                          String displayQty = isDecimal
                              ? qty.toStringAsFixed(2)
                              : qty.toInt().toString();

                          // Build size display
                          String sizeDisplay = '';
                          if (p['size_value'] != null &&
                              p['size_value'] != 0) {
                            sizeDisplay =
                                ' · ${p['size_value']}${p['size_unit'] ?? ''}';
                          }
                          if ((p['flavor'] ?? '').isNotEmpty) {
                            sizeDisplay += ' · ${p['flavor']}';
                          }

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: slate.withOpacity(0.5),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: qty > 0
                                      ? teal.withOpacity(0.5)
                                      : Colors.white10),
                            ),
                            child: ListTile(
                              leading: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: teal.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.shopping_bag,
                                    color: teal, size: 20),
                              ),
                              title: Text(p['name'],
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                      fontSize: 14)),
                              subtitle: Text(
                                "₱${p['price']} / ${p['unit']}$sizeDisplay",
                                style: const TextStyle(
                                    color: labelColor, fontSize: 12),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (qty > 0) ...[
                                    Text(displayQty,
                                        style: const TextStyle(
                                            color: teal,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15)),
                                    const SizedBox(width: 6),
                                    InkWell(
                                      onTap: () => _updateCart(p['id'],
                                          isDecimal ? -0.1 : -1, p['stock']),
                                      child: const Icon(Icons.remove_circle,
                                          color: Colors.redAccent, size: 26),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  InkWell(
                                    onTap: () => _updateCart(p['id'],
                                        isDecimal ? 0.1 : 1, p['stock']),
                                    child: const Icon(Icons.add_circle,
                                        color: teal, size: 30),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),

        // DIVIDER
        Container(width: 2, color: slateDeep),

        // RIGHT: Order Track
        Container(
          width: 350,
          color: slateDeep.withOpacity(0.8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text("ORDER TRACK",
                    style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 2,
                        fontSize: 16)),
              ),
              Expanded(
                child: _cart.isEmpty
                    ? Center(
                        child: Text("Cart is empty",
                            style: TextStyle(
                                color: labelColor.withOpacity(0.5))))
                    : ListView(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 15),
                        children: _cart.entries.map((e) {
                          final p = _products.firstWhere(
                              (prod) => prod['id'] == e.key);
                          return _buildCartItemRow(p, e.value);
                        }).toList(),
                      ),
              ),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: slate,
                  boxShadow: const [
                    BoxShadow(
                        color: Colors.black26,
                        blurRadius: 10,
                        offset: Offset(0, -5))
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("SUBTOTAL",
                            style:
                                TextStyle(color: labelColor, fontSize: 12)),
                        Text(
                            "₱${_calculateTotal().toStringAsFixed(2)}",
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 15),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: teal,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 50),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _cart.isEmpty ? null : _showReceipt,
                      child: const Text("CHECKOUT",
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.5)),
                    ),
                    if (_cart.isNotEmpty)
                      TextButton(
                        onPressed: () => setState(() => _cart.clear()),
                        child: const Text("Clear All",
                            style: TextStyle(
                                color: Colors.redAccent, fontSize: 12)),
                      )
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCartItemRow(Map<String, dynamic> p, double qty) {
    bool isDecimal = p['unit'] == 'kg' ||
        p['unit'] == 'g' ||
        p['unit'] == 'mg' ||
        p['unit'] == 'ml' ||
        p['unit'] == 'l';
    String displayQty =
        isDecimal ? qty.toStringAsFixed(2) : qty.toInt().toString();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p['name'],
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 14)),
                Text("$displayQty ${p['unit']} x ₱${p['price']}",
                    style:
                        const TextStyle(color: labelColor, fontSize: 12)),
              ],
            ),
          ),
          Text("₱${(qty * p['price']).toStringAsFixed(2)}",
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold)),
          const SizedBox(width: 10),
          InkWell(
            onTap: () => _updateCart(p['id'], isDecimal ? -0.1 : -1, p['stock']),
            child: const Icon(Icons.remove_circle_outline,
                color: Colors.redAccent, size: 18),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // FRAME 2: INVENTORY
  // ==========================================
  Widget _buildInventoryFrame() {
    return Column(
      children: [
        // Toolbar
        Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text("Inventory Database",
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold)),
              ElevatedButton.icon(
                onPressed: () => _showProductDialog(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text("ADD ITEM"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: teal,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
              )
            ],
          ),
        ),
        // Column Headers
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          color: slate,
          child: const Row(
            children: [
              SizedBox(
                  width: 60,
                  child: Text("ID",
                      style: TextStyle(
                          color: labelColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2))),
              Expanded(
                  flex: 3,
                  child: Text("PRODUCT NAME",
                      style: TextStyle(
                          color: labelColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2))),
              Expanded(
                  flex: 2,
                  child: Text("BARCODE",
                      style: TextStyle(
                          color: labelColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2))),
              Expanded(
                  flex: 1,
                  child: Text("PRICE",
                      style: TextStyle(
                          color: labelColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2))),
              Expanded(
                  flex: 1,
                  child: Text("STOCK",
                      style: TextStyle(
                          color: labelColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2))),
              Expanded(
                  flex: 2,
                  child: Text("SOLD BY",
                      style: TextStyle(
                          color: labelColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2))),
              SizedBox(width: 40),
            ],
          ),
        ),
        const Divider(color: slate, height: 1),
        Expanded(
          child: _products.isEmpty
              ? const Center(
                  child: Text(
                    "Database empty.\nClick Add Item to register a product.",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: labelColor),
                  ),
                )
              : ListView.builder(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  itemCount: _products.length,
                  itemBuilder: (ctx, i) {
                    final p = _products[i];
                    // Compute display ID: 1001, 1002...
                    int displayId = 1000 + (i + 1);

                    // Size display
                    String sizeStr = '';
                    if (p['size_value'] != null && p['size_value'] != 0) {
                      sizeStr =
                          '${p['size_value']}${p['size_unit'] ?? ''}';
                    }
                    String soldByStr = p['unit'];
                    if (sizeStr.isNotEmpty) soldByStr += ' ($sizeStr)';

                    String flavorStr = (p['flavor'] ?? '').isNotEmpty
                        ? ' · ${p['flavor']}'
                        : '';

                    // Stock warning color
                    Color stockColor = Colors.white;
                    if (p['stock'] <= 0) {
                      stockColor = Colors.redAccent;
                    } else if (p['stock'] <= 5) {
                      stockColor = Colors.orangeAccent;
                    }

                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: slate,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          // ID
                          SizedBox(
                            width: 60,
                            child: Text(
                              '$displayId',
                              style: const TextStyle(
                                  color: teal,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  fontFamily: 'monospace'),
                            ),
                          ),
                          // Name + Flavor
                          Expanded(
                            flex: 3,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p['name'],
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                        fontSize: 13)),
                                if (flavorStr.isNotEmpty)
                                  Text(
                                    p['flavor'],
                                    style: const TextStyle(
                                        color: labelColor, fontSize: 11),
                                  ),
                              ],
                            ),
                          ),
                          // Barcode
                          Expanded(
                            flex: 2,
                            child: Text(
                              (p['barcode'] ?? '—'),
                              style: const TextStyle(
                                  color: labelColor,
                                  fontSize: 12,
                                  fontFamily: 'monospace'),
                            ),
                          ),
                          // Price
                          Expanded(
                            flex: 1,
                            child: Text(
                              "₱${p['price'].toStringAsFixed(2)}",
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 13),
                            ),
                          ),
                          // Stock
                          Expanded(
                            flex: 1,
                            child: Text(
                              '${p['stock']}',
                              style: TextStyle(
                                  color: stockColor,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13),
                            ),
                          ),
                          // Sold By
                          Expanded(
                            flex: 2,
                            child: Text(
                              soldByStr,
                              style: const TextStyle(
                                  color: labelColor, fontSize: 12),
                            ),
                          ),
                          // Edit Button
                          SizedBox(
                            width: 40,
                            child: IconButton(
                              icon:
                                  const Icon(Icons.edit, color: labelColor, size: 18),
                              tooltip: "Edit Item",
                              onPressed: () =>
                                  _showProductDialog(product: p),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ==========================================
  // FRAME 3: REPORTS
  // ==========================================
  Widget _buildReportsFrame() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _db.getSalesReport(_reportPeriod),
      builder: (context, snapshot) {
        List<Map<String, dynamic>> reportData = snapshot.data ?? [];

        double totalRevenue = reportData.fold(0.0, (s, r) => s + (r['total'] as double));
        int totalTransactions = reportData.length;

        return Column(
          children: [
            // Header + period filter
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 15, 20, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text("Sales Reports",
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold)),
                  // Period selector tabs
                  Container(
                    decoration: BoxDecoration(
                      color: slate,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: ['Day', 'Week', 'Month', 'Year']
                          .map((period) {
                        bool active = _reportPeriod == period;
                        return GestureDetector(
                          onTap: () =>
                              setState(() => _reportPeriod = period),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: active ? teal : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              period,
                              style: TextStyle(
                                color: active ? Colors.white : labelColor,
                                fontWeight: active
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),

            // Summary cards
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(
                children: [
                  _buildSummaryCard(
                    "Total Revenue",
                    "₱${totalRevenue.toStringAsFixed(2)}",
                    Icons.payments_rounded,
                    teal,
                  ),
                  const SizedBox(width: 12),
                  _buildSummaryCard(
                    "Transactions",
                    "$totalTransactions",
                    Icons.receipt_long_rounded,
                    const Color(0xFF3A5A8A),
                  ),
                  const SizedBox(width: 12),
                  _buildSummaryCard(
                    "Avg. Per Sale",
                    totalTransactions > 0
                        ? "₱${(totalRevenue / totalTransactions).toStringAsFixed(2)}"
                        : "₱0.00",
                    Icons.trending_up_rounded,
                    const Color(0xFF6A3A8A),
                  ),
                ],
              ),
            ),

            // Bar Chart
            Expanded(
              child: reportData.isEmpty
                  ? const Center(
                      child: Text("No sales data for this period.",
                          style: TextStyle(color: labelColor)))
                  : Padding(
                      padding: const EdgeInsets.all(20),
                      child: _buildBarChart(reportData),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSummaryCard(
      String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: slate,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style:
                        const TextStyle(color: labelColor, fontSize: 11)),
                const SizedBox(height: 4),
                Text(value,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18)),
              ],
            )
          ],
        ),
      ),
    );
  }

  Widget _buildBarChart(List<Map<String, dynamic>> data) {
    if (data.isEmpty) return const SizedBox.shrink();

    double maxVal =
        data.map((d) => d['total'] as double).reduce((a, b) => a > b ? a : b);
    if (maxVal == 0) maxVal = 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Revenue by ${_reportPeriod == 'Day' ? 'Hour' : _reportPeriod == 'Week' ? 'Day' : _reportPeriod == 'Month' ? 'Day' : 'Month'}",
          style: const TextStyle(
              color: labelColor, fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              int barCount = data.length;
              double barWidth =
                  ((constraints.maxWidth - (barCount - 1) * 6) / barCount)
                      .clamp(20, 80);
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: barCount * (barWidth + 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: data.asMap().entries.map((entry) {
                      int idx = entry.key;
                      Map<String, dynamic> d = entry.value;
                      double ratio = (d['total'] as double) / maxVal;
                      double barH = ratio * (constraints.maxHeight - 60);

                      return Padding(
                        padding: EdgeInsets.only(
                            right: idx < data.length - 1 ? 6 : 0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              "₱${(d['total'] as double).toStringAsFixed(0)}",
                              style: const TextStyle(
                                  color: teal,
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            AnimatedContainer(
                              duration: Duration(
                                  milliseconds: 400 + idx * 50),
                              curve: Curves.easeOutCubic,
                              width: barWidth,
                              height: barH.clamp(4, constraints.maxHeight - 60),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    teal,
                                    teal.withOpacity(0.5),
                                  ],
                                ),
                                borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(6)),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: barWidth,
                              child: Text(
                                d['label'].toString(),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    color: labelColor, fontSize: 10),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ==========================================
  // FRAME 4: SETTINGS
  // ==========================================
  Widget _buildSettingsFrame() {
    return const Center(
      child: Text(
        "System Settings\n(Work In Progress)",
        textAlign: TextAlign.center,
        style: TextStyle(color: labelColor, fontSize: 16),
      ),
    );
  }

  // ==========================================
  // SIDEBAR ITEM
  // ==========================================
  Widget _buildSidebarItem(IconData icon, String title) {
    bool isActive = _activeMenu == title;
    Color activeColor = Colors.white;
    Color inactiveColor = _isSidebarOpen ? slate : labelColor;

    return InkWell(
      onTap: () => setState(() => _activeMenu = title),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        width: _isSidebarOpen ? 150 : 48,
        height: 48,
        padding:
            EdgeInsets.symmetric(horizontal: _isSidebarOpen ? 15 : 0),
        decoration: BoxDecoration(
          color: isActive ? teal : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isActive
              ? [
                  BoxShadow(
                      color: teal.withOpacity(0.4),
                      blurRadius: 8,
                      offset: const Offset(0, 4))
                ]
              : [],
        ),
        child: Row(
          mainAxisAlignment: _isSidebarOpen
              ? MainAxisAlignment.start
              : MainAxisAlignment.center,
          children: [
            Icon(icon,
                color: isActive ? activeColor : inactiveColor, size: 22),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 300),
              opacity: _isSidebarOpen ? 1.0 : 0.0,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutCubic,
                width: _isSidebarOpen ? 90 : 0,
                padding:
                    EdgeInsets.only(left: _isSidebarOpen ? 12 : 0),
                child: Text(
                  title.toUpperCase(),
                  style: TextStyle(
                    color: isActive ? activeColor : inactiveColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  softWrap: false,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Background Grid
class GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.015)
      ..strokeWidth = 1.0;
    for (double i = 0; i < size.width; i += 28) {
      canvas.drawLine(Offset(i, 0), Offset(i, size.height), paint);
    }
    for (double i = 0; i < size.height; i += 28) {
      canvas.drawLine(Offset(0, i), Offset(size.width, i), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}