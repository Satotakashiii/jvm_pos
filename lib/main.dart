import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'db_helper.dart';
import 'package:file_selector/file_selector.dart';
import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'login_screen.dart';
import 'package:collection/collection.dart';
import 'package:google_sign_in/google_sign_in.dart';

// --- Global Dynamic Theme System ---
ValueNotifier<bool> themeNotifier = ValueNotifier(true);

Color slate = const Color(0xFF1E2A3A);
Color slateDeep = const Color(0xFF19232F);
Color sidebarColor = const Color(0xFFE8EAED);
Color labelColor = const Color(0xFF8A9BB0);
Color textMain = Colors.white;

Color sidebarFg = const Color(0xFF1E2A3A);

const Color teal = Color(0xFF2A7A72);
const Color colorUtilities = Color(0xFF3A7BD5);
const Color colorRestocking = Color(0xFF2A7A72);
const Color colorPayroll = Color(0xFF8A4FD8);
const Color colorMisc = Color(0xFFD4823A);

void applyTheme(bool isDark) {
  themeNotifier.value = isDark;
  if (isDark) {
    slate        = const Color(0xFF1E2A3A);
    slateDeep    = const Color(0xFF19232F);
    sidebarColor = const Color(0xFF253347);
    labelColor   = const Color(0xFF8A9BB0);
    textMain     = Colors.white;
    sidebarFg    = Colors.white;
  } else {
    slate        = const Color(0xFFF1F5F9);
    slateDeep    = const Color(0xFFFFFFFF);
    sidebarColor = const Color(0xFFE2E8F0);
    labelColor   = const Color(0xFF64748B);
    textMain     = const Color(0xFF0F172A);
    sidebarFg    = const Color(0xFF1E293B);
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://ftrokbpugjblevfocxez.supabase.co',
    anonKey: 'sb_publishable_9Bg4-u76Y-kC1XHlzedsIg_MwSCSVnt',
  );
  runApp(const MiniMartApp());
}

// ────────────────────────────────────────────
// BARCODE GENERATOR  (EAN-13 compatible)
// ────────────────────────────────────────────
String generateEAN13(String prefix) {
  String p = prefix.replaceAll(RegExp(r'[^0-9]'), '');
  if (p.length > 12) p = p.substring(0, 12);
  final rand = Random();
  while (p.length < 12) {
    p += rand.nextInt(10).toString();
  }
  int sum = 0;
  for (int i = 0; i < 12; i++) {
    int d = int.parse(p[i]);
    sum += (i % 2 == 0) ? d : d * 3;
  }
  int check = (10 - (sum % 10)) % 10;
  return p + check.toString();
}

// ────────────────────────────────────────────
// NETWORK IMAGE HELPER
// Returns a widget that renders either a network image (URL),
// local file image, or a fallback icon.
// ────────────────────────────────────────────
Widget buildProductImage({
  required String? imagePath,
  double width = 40,
  double height = 40,
  BoxFit fit = BoxFit.cover,
  Widget? fallback,
}) {
  final placeholder = fallback ??
      const Icon(Icons.shopping_bag, color: teal, size: 20);

  if (imagePath == null || imagePath.isEmpty) return placeholder;

  // Network URL
  if (imagePath.startsWith('http')) {
    return Image.network(
      imagePath,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, __, ___) => placeholder,
      loadingBuilder: (_, child, progress) {
        if (progress == null) return child;
        return SizedBox(
          width: width,
          height: height,
          child: const Center(
              child: CircularProgressIndicator(strokeWidth: 1.5, color: teal)),
        );
      },
    );
  }

  // Local file (fallback for freshly picked but not yet uploaded)
  if (File(imagePath).existsSync()) {
    return Image.file(File(imagePath),
        width: width, height: height, fit: fit,
        errorBuilder: (_, __, ___) => placeholder);
  }

  return placeholder;
}

class MiniMartApp extends StatelessWidget {
  const MiniMartApp({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: themeNotifier,
      builder: (context, isDark, child) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'JVM POS',
          theme: ThemeData(
            scaffoldBackgroundColor: slate,
            colorScheme: ColorScheme.fromSeed(
              seedColor: teal,
              brightness: isDark ? Brightness.dark : Brightness.light,
            ),
            useMaterial3: true,
            fontFamily: 'Syne',
          ),
          home: StreamBuilder<AuthState>(
            stream: Supabase.instance.client.auth.onAuthStateChange,
            builder: (context, snapshot) {
              final session = Supabase.instance.client.auth.currentSession;
              if (session != null) {
                return const InteractivePosHome();
              } else {
                return const LoginScreen();
              }
            },
          ),
        );
      },
    );
  }
}

class InteractivePosHome extends StatefulWidget {
  const InteractivePosHome({super.key});
  @override
  State<InteractivePosHome> createState() => _InteractivePosHomeState();
}

class _InteractivePosHomeState extends State<InteractivePosHome>
    with WidgetsBindingObserver {
  final DBHelper _db = DBHelper();
  List<Map<String, dynamic>> _products =[];
  Map<int, double> _cart = {};

  bool _isSidebarOpen = false;
  String _activeMenu = 'Dashboard';
  bool _isMobileDrawerOpen = false;

  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  final _nameCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _stockCtrl = TextEditingController();
  final _barcodeCtrl = TextEditingController();
  final _barcodePrefixCtrl = TextEditingController();
  final _flavorCtrl = TextEditingController();
  final _sizeValueCtrl = TextEditingController();

  String _storeName = 'MINI MART';
  String? _storeLogoPath; // may be URL or local path
  final _storeNameCtrl = TextEditingController();

  String _reportPeriod = 'Day';
  int _expenseTabIndex = 0;
  // 0=Chart, 1=Transaction History in Reports
  int _reportTabIndex = 0;

  final List<Map<String, dynamic>> _menuItems =[
    {'icon': Icons.dashboard_rounded,   'label': 'Dashboard'},
    {'icon': Icons.inventory_2_rounded, 'label': 'Inventory'},
    {'icon': Icons.receipt_long_rounded,'label': 'Expenses'},
    {'icon': Icons.bar_chart_rounded,   'label': 'Reports'},
    {'icon': Icons.settings_rounded,    'label': 'Settings'},
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSettings();
    _refresh();
    _searchCtrl.addListener(
        () => setState(() => _searchQuery = _searchCtrl.text.toLowerCase()));
  }

  @override
    void didChangeAppLifecycleState(AppLifecycleState state) {
      if (state == AppLifecycleState.resumed) {
        _refresh();
      }
    }

  void _loadSettings() async {
    try {
      String? themeStr = await _db.getSetting('theme');
      bool isDark = themeStr == null || themeStr == 'dark';
      applyTheme(isDark);

      String? sName = await _db.getSetting('store_name');
      if (sName != null && sName.isNotEmpty) _storeName = sName;
      _storeNameCtrl.text = _storeName;

      String? sLogo = await _db.getSetting('store_logo');
      if (sLogo != null && sLogo.isNotEmpty) _storeLogoPath = sLogo;

      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('_loadSettings error: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchCtrl.dispose();
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _stockCtrl.dispose();
    _barcodeCtrl.dispose();
    _barcodePrefixCtrl.dispose();
    _flavorCtrl.dispose();
    _sizeValueCtrl.dispose();
    _storeNameCtrl.dispose();
    super.dispose();
  }

  void _refresh() async {
    try {
      final data = await _db.getProducts();
      if (mounted) setState(() => _products = data);
    } catch (e) {
      debugPrint('_refresh error: $e');
    }
  }

  // --- NEW LOGOUT METHOD ---
  Future<void> _performLogout() async {
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        await GoogleSignIn().signOut();
      }
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint('logout error: $e');
    }
  }

  bool _isPhone(BuildContext ctx) => MediaQuery.of(ctx).size.width < 600;
  bool _isTablet(BuildContext ctx) {
    final w = MediaQuery.of(ctx).size.width;
    return w >= 600 && w < 1024;
  }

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

  // ────────────────────────────────────────────
  // LOGO WIDGET (sidebar / header)
  // ────────────────────────────────────────────
  Widget _buildLogoWidget({double size = 28}) {
    if (_storeLogoPath == null || _storeLogoPath!.isEmpty) {
      return const SizedBox.shrink();
    }
    if (_storeLogoPath!.startsWith('http')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.network(
          _storeLogoPath!,
          height: size,
          width: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
      );
    }
    if (File(_storeLogoPath!).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.file(File(_storeLogoPath!),
            height: size, width: size, fit: BoxFit.cover),
      );
    }
    return const SizedBox.shrink();
  }

  // ── ITEM DETAIL DIALOG ──
  void _showItemDetail(Map<String, dynamic> p) {
    bool isDecimal = ['kg', 'g', 'mg', 'ml', 'l'].contains(p['unit']);

    String sizeDisplay = '';
    if (p['size_value'] != null && p['size_value'] != 0) {
      sizeDisplay = '${p['size_value']}${p['size_unit'] ?? ''}';
    }
    String flavorDisplay = (p['flavor'] ?? '').isNotEmpty ? p['flavor'] : '';
    bool lowStock  = p['stock'] > 0 && p['stock'] <= 5;
    bool outOfStock = p['stock'] <= 0;
    Color stockColor = outOfStock
        ? Colors.redAccent
        : lowStock
            ? Colors.orangeAccent
            : const Color(0xFF4ECBA0);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        double currentQty = _cart[p['id']] ?? 0.0;
        String displayQty = isDecimal
            ? currentQty.toStringAsFixed(2)
            : currentQty.toInt().toString();
        String displayStock = isDecimal
            ? (p['stock'] as num).toDouble().toStringAsFixed(2)
            : (p['stock'] as num).toDouble().toInt().toString();

        return Dialog(
          backgroundColor: slateDeep,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children:[
                Container(
                  width: double.infinity,
                  height: 160,
                  decoration: BoxDecoration(
                    color: teal.withOpacity(0.1),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                  ),
                  clipBehavior: Clip.hardEdge,
                  child: buildProductImage(
                    imagePath: p['image_path'] as String?,
                    width: double.infinity,
                    height: 160,
                    fit: BoxFit.contain,
                    fallback: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children:[
                        Icon(Icons.shopping_bag_rounded,
                            color: teal.withOpacity(0.5), size: 56),
                        const SizedBox(height: 6),
                        Text('No image',
                            style: TextStyle(
                                color: labelColor.withOpacity(0.5), fontSize: 12)),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p['name'],
                          style: TextStyle(
                              color: textMain,
                              fontWeight: FontWeight.w800,
                              fontSize: 20)),
                      if (flavorDisplay.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(flavorDisplay,
                              style: TextStyle(color: labelColor, fontSize: 13)),
                        ),
                      if (sizeDisplay.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(sizeDisplay,
                              style: TextStyle(color: labelColor, fontSize: 12)),
                        ),
                      const SizedBox(height: 14),
                      Row(
                        children:[
                          Expanded(
                            child: _detailChip(
                              label: 'PRICE',
                              value: '₱${(p['price'] as num).toDouble().toStringAsFixed(2)}',
                              color: teal,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _detailChip(
                              label: outOfStock
                                  ? 'OUT OF STOCK'
                                  : lowStock
                                      ? 'LOW STOCK'
                                      : 'IN STOCK',
                              value: '$displayStock ${p['unit']}',
                              color: stockColor,
                            ),
                          ),
                        ],
                      ),
                      if ((p['barcode'] ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: _detailChip(
                            label: 'BARCODE',
                            value: p['barcode'] as String,
                            color: labelColor,
                            icon: Icons.qr_code,
                          ),
                        ),
                      const SizedBox(height: 18),
                      if (!outOfStock) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children:[
                            IconButton(
                              icon: const Icon(Icons.remove_circle,
                                  color: Colors.redAccent, size: 32),
                              onPressed: currentQty <= 0
                                  ? null
                                  : () {
                                      _updateCart(p['id'], isDecimal ? -0.1 : -1,
                                          (p['stock'] as num).toDouble());
                                      setS(() {});
                                    },
                            ),
                            const SizedBox(width: 16),
                            Column(
                              children:[
                                Text(displayQty,
                                    style: TextStyle(
                                        color: textMain,
                                        fontSize: 30,
                                        fontWeight: FontWeight.bold)),
                                Text(p['unit'],
                                    style: TextStyle(
                                        color: labelColor, fontSize: 12)),
                              ],
                            ),
                            const SizedBox(width: 16),
                            IconButton(
                              icon: const Icon(Icons.add_circle,
                                  color: teal, size: 32),
                              onPressed: () {
                                _updateCart(p['id'], isDecimal ? 0.1 : 1,
                                    (p['stock'] as num).toDouble());
                                setS(() {});
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (currentQty > 0)
                          Text(
                            'Subtotal: ₱${(currentQty * (p['price'] as num).toDouble()).toStringAsFixed(2)}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: teal,
                                fontWeight: FontWeight.bold,
                                fontSize: 15),
                          ),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child:
                              Text('CLOSE', style: TextStyle(color: labelColor)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _detailChip({
    required String label,
    required String value,
    required Color color,
    IconData? icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children:[
          Text(label,
              style: TextStyle(
                  color: color,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2)),
          const SizedBox(height: 4),
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, color: textMain.withOpacity(0.7), size: 13),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Text(value,
                    style: TextStyle(
                        color: textMain,
                        fontWeight: FontWeight.bold,
                        fontSize: 13),
                    overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── PRODUCT DIALOG ──
  void _showProductDialog({Map<String, dynamic>? product}) {
    bool isEdit = product != null;
    final List<String> sizeUnits  = ['pcs', 'kg', 'g', 'mg', 'ml', 'l', 'pack', 'box'];
    final List<String> soldByUnits =['pcs', 'kg', 'g', 'mg', 'ml', 'l', 'pack', 'box'];

    String localSizeUnit = isEdit ? (product['size_unit'] ?? 'pcs') : 'pcs';
    String localUnit = isEdit ? product['unit'] : 'pcs';
    // May be a URL (existing) or a local path (freshly picked)
    String? localImagePath = isEdit ? (product['image_path'] as String?) : null;
    bool _isSaving = false;

    if (isEdit) {
      _nameCtrl.text         = product['name'];
      _priceCtrl.text        = product['price'].toString();
      _stockCtrl.text        = product['stock'].toString();
      _barcodeCtrl.text      = product['barcode'] ?? '';
      _flavorCtrl.text       = product['flavor'] ?? '';
      _sizeValueCtrl.text    = product['size_value']?.toString() ?? '';
      _barcodePrefixCtrl.clear();
    } else {
      _nameCtrl.clear(); _priceCtrl.clear(); _stockCtrl.clear();
      _barcodeCtrl.clear(); _barcodePrefixCtrl.clear();
      _flavorCtrl.clear(); _sizeValueCtrl.clear();
      localImagePath = null;
    }

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          InputDecoration curvyDecoration(String label, IconData icon) {
            return InputDecoration(
              labelText: label,
              labelStyle: TextStyle(color: labelColor, fontSize: 13),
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
                    style: TextStyle(
                        color: labelColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.5)),
              );

          Future<void> pickImage() async {
            String? selectedPath;
            try {
              const typeGroup = XTypeGroup(
                label: 'Images',
                extensions: ['jpg', 'jpeg', 'png', 'webp', 'gif'],
              );
              final file = await openFile(acceptedTypeGroups: [typeGroup]);
              if (file != null) selectedPath = file.path;
            } catch (e) {
              debugPrint('file_selector failed: $e');
            }
            if (selectedPath == null) {
              try {
                final result = await FilePicker.platform.pickFiles(
                  type: FileType.image,
                  dialogTitle: 'Select Product Image',
                );
                if (result != null && result.files.single.path != null) {
                  selectedPath = result.files.single.path;
                }
              } catch (e) {
                debugPrint('file_picker failed: $e');
              }
            }
            if (selectedPath != null) {
              setDialogState(() => localImagePath = selectedPath);
            } else {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Could not open file picker.'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              }
            }
          }

          // Preview: show local file if freshly picked, network image if URL
          Widget imagePreview() {
            if (localImagePath == null || localImagePath!.isEmpty) {
              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children:[
                  Icon(Icons.add_photo_alternate_rounded,
                      color: teal.withOpacity(0.6), size: 36),
                  const SizedBox(height: 6),
                  Text('Tap to add image',
                      style: TextStyle(color: labelColor, fontSize: 12)),
                ],
              );
            }
            return Stack(
              children:[
                Positioned.fill(
                  child: buildProductImage(
                    imagePath: localImagePath,
                    width: double.infinity,
                    height: 130,
                    fit: BoxFit.contain,
                  ),
                ),
                Align(
                  alignment: Alignment.bottomRight,
                  child: Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Container(
                      decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(6)),
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children:[
                          GestureDetector(
                            onTap: pickImage,
                            child: const Row(
                              children:[
                                Icon(Icons.edit, color: Colors.white, size: 12),
                                SizedBox(width: 4),
                                Text('Change',
                                    style: TextStyle(
                                        color: Colors.white, fontSize: 11)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          GestureDetector(
                            onTap: () =>
                                setDialogState(() => localImagePath = null),
                            child: const Row(
                              children:[
                                Icon(Icons.delete_outline,
                                    color: Colors.redAccent, size: 12),
                                SizedBox(width: 4),
                                Text('Remove',
                                    style: TextStyle(
                                        color: Colors.redAccent, fontSize: 11)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          }

          return AlertDialog(
            backgroundColor: slate,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(
                isEdit ? "Edit Product" : "Register New Product",
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: textMain,
                    fontWeight: FontWeight.bold,
                    fontSize: 16)),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children:[
                    sectionLabel("PRODUCT IMAGE"),
                    GestureDetector(
                      onTap: pickImage,
                      child: Container(
                        width: double.infinity,
                        height: 130,
                        decoration: BoxDecoration(
                          color: slateDeep,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: teal.withOpacity(0.35), width: 1.5),
                        ),
                        clipBehavior: Clip.hardEdge,
                        child: imagePreview(),
                      ),
                    ),

                    sectionLabel("BASIC INFO"),
                    TextField(
                        controller: _nameCtrl,
                        style: TextStyle(color: textMain),
                        decoration: curvyDecoration(
                            "Product Name *", Icons.label)),
                    const SizedBox(height: 10),
                    TextField(
                        controller: _flavorCtrl,
                        style: TextStyle(color: textMain),
                        decoration: curvyDecoration(
                            "Flavor / Variant (optional)",
                            Icons.local_offer)),

                    sectionLabel("BARCODE"),
                    Row(
                      children:[
                        Expanded(
                          child: TextField(
                            controller: _barcodePrefixCtrl,
                            style: TextStyle(color: textMain),
                            keyboardType: TextInputType.number,
                            inputFormatters:[
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(3),
                            ],
                            decoration: InputDecoration(
                              labelText: 'Prefix (1–3 digits)',
                              labelStyle: TextStyle(
                                  color: labelColor, fontSize: 13),
                              hintText: 'e.g. 890',
                              hintStyle: TextStyle(
                                  color: labelColor.withOpacity(0.5)),
                              prefixIcon: const Icon(Icons.tag,
                                  color: teal, size: 20),
                              filled: true,
                              fillColor: slateDeep,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide.none),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 13),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: () {
                            final generated =
                                generateEAN13(_barcodePrefixCtrl.text);
                            setDialogState(
                                () => _barcodeCtrl.text = generated);
                          },
                          icon: const Icon(Icons.generating_tokens, size: 16),
                          label: const Text('Generate',
                              style: TextStyle(fontSize: 12)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: teal,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 14),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                        controller: _barcodeCtrl,
                        style: TextStyle(
                            color: textMain, fontFamily: 'monospace'),
                        keyboardType: TextInputType.number,
                        inputFormatters:[
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(13),
                        ],
                        decoration: InputDecoration(
                          labelText: 'Barcode (EAN-13, auto or manual)',
                          labelStyle: TextStyle(
                              color: labelColor, fontSize: 13),
                          prefixIcon: const Icon(Icons.qr_code,
                              color: teal, size: 20),
                          filled: true,
                          fillColor: slateDeep,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12.0),
                              borderSide: BorderSide.none),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 13),
                          helperText:
                              'Enter prefix → tap Generate, or type manually',
                          helperStyle: TextStyle(
                              color: labelColor.withOpacity(0.7),
                              fontSize: 11),
                        )),

                    sectionLabel("SIZE / WEIGHT PER UNIT"),
                    Row(
                      children:[
                        Expanded(
                          child: TextField(
                              controller: _sizeValueCtrl,
                              style: TextStyle(color: textMain),
                              keyboardType: TextInputType.number,
                              decoration: curvyDecoration(
                                  "Amount (e.g. 250)", Icons.straighten)),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                              color: slateDeep,
                              borderRadius: BorderRadius.circular(12.0)),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: localSizeUnit,
                              dropdownColor: slateDeep,
                              style: TextStyle(color: textMain),
                              onChanged: (val) => setDialogState(
                                  () => localSizeUnit = val!),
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
                        style: TextStyle(color: textMain),
                        keyboardType: TextInputType.number,
                        decoration: curvyDecoration(
                            "Price per unit (₱) *", Icons.payments)),
                    const SizedBox(height: 10),
                    TextField(
                        controller: _stockCtrl,
                        style: TextStyle(color: textMain),
                        keyboardType: TextInputType.number,
                        decoration: curvyDecoration(
                            "Stock Quantity *", Icons.inventory)),
                    const SizedBox(height: 10),
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                          color: slateDeep,
                          borderRadius: BorderRadius.circular(12.0)),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: localUnit,
                          isExpanded: true,
                          dropdownColor: slateDeep,
                          style: TextStyle(color: textMain),
                          onChanged: (val) =>
                              setDialogState(() => localUnit = val!),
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
            actions:[
              if (isEdit)
                TextButton(
                  onPressed: () async {
                    try {
                      await _db.deleteProduct(product['id']);
                    } catch (e) {
                      debugPrint('deleteProduct dialog error: $e');
                    }
                    if (context.mounted) Navigator.pop(context);
                    _refresh();
                  },
                  child: const Text("DELETE",
                      style: TextStyle(color: Colors.redAccent)),
                )
              else
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text("Cancel",
                        style: TextStyle(color: labelColor))),
              StatefulBuilder(builder: (ctx2, setSave) {
                return ElevatedButton(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: teal,
                      foregroundColor: Colors.white),
                  onPressed: _isSaving
                      ? null
                      : () async {
                          if (_nameCtrl.text.isEmpty ||
                              _priceCtrl.text.isEmpty ||
                              _stockCtrl.text.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content:
                                        Text("Fill in required fields (*)"),
                                    backgroundColor: Colors.redAccent));
                            return;
                          }
                          setSave(() => _isSaving = true);
                          try {
                            if (isEdit) {
                              await _db.updateProduct(
                                product['id'],
                                _nameCtrl.text,
                                double.parse(_priceCtrl.text),
                                double.parse(_stockCtrl.text),
                                localUnit,
                                barcode: _barcodeCtrl.text.isNotEmpty
                                    ? _barcodeCtrl.text
                                    : null,
                                flavor: _flavorCtrl.text.isNotEmpty
                                    ? _flavorCtrl.text
                                    : null,
                                sizeValue: _sizeValueCtrl.text.isNotEmpty
                                    ? double.tryParse(_sizeValueCtrl.text)
                                    : null,
                                sizeUnit: localSizeUnit,
                                imagePath: localImagePath,
                              );
                            } else {
                              await _db.addProduct(
                                _nameCtrl.text,
                                double.parse(_priceCtrl.text),
                                double.parse(_stockCtrl.text),
                                localUnit,
                                barcode: _barcodeCtrl.text.isNotEmpty
                                    ? _barcodeCtrl.text
                                    : null,
                                flavor: _flavorCtrl.text.isNotEmpty
                                    ? _flavorCtrl.text
                                    : null,
                                sizeValue: _sizeValueCtrl.text.isNotEmpty
                                    ? double.tryParse(_sizeValueCtrl.text)
                                    : null,
                                sizeUnit: localSizeUnit,
                                imagePath: localImagePath,
                              );
                            }
                          } catch (e) {
                            debugPrint('save product error: $e');
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                    content: Text('Error saving product: $e'),
                                    backgroundColor: Colors.redAccent),
                              );
                            }
                          } finally {
                            if (context.mounted) {
                              setSave(() => _isSaving = false);
                              Navigator.pop(context);
                            }
                          }
                          _refresh();
                        },
                  child: _isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : Text(isEdit ? "UPDATE" : "SAVE"),
                );
              }),
            ],
          );
        },
      ),
    );
  }

  // ── CHECKOUT ──
  void _showReceipt(BuildContext context) {
    double total = _calculateTotal();
    TextEditingController cashCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        double cash = double.tryParse(cashCtrl.text) ?? 0;
        double change = cash - total;

        return Dialog(
          backgroundColor: slateDeep,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 380,
              maxHeight: MediaQuery.of(ctx).size.height * 0.82,
            ),
            child: Column(
              children:[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                  decoration: BoxDecoration(
                    color: slate,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(20)),
                  ),
                  child: Row(
                    children:[
                      const Icon(Icons.receipt_long_rounded,
                          color: teal, size: 20),
                      const SizedBox(width: 10),
                      Text("CHECKOUT",
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: textMain,
                              letterSpacing: 2)),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    children: _cart.entries.map((e) {
                      final p = _products
                          .firstWhere((prod) => prod['id'] == e.key);
                      String displayQty =
                          (['pcs', 'pack', 'box'].contains(p['unit']))
                              ? e.value.toInt().toString()
                              : e.value.toStringAsFixed(2);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children:[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p['name'],
                                      style: TextStyle(
                                          color: textMain,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600)),
                                  Text(
                                      "$displayQty ${p['unit']} @ ₱${p['price'].toStringAsFixed(2)}",
                                      style: TextStyle(
                                          color: labelColor, fontSize: 11)),
                                ],
                              ),
                            ),
                            Text(
                                "₱${(e.value * p['price']).toStringAsFixed(2)}",
                                style: const TextStyle(
                                    color: teal,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13)),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: slate,
                    borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(20)),
                  ),
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children:[
                          Text("TOTAL",
                              style: TextStyle(
                                  color: labelColor, fontSize: 12)),
                          Text("₱${total.toStringAsFixed(2)}",
                              style: TextStyle(
                                  color: textMain,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 20)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: cashCtrl,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: textMain),
                        onChanged: (_) => setS(() {}),
                        decoration: InputDecoration(
                          labelText: "Cash Tendered",
                          labelStyle: TextStyle(color: labelColor),
                          prefixIcon:
                              const Icon(Icons.money, color: teal),
                          filled: true,
                          fillColor: slateDeep,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                        ),
                      ),
                      if (cash > 0) ...[
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children:[
                            Text("Change",
                                style: TextStyle(
                                    color: labelColor, fontSize: 13)),
                            Text(
                              "₱${change >= 0 ? change.toStringAsFixed(2) : '—'}",
                              style: TextStyle(
                                  color: change >= 0
                                      ? teal
                                      : Colors.redAccent,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children:[
                          Expanded(
                            child: TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: Text("Cancel",
                                  style: TextStyle(color: labelColor)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: teal,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(12)),
                                padding: const EdgeInsets.symmetric(
                                    vertical: 14),
                              ),
                              onPressed: () {
                                if (cash < total) {
                                  ScaffoldMessenger.of(context)
                                      .showSnackBar(const SnackBar(
                                          content:
                                              Text("Insufficient cash!"),
                                          backgroundColor:
                                              Colors.redAccent));
                                  return;
                                }
                                Navigator.pop(ctx);
                                _completeSale(total, cash);
                              },
                              child: const Text("FINALIZE SALE",
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 1.5)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  void _completeSale(double total, double cash) async {
    List<Map<String, dynamic>> saleItems =[];
    final db = DBHelper();

    for (var e in _cart.entries) {
      final p = _products.firstWhereOrNull((prod) => prod['id'] == e.key);
      if (p != null) {
        double currentStock = (p['stock'] as num).toDouble();
        double newStock = currentStock - e.value;
        await db.updateStock(p['id'], newStock);
        saleItems.add({
          'name': p['name'],
          'qty': e.value,
          'unit': p['unit'],
          'price': (p['price'] as num).toDouble(),
          'subtotal': e.value * (p['price'] as num).toDouble(),
        });
      }
    }

    double change = cash - total;
    await db.recordSale(
        total, change, DateTime.now().toIso8601String(), saleItems);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        insetPadding:
            const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 340,
            maxHeight: MediaQuery.of(ctx).size.height * 0.75,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children:[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: const BoxDecoration(
                  color: teal,
                  borderRadius:
                      BorderRadius.vertical(top: Radius.circular(15)),
                ),
                child: Column(
                  children:[
                    Text("$_storeName GROCERY",
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: Colors.white,
                            letterSpacing: 1.5)),
                    const Text("Official Receipt",
                        style: TextStyle(
                            fontSize: 11, color: Colors.white70)),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                  child: Column(
                    children: saleItems.map((item) {
                      String qtyDisplay =
                          (['pcs', 'pack', 'box'].contains(item['unit']))
                              ? (item['qty'] as double).toInt().toString()
                              : (item['qty'] as double).toStringAsFixed(2);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          mainAxisAlignment:
                              MainAxisAlignment.spaceBetween,
                          children:[
                            Expanded(
                              child: Text(
                                  "${item['name']} x$qtyDisplay",
                                  style: const TextStyle(
                                      color: Colors.black87,
                                      fontSize: 12)),
                            ),
                            Text(
                                "₱${item['subtotal'].toStringAsFixed(2)}",
                                style: const TextStyle(
                                    color: Colors.black87,
                                    fontSize: 12)),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children:[
                    Divider(color: sidebarFg.withOpacity(0.12)),
                    _receiptRow("Total",
                        "₱${total.toStringAsFixed(2)}",
                        bold: true),
                    const SizedBox(height: 3),
                    _receiptRow("Cash", "₱${cash.toStringAsFixed(2)}"),
                    Divider(color: sidebarFg.withOpacity(0.12)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children:[
                        const Text("CHANGE",
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                                fontSize: 14)),
                        Text("₱${change.toStringAsFixed(2)}",
                            style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: teal)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF19232F),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(10))),
                        onPressed: () {
                          Navigator.pop(ctx);
                          setState(() => _cart.clear());
                          _refresh();
                        },
                        child: const Text("DONE"),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _receiptRow(String label, String value, {bool bold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children:[
        Text(label,
            style: TextStyle(
                color: Colors.black87,
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                fontSize: 13)),
        Text(value,
            style: TextStyle(
                color: Colors.black87,
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                fontSize: 13)),
      ],
    );
  }

  // ────────────────────────────────────────────────────
  // MAIN LAYOUT
  // ────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    if (_isPhone(context)) return _buildMobileLayout(context);
    return _buildDesktopLayout(context);
  }

  Widget _buildMobileLayout(BuildContext context) {
    return Scaffold(
      backgroundColor: slate,
      body: Stack(
        children:[
          Positioned.fill(
              child: CustomPaint(
                  painter: GridPainter(textMain.withOpacity(0.015)))),
          SafeArea(
            child: Column(
              children:[
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
                  child: Row(
                    children:[
                      IconButton(
                        icon: Icon(Icons.menu, color: textMain, size: 22),
                        onPressed: () =>
                            setState(() => _isMobileDrawerOpen = true),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(_activeMenu.toUpperCase(),
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: textMain,
                                letterSpacing: 1)),
                      ),
                      if (_activeMenu == 'Dashboard' && _cart.isNotEmpty)
                        GestureDetector(
                          onTap: () => _showReceipt(context),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: teal,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children:[
                                const Icon(Icons.shopping_cart,
                                    color: Colors.white, size: 16),
                                const SizedBox(width: 4),
                                Text('${_cart.length}',
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13)),
                                const SizedBox(width: 6),
                                Text(
                                    '₱${_calculateTotal().toStringAsFixed(0)}',
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    decoration: BoxDecoration(
                      color: slateDeep.withOpacity(0.5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: slateDeep, width: 2),
                    ),
                    clipBehavior: Clip.hardEdge,
                    child: _buildActiveWindowFrame(),
                  ),
                ),
              ],
            ),
          ),
          if (_isMobileDrawerOpen) ...[
            GestureDetector(
              onTap: () => setState(() => _isMobileDrawerOpen = false),
              child: Container(color: Colors.black54),
            ),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 250,
              child: Material(
                color: sidebarColor,
                elevation: 16,
                child: SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children:[
                      Padding(
                        padding:
                            const EdgeInsets.fromLTRB(20, 20, 20, 16),
                        child: Row(
                          children:[
                            if (_storeLogoPath != null &&
                                _storeLogoPath!.isNotEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.only(right: 12),
                                child: _buildLogoWidget(size: 28),
                              ),
                            Expanded(
                              child: Text(
                                  _storeName.toUpperCase(),
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                      color: sidebarFg,
                                      letterSpacing: 1)),
                            ),
                          ],
                        ),
                      ),
                      Divider(color: sidebarFg.withOpacity(0.12)),
                      const SizedBox(height: 8),
                      ..._menuItems.map((item) => _buildMobileDrawerItem(
                          item['icon'] as IconData,
                          item['label'] as String)),
                      
                      // --- NEW LOGOUT BUTTON FOR MOBILE DRAWER ---
                      const Spacer(),
                      Divider(color: sidebarFg.withOpacity(0.12)),
                      ListTile(
                        leading: const Icon(Icons.logout, color: Colors.redAccent, size: 22),
                        title: const Text("Logout",
                            style: TextStyle(
                                color: Colors.redAccent,
                                fontWeight: FontWeight.bold,
                                fontSize: 14)),
                        onTap: _performLogout,
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMobileDrawerItem(IconData icon, String title) {
    bool isActive = _activeMenu == title;
    return ListTile(
      leading:
          Icon(icon, color: isActive ? teal : sidebarFg, size: 22),
      title: Text(title,
          style: TextStyle(
              color: isActive ? teal : sidebarFg,
              fontWeight:
                  isActive ? FontWeight.bold : FontWeight.normal,
              fontSize: 14)),
      tileColor:
          isActive ? teal.withOpacity(0.12) : Colors.transparent,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      onTap: () {
        setState(() {
          _activeMenu = title;
          _isMobileDrawerOpen = false;
        });
      },
    );
  }

  Widget _buildDesktopLayout(BuildContext context) {
    return Scaffold(
      body: Stack(
        children:[
          Positioned.fill(
              child: CustomPaint(
                  painter: GridPainter(textMain.withOpacity(0.015)))),
          Row(
            children:[
              AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutCubic,
                width: _isSidebarOpen ? 180 : 72,
              ),
              Expanded(
                child: SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children:[
                      Padding(
                        padding: const EdgeInsets.only(
                            top: 20, left: 30, right: 30, bottom: 10),
                        child: Row(
                          children:[
                            if (_storeLogoPath != null &&
                                _storeLogoPath!.isNotEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.only(right: 14),
                                child: _buildLogoWidget(size: 36),
                              ),
                            Expanded(
                              child: Text("$_storeName ",
                                  style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: textMain,
                                      letterSpacing: -0.5)),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.only(
                              left: 30, right: 30, bottom: 30),
                          decoration: BoxDecoration(
                            color: slateDeep.withOpacity(0.5),
                            borderRadius: BorderRadius.circular(15),
                            border:
                                Border.all(color: slateDeep, width: 2),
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
          AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutCubic,
            width: _isSidebarOpen ? 180 : 72,
            height: double.infinity,
            decoration: BoxDecoration(
              color: _isSidebarOpen ? sidebarColor : Colors.transparent,
              boxShadow: _isSidebarOpen
                  ?[
                      BoxShadow(
                          color: themeNotifier.value
                              ? Colors.black45
                              : Colors.black12,
                          blurRadius: 20,
                          offset: const Offset(4, 0))
                    ]
                  :[],
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutCubic,
            top: 60,
            left: 15,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children:[
                ..._menuItems.map((item) {
                  bool isActive = _activeMenu == item['label'];
                  if (!_isSidebarOpen && !isActive) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 15),
                    child: _buildSidebarItem(
                        item['icon'] as IconData,
                        item['label'] as String),
                  );
                }),
                // --- NEW LOGOUT BUTTON FOR DESKTOP SIDEBAR ---
                Padding(
                  padding: const EdgeInsets.only(top: 15, bottom: 15),
                  child: _buildLogoutSidebarItem(),
                ),
              ],
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutCubic,
            bottom: 30,
            left: _isSidebarOpen ? 125 : 12,
            child: InkWell(
              onTap: () =>
                  setState(() => _isSidebarOpen = !_isSidebarOpen),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _isSidebarOpen ? sidebarColor : slate,
                  shape: BoxShape.circle,
                  boxShadow: const[
                    BoxShadow(
                        color: Colors.black26,
                        blurRadius: 10,
                        offset: Offset(0, 4))
                  ],
                  border: Border.all(
                      color: teal.withOpacity(0.35), width: 1),
                ),
                child: Icon(
                  _isSidebarOpen
                      ? Icons.arrow_back_ios_new
                      : Icons.menu,
                  color: sidebarFg,
                  size: 18,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveWindowFrame() {
    switch (_activeMenu) {
      case 'Inventory':
        return _buildInventoryFrame();
      case 'Expenses':
        return _buildExpensesFrame();
      case 'Reports':
        return _buildReportsFrame();
      case 'Settings':
        return _buildSettingsFrame();
      case 'Dashboard':
      default:
        return _buildDashboardFrame();
    }
  }

  // ────────────────────────────────────────────
  // FRAME 1: DASHBOARD / POS
  // ────────────────────────────────────────────
  Widget _buildDashboardFrame() {
    final isPhone = _isPhone(context);
    final filtered = _products.where((p) {
      if (_searchQuery.isEmpty) return true;
      final nameMatch =
          p['name'].toString().toLowerCase().contains(_searchQuery);
      final barcodeMatch =
          (p['barcode'] ?? '').toString().toLowerCase().contains(_searchQuery);
      return nameMatch || barcodeMatch;
    }).toList();

    Widget productList = Column(
      children:[
        Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: TextField(
            controller: _searchCtrl,
            style: TextStyle(color: textMain),
            decoration: InputDecoration(
              hintText: "Search by name or barcode...",
              hintStyle: TextStyle(color: labelColor.withOpacity(0.6)),
              prefixIcon:
                  const Icon(Icons.search, color: teal, size: 22),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: Icon(Icons.clear, color: labelColor, size: 18),
                      onPressed: () => _searchCtrl.clear(),
                    )
                  : null,
              filled: true,
              fillColor: slate,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    _products.isEmpty
                        ? "No products.\nGo to Inventory to add items."
                        : "No results for \"$_searchQuery\"",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: labelColor),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final p = filtered[i];
                    double qty = _cart[p['id']] ?? 0.0;
                    bool isDecimal =
                        ['kg', 'g', 'mg', 'ml', 'l'].contains(p['unit']);
                    String displayQty = isDecimal
                        ? qty.toStringAsFixed(2)
                        : qty.toInt().toString();

                    String sizeDisplay = '';
                    if (p['size_value'] != null && p['size_value'] != 0) {
                      sizeDisplay =
                          ' · ${p['size_value']}${p['size_unit'] ?? ''}';
                    }
                    if ((p['flavor'] ?? '').isNotEmpty) {
                      sizeDisplay += ' · ${p['flavor']}';
                    }

                    bool lowStock = p['stock'] > 0 && p['stock'] <= 5;
                    bool outOfStock = p['stock'] <= 0;

                    return GestureDetector(
                      onTap: () => _showItemDetail(p),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: slate.withOpacity(0.5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: qty > 0
                                  ? teal.withOpacity(0.5)
                                  : Colors.transparent),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 2),
                          leading: Stack(
                            clipBehavior: Clip.none,
                            children:[
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: teal.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                clipBehavior: Clip.hardEdge,
                                child: buildProductImage(
                                  imagePath: p['image_path'] as String?,
                                  width: 40,
                                  height: 40,
                                  fit: BoxFit.cover,
                                  fallback: const Icon(Icons.shopping_bag,
                                      color: teal, size: 20),
                                ),
                              ),
                              if (lowStock || outOfStock)
                                Positioned(
                                  top: -4,
                                  right: -4,
                                  child: Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: outOfStock
                                          ? Colors.redAccent
                                          : Colors.orangeAccent,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          title: Text(p['name'],
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: textMain,
                                  fontSize: 13)),
                          subtitle: Text(
                            "₱${p['price']} / ${p['unit']}$sizeDisplay",
                            style:
                                TextStyle(color: labelColor, fontSize: 11),
                          ),
                          trailing: outOfStock
                              ? const Text("OUT",
                                  style: TextStyle(
                                      color: Colors.redAccent,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold))
                              : Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children:[
                                    if (qty > 0) ...[
                                      Text(displayQty,
                                          style: const TextStyle(
                                              color: teal,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14)),
                                      const SizedBox(width: 4),
                                      GestureDetector(
                                        onTap: () => _updateCart(
                                            p['id'],
                                            isDecimal ? -0.1 : -1,
                                            (p['stock'] as num).toDouble()),
                                        child: const Icon(
                                            Icons.remove_circle,
                                            color: Colors.redAccent,
                                            size: 24),
                                      ),
                                      const SizedBox(width: 2),
                                    ],
                                    GestureDetector(
                                      onTap: () => _updateCart(
                                          p['id'],
                                          isDecimal ? 0.1 : 1,
                                          (p['stock'] as num).toDouble()),
                                      child: const Icon(Icons.add_circle,
                                          color: teal, size: 28),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );

    if (isPhone) return productList;

    return Row(
      children:[
        Expanded(flex: 3, child: productList),
        Container(width: 2, color: slateDeep),
        SizedBox(
          width: _isTablet(context) ? 260 : 320,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children:[
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 14),
                child: Text("ORDER TRACK",
                    style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: textMain,
                        letterSpacing: 2,
                        fontSize: 14)),
              ),
              Expanded(
                child: _cart.isEmpty
                    ? Center(
                        child: Text("Cart is empty",
                            style: TextStyle(
                                color: labelColor.withOpacity(0.5))))
                    : ListView(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 12),
                        children: _cart.entries.map((e) {
                          final p = _products.firstWhere(
                              (prod) => prod['id'] == e.key);
                          return _buildCartItemRow(p, e.value);
                        }).toList(),
                      ),
              ),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: slate,
                  boxShadow: const[
                    BoxShadow(
                        color: Colors.black12,
                        blurRadius: 10,
                        offset: Offset(0, -5))
                  ],
                ),
                child: Column(
                  children:[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children:[
                        Text("SUBTOTAL",
                            style: TextStyle(
                                color: labelColor, fontSize: 11)),
                        Text(
                            "₱${_calculateTotal().toStringAsFixed(2)}",
                            style: TextStyle(
                                color: textMain,
                                fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: teal,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 46),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _cart.isEmpty
                          ? null
                          : () => _showReceipt(context),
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
    bool isDecimal = ['kg', 'g', 'mg', 'ml', 'l'].contains(p['unit']);
    String displayQty =
        isDecimal ? qty.toStringAsFixed(2) : qty.toInt().toString();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        children:[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p['name'],
                    style: TextStyle(
                        color: textMain,
                        fontWeight: FontWeight.w600,
                        fontSize: 13)),
                Text("$displayQty ${p['unit']} x ₱${p['price']}",
                    style: TextStyle(color: labelColor, fontSize: 11)),
              ],
            ),
          ),
          Text("₱${(qty * p['price']).toStringAsFixed(2)}",
              style: TextStyle(
                  color: textMain,
                  fontWeight: FontWeight.bold,
                  fontSize: 12)),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => _updateCart(p['id'], isDecimal ? -0.1 : -1,
                (p['stock'] as num).toDouble()),
            child: const Icon(Icons.remove_circle_outline,
                color: Colors.redAccent, size: 18),
          ),
        ],
      ),
    );
  }

  // ────────────────────────────────────────────
  // FRAME 2: INVENTORY
  // ────────────────────────────────────────────
  Widget _buildInventoryFrame() {
    return Column(
      children:[
        Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children:[
              Text("Inventory Database",
                  style: TextStyle(
                      color: textMain,
                      fontSize: 15,
                      fontWeight: FontWeight.bold)),
              ElevatedButton.icon(
                onPressed: () => _showProductDialog(),
                icon: const Icon(Icons.add, size: 16),
                label:
                    const Text("ADD ITEM", style: TextStyle(fontSize: 12)),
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
        Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: slate,
          child: Row(
            children:[
              SizedBox(
                  width: 50,
                  child: Text("ID",
                      style: TextStyle(
                          color: labelColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2))),
              const SizedBox(width: 40),
              Expanded(
                  flex: 3,
                  child: Text("PRODUCT",
                      style: TextStyle(
                          color: labelColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2))),
              Expanded(
                  flex: 2,
                  child: Text("BARCODE",
                      style: TextStyle(
                          color: labelColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2))),
              Expanded(
                  flex: 1,
                  child: Text("PRICE",
                      style: TextStyle(
                          color: labelColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2))),
              Expanded(
                  flex: 1,
                  child: Text("STOCK",
                      style: TextStyle(
                          color: labelColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2))),
              const SizedBox(width: 36),
            ],
          ),
        ),
        Divider(color: slate, height: 1),
        Expanded(
          child: _products.isEmpty
              ? Center(
                  child: Text(
                    "Database empty.\nClick Add Item to register a product.",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: labelColor),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 8),
                  itemCount: _products.length,
                  itemBuilder: (ctx, i) {
                    final p = _products[i];
                    int displayId = 1000 + (i + 1);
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

                    Color stockColor = textMain;
                    if (p['stock'] <= 0) {
                      stockColor = Colors.redAccent;
                    } else if (p['stock'] <= 5) {
                      stockColor = Colors.orangeAccent;
                    }

                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: slate,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children:[
                          SizedBox(
                            width: 50,
                            child: Text('$displayId',
                                style: const TextStyle(
                                    color: teal,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    fontFamily: 'monospace')),
                          ),
                          Container(
                            width: 32,
                            height: 32,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: teal.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            clipBehavior: Clip.hardEdge,
                            child: buildProductImage(
                              imagePath: p['image_path'] as String?,
                              width: 32,
                              height: 32,
                              fit: BoxFit.cover,
                              fallback: const Icon(Icons.shopping_bag,
                                  color: teal, size: 16),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children:[
                                Text(p['name'],
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: textMain,
                                        fontSize: 12)),
                                if (flavorStr.isNotEmpty)
                                  Text(p['flavor'],
                                      style: TextStyle(
                                          color: labelColor, fontSize: 10)),
                                Text(soldByStr,
                                    style: TextStyle(
                                        color: labelColor, fontSize: 10)),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(p['barcode'] ?? '—',
                                style: TextStyle(
                                    color: labelColor,
                                    fontSize: 11,
                                    fontFamily: 'monospace'),
                                overflow: TextOverflow.ellipsis),
                          ),
                          Expanded(
                            flex: 1,
                            child: Text(
                                "₱${(p['price'] as num).toDouble().toStringAsFixed(2)}",
                                style:
                                    TextStyle(color: textMain, fontSize: 12)),
                          ),
                          Expanded(
                            flex: 1,
                            child: Text('${p['stock']}',
                                style: TextStyle(
                                    color: stockColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12)),
                          ),
                          SizedBox(
                            width: 36,
                            child: IconButton(
                              icon: Icon(Icons.edit,
                                  color: labelColor, size: 16),
                              tooltip: "Edit",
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

  // ────────────────────────────────────────────
  // FRAME 3: EXPENSES
  // ────────────────────────────────────────────
  static const List<Map<String, dynamic>> _expenseTabs =[
    {'label': 'Overview',    'icon': Icons.pie_chart_rounded,       'category': null},
    {'label': 'Utilities',   'icon': Icons.bolt_rounded,            'category': 'utilities',    'color': colorUtilities,   'hint': 'e.g. Electricity, Water, Internet'},
    {'label': 'Restocking',  'icon': Icons.local_shipping_rounded,  'category': 'restocking',   'color': colorRestocking,  'hint': 'e.g. Coca-Cola restock, Rice supply'},
    {'label': 'Payroll',     'icon': Icons.people_rounded,          'category': 'payroll',      'color': colorPayroll,     'hint': 'e.g. Staff salary, Overtime'},
    {'label': 'Misc',        'icon': Icons.more_horiz_rounded,      'category': 'miscellaneous','color': colorMisc,        'hint': 'e.g. Cleaning supplies, Equipment'},
    {'label': 'History',     'icon': Icons.history_rounded,         'category': 'history'},
  ];

  Widget _buildExpensesFrame() {
    return Column(
      children:[
        Container(
          color: slate,
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: List.generate(_expenseTabs.length, (i) {
              final tab = _expenseTabs[i];
              bool isActive = _expenseTabIndex == i;
              Color activeColor = i == 0
                  ? teal
                  : i == _expenseTabs.length - 1
                      ? const Color(0xFF4A90D9)
                      : (tab['color'] as Color? ?? teal);
              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _expenseTabIndex = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.symmetric(
                        vertical: 8, horizontal: 4),
                    decoration: BoxDecoration(
                      color: isActive
                          ? activeColor.withOpacity(0.18)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isActive
                            ? activeColor.withOpacity(0.6)
                            : Colors.transparent,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(tab['icon'] as IconData,
                            color: isActive ? activeColor : labelColor,
                            size: 16),
                        const SizedBox(height: 3),
                        Text(tab['label'] as String,
                            style: TextStyle(
                                color:
                                    isActive ? activeColor : labelColor,
                                fontSize: 9,
                                fontWeight: isActive
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                letterSpacing: 0.5)),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
        Divider(height: 1, color: slateDeep),
        Expanded(
          child: _expenseTabIndex == 0
              ? _buildExpensesOverviewTab()
              : _expenseTabIndex == _expenseTabs.length - 1
                  ? _buildExpenseHistoryTab()
                  : _buildExpenseCategoryTab(
                      _expenseTabs[_expenseTabIndex]),
        ),
      ],
    );
  }

  // ── Expense History Tab ──
  Widget _buildExpenseHistoryTab() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _db.getExpenses(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: teal));
        }
        if (snapshot.hasError) {
          return Center(
              child: Text('Error loading expenses',
                  style: TextStyle(color: labelColor)));
        }
        final entries = snapshot.data ??[];
        if (entries.isEmpty) {
          return Center(
              child: Text('No expense entries yet.',
                  style: TextStyle(color: labelColor)));
        }

        // Group by date
        Map<String, List<Map<String, dynamic>>> grouped = {};
        for (final e in entries) {
          final dateKey = _formatDate(e['date'] as String? ?? '');
          grouped.putIfAbsent(dateKey, () =>[]).add(e);
        }

        final dateKeys = grouped.keys.toList();

        return ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: dateKeys.length,
          itemBuilder: (ctx, di) {
            final dateKey = dateKeys[di];
            final dayEntries = grouped[dateKey]!;
            double dayTotal = dayEntries.fold(
                0.0, (s, e) => s + (e['amount'] as num).toDouble());

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children:[
                Padding(
                  padding: const EdgeInsets.only(bottom: 8, top: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children:[
                      Text(dateKey,
                          style: TextStyle(
                              color: labelColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1)),
                      Text('₱${dayTotal.toStringAsFixed(2)}',
                          style: TextStyle(
                              color: labelColor,
                              fontSize: 11,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                ...dayEntries.map((e) {
                  final cat = e['category'] as String;
                  Color catColor = _categoryColor(cat);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: slate,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: catColor.withOpacity(0.15)),
                    ),
                    child: Row(
                      children:[
                        Container(
                          width: 4,
                          height: 36,
                          decoration: BoxDecoration(
                            color: catColor,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(e['description'] as String,
                                  style: TextStyle(
                                      color: textMain,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12)),
                              Row(
                                children:[
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: catColor.withOpacity(0.15),
                                      borderRadius:
                                          BorderRadius.circular(4),
                                    ),
                                    child: Text(cat,
                                        style: TextStyle(
                                            color: catColor,
                                            fontSize: 9,
                                            fontWeight:
                                                FontWeight.w700)),
                                  ),
                                  if ((e['note'] ?? '').isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(e['note'] as String,
                                          style: TextStyle(
                                              color: labelColor,
                                              fontSize: 10),
                                          overflow:
                                              TextOverflow.ellipsis),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        Text(
                          "₱${(e['amount'] as num).toDouble().toStringAsFixed(2)}",
                          style: TextStyle(
                              color: catColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 13),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 8),
              ],
            );
          },
        );
      },
    );
  }

  Color _categoryColor(String cat) {
    switch (cat) {
      case 'utilities':    return colorUtilities;
      case 'restocking':   return colorRestocking;
      case 'payroll':      return colorPayroll;
      case 'miscellaneous': return colorMisc;
      default:             return labelColor;
    }
  }

  Widget _buildExpensesOverviewTab() {
    return FutureBuilder<Map<String, double>>(
      future: _db.getExpenseTotalsByCategory('Month'),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: teal));
        }
        final totals = snapshot.data ??
            {
              'utilities': 0,
              'restocking': 0,
              'payroll': 0,
              'miscellaneous': 0,
            };
        return FutureBuilder<double>(
          future: _db.getTotalRevenue('Month'),
          builder: (context, revSnapshot) {
            double revenue = revSnapshot.data ?? 0.0;
            double totalExpenses =
                totals.values.fold(0.0, (a, b) => a + b);
            double netIncome = revenue - totalExpenses;

            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children:[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: netIncome >= 0
                          ? teal.withOpacity(0.12)
                          : Colors.redAccent.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: netIncome >= 0
                              ? teal.withOpacity(0.4)
                              : Colors.redAccent.withOpacity(0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children:[
                            Icon(
                              netIncome >= 0
                                  ? Icons.trending_up_rounded
                                  : Icons.trending_down_rounded,
                              color: netIncome >= 0
                                  ? teal
                                  : Colors.redAccent,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                  "NET INCOME THIS MONTH",
                                  style: TextStyle(
                                      color: netIncome >= 0
                                          ? teal
                                          : Colors.redAccent,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.5)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                            "₱${netIncome.toStringAsFixed(2)}",
                            style: TextStyle(
                                color: netIncome >= 0
                                    ? textMain
                                    : Colors.redAccent,
                                fontSize: 30,
                                fontWeight: FontWeight.w900)),
                        const SizedBox(height: 6),
                        Text(
                          "Revenue ₱${revenue.toStringAsFixed(2)}  −  Expenses ₱${totalExpenses.toStringAsFixed(2)}",
                          style:
                              TextStyle(color: labelColor, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text("EXPENSE BREAKDOWN",
                      style: TextStyle(
                          color: labelColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5)),
                  const SizedBox(height: 8),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    childAspectRatio: 2.6,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    children:[
                      _buildExpenseBreakdownCard("Utilities",
                          totals['utilities'] ?? 0, colorUtilities,
                          Icons.bolt_rounded),
                      _buildExpenseBreakdownCard("Restocking",
                          totals['restocking'] ?? 0, colorRestocking,
                          Icons.local_shipping_rounded),
                      _buildExpenseBreakdownCard("Payroll",
                          totals['payroll'] ?? 0, colorPayroll,
                          Icons.people_rounded),
                      _buildExpenseBreakdownCard("Misc",
                          totals['miscellaneous'] ?? 0, colorMisc,
                          Icons.more_horiz_rounded),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildExpenseBreakdownCard(
      String label, double amount, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: slate,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        children:[
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                borderRadius: BorderRadius.circular(7)),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children:[
                Text(label,
                    style: TextStyle(color: labelColor, fontSize: 10)),
                Text("₱${amount.toStringAsFixed(2)}",
                    style: TextStyle(
                        color: textMain,
                        fontWeight: FontWeight.bold,
                        fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpenseCategoryTab(Map<String, dynamic> tab) {
    String category = tab['category'] as String;
    Color catColor  = tab['color'] as Color;
    String hint     = tab['hint'] as String;

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _db.getExpenses(category: category),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: teal));
        }
        if (snapshot.hasError) {
          return Center(
              child: Text('Error loading data',
                  style: TextStyle(color: labelColor)));
        }
        List<Map<String, dynamic>> entries = snapshot.data ??[];
        double total =
            entries.fold(0.0, (s, e) => s + (e['amount'] as num).toDouble());

        return Column(
          children:[
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 10),
              color: catColor.withOpacity(0.08),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children:[
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children:[
                      Text("Total ${tab['label']} Expenses",
                          style: TextStyle(
                              color: labelColor, fontSize: 10)),
                      Text("₱${total.toStringAsFixed(2)}",
                          style: TextStyle(
                              color: catColor,
                              fontSize: 20,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _showAddExpenseDialog(
                        category: category,
                        color: catColor,
                        hint: hint),
                    icon: const Icon(Icons.add, size: 14),
                    label: const Text("ADD",
                        style: TextStyle(fontSize: 12)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: catColor,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: slateDeep),
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children:[
                          Icon(tab['icon'] as IconData,
                              color: labelColor.withOpacity(0.3),
                              size: 40),
                          const SizedBox(height: 10),
                          Text(
                            "No ${(tab['label'] as String).toLowerCase()} entries yet.",
                            textAlign: TextAlign.center,
                            style: TextStyle(color: labelColor),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      itemCount: entries.length,
                      itemBuilder: (ctx, i) {
                        final e = entries[i];
                        final dateStr = e['date'] != null
                            ? _formatDate(e['date'] as String)
                            : '—';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: slate,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: catColor.withOpacity(0.15)),
                          ),
                          child: Row(
                            children:[
                              Container(
                                width: 4,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: catColor,
                                  borderRadius:
                                      BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children:[
                                    Text(e['description'] as String,
                                        style: TextStyle(
                                            color: textMain,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12)),
                                    if ((e['note'] ?? '').isNotEmpty)
                                      Text(e['note'] as String,
                                          style: TextStyle(
                                              color: labelColor,
                                              fontSize: 10)),
                                    Text(dateStr,
                                        style: TextStyle(
                                            color: labelColor,
                                            fontSize: 10)),
                                  ],
                                ),
                              ),
                              Text(
                                "₱${(e['amount'] as num).toDouble().toStringAsFixed(2)}",
                                style: TextStyle(
                                    color: catColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    color: Colors.redAccent, size: 16),
                                tooltip: "Delete",
                                onPressed: () async {
                                  try {
                                    await _db.deleteExpense(
                                        e['id'] as int);
                                  } catch (err) {
                                    debugPrint('deleteExpense error: $err');
                                  }
                                  if (mounted) setState(() {});
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  String _formatDate(String iso) {
    try {
      final dt = DateTime.parse(iso);
      return "${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}";
    } catch (_) {
      return iso;
    }
  }

  String _formatDateTime(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      final hour = dt.hour > 12
          ? dt.hour - 12
          : dt.hour == 0
              ? 12
              : dt.hour;
      final ampm = dt.hour >= 12 ? 'PM' : 'AM';
      return "${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}  $hour:${dt.minute.toString().padLeft(2, '0')} $ampm";
    } catch (_) {
      return iso;
    }
  }

  void _showAddExpenseDialog({
    required String category,
    required Color color,
    required String hint,
  }) {
    final descCtrl   = TextEditingController();
    final amountCtrl = TextEditingController();
    final noteCtrl   = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: slate,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
            "Add ${category[0].toUpperCase()}${category.substring(1)} Expense",
            style: TextStyle(
                color: textMain,
                fontWeight: FontWeight.bold,
                fontSize: 15)),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children:[
              _expenseField(descCtrl, "Description * ($hint)",
                  Icons.edit_note, color),
              const SizedBox(height: 10),
              _expenseField(amountCtrl, "Amount (₱) *",
                  Icons.payments, color,
                  numeric: true),
              const SizedBox(height: 10),
              _expenseField(noteCtrl, "Note (optional)",
                  Icons.sticky_note_2, color),
            ],
          ),
        ),
        actions:[
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child:
                  Text("Cancel", style: TextStyle(color: labelColor))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: color, foregroundColor: Colors.white),
            onPressed: () async {
              if (descCtrl.text.isEmpty || amountCtrl.text.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text("Fill in required fields (*)"),
                    backgroundColor: Colors.redAccent));
                return;
              }
              final amount = double.tryParse(amountCtrl.text) ?? 0.0;
              if (amount <= 0) return;
              try {
                await _db.addExpense(
                  category: category,
                  description: descCtrl.text,
                  amount: amount,
                  date: DateTime.now().toIso8601String(),
                  note: noteCtrl.text.isNotEmpty ? noteCtrl.text : null,
                );
              } catch (e) {
                debugPrint('addExpense dialog error: $e');
              }
              if (mounted) {
                Navigator.pop(ctx);
                setState(() {});
              }
            },
            child: const Text("SAVE"),
          ),
        ],
      ),
    );
  }

  Widget _expenseField(TextEditingController ctrl, String label,
      IconData icon, Color color,
      {bool numeric = false}) {
    return TextField(
      controller: ctrl,
      style: TextStyle(color: textMain),
      keyboardType: numeric ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: labelColor, fontSize: 12),
        prefixIcon: Icon(icon, color: color, size: 18),
        filled: true,
        fillColor: slateDeep,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      ),
    );
  }

  // ────────────────────────────────────────────
  // FRAME 4: REPORTS
  // ────────────────────────────────────────────
  Widget _buildReportsFrame() {
    return Column(
      children:[
        // Tab bar: Chart | History
        Container(
          color: slate,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children:[
              _reportTabButton(0, Icons.bar_chart_rounded, 'Chart'),
              const SizedBox(width: 8),
              _reportTabButton(
                  1, Icons.receipt_long_rounded, 'Transactions'),
            ],
          ),
        ),
        Divider(height: 1, color: slateDeep),
        Expanded(
          child: _reportTabIndex == 0
              ? _buildReportsChartTab()
              : _buildTransactionHistoryTab(),
        ),
      ],
    );
  }

  Widget _reportTabButton(int idx, IconData icon, String label) {
    bool active = _reportTabIndex == idx;
    return GestureDetector(
      onTap: () => setState(() => _reportTabIndex = idx),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? teal : slate,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: active ? teal : labelColor.withOpacity(0.3)),
        ),
        child: Row(
          children:[
            Icon(icon,
                color: active ? Colors.white : labelColor, size: 16),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    color: active ? Colors.white : labelColor,
                    fontSize: 12,
                    fontWeight:
                        active ? FontWeight.bold : FontWeight.normal)),
          ],
        ),
      ),
    );
  }

  Widget _buildReportsChartTab() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _db.getSalesReport(_reportPeriod),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: teal));
        }
        if (snapshot.hasError) {
          return Center(
              child: Text('Error loading report',
                  style: TextStyle(color: labelColor)));
        }
        List<Map<String, dynamic>> reportData = snapshot.data ??[];
        double totalRevenue = reportData.fold(
            0.0, (s, r) => s + (r['total'] as num).toDouble());
        int totalTransactions = reportData.length;

        return FutureBuilder<double>(
          future: _db.getTotalExpenses(_reportPeriod),
          builder: (context, expSnapshot) {
            double totalExpenses = expSnapshot.data ?? 0.0;
            double netIncome = totalRevenue - totalExpenses;

            return Column(
              children:[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children:[
                      Text("Sales Reports",
                          style: TextStyle(
                              color: textMain,
                              fontSize: 15,
                              fontWeight: FontWeight.bold)),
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
                              onTap: () => setState(
                                  () => _reportPeriod = period),
                              child: AnimatedContainer(
                                duration:
                                    const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 7),
                                decoration: BoxDecoration(
                                  color: active
                                      ? teal
                                      : Colors.transparent,
                                  borderRadius:
                                      BorderRadius.circular(10),
                                ),
                                child: Text(period,
                                    style: TextStyle(
                                        color: active
                                            ? Colors.white
                                            : labelColor,
                                        fontWeight: active
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                        fontSize: 12)),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 6),
                  child: Column(
                    children: [
                      Row(
                        children:[
                          _buildSummaryCard("Revenue",
                              "₱${totalRevenue.toStringAsFixed(2)}",
                              Icons.payments_rounded, teal),
                          const SizedBox(width: 8),
                          _buildSummaryCard("Tx",
                              "$totalTransactions",
                              Icons.receipt_long_rounded,
                              const Color(0xFF3A5A8A)),
                          const SizedBox(width: 8),
                          _buildSummaryCard("Expenses",
                              "₱${totalExpenses.toStringAsFixed(2)}",
                              Icons.money_off_rounded,
                              Colors.orangeAccent),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: slate,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: (netIncome >= 0
                                      ? teal
                                      : Colors.redAccent)
                                  .withOpacity(0.4)),
                        ),
                        child: Row(
                          children:[
                            Icon(
                                netIncome >= 0
                                    ? Icons.trending_up_rounded
                                    : Icons.trending_down_rounded,
                                color: netIncome >= 0
                                    ? teal
                                    : Colors.redAccent,
                                size: 20),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children:[
                                Text("NET INCOME",
                                    style: TextStyle(
                                        color: labelColor,
                                        fontSize: 10)),
                                Text(
                                  "₱${netIncome.toStringAsFixed(2)}",
                                  style: TextStyle(
                                      color: netIncome >= 0
                                          ? textMain
                                          : Colors.redAccent,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 18),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: reportData.isEmpty
                      ? Center(
                          child: Text(
                              "No sales data for this period.",
                              style: TextStyle(color: labelColor)))
                      : Padding(
                          padding: const EdgeInsets.all(16),
                          child: _buildBarChart(reportData),
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ── Transaction History Tab ──
  Widget _buildTransactionHistoryTab() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _db.getSalesHistory(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: teal));
        }
        if (snapshot.hasError) {
          return Center(
              child: Text('Error loading transactions',
                  style: TextStyle(color: labelColor)));
        }
        final sales = snapshot.data ??[];
        if (sales.isEmpty) {
          return Center(
              child: Text('No transactions yet.',
                  style: TextStyle(color: labelColor)));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: sales.length,
          itemBuilder: (ctx, i) {
            final sale = sales[i];
            final items =
                (sale['items'] as List<dynamic>?)
                    ?.cast<Map<String, dynamic>>() ??[];
            final double total =
                (sale['total'] as num?)?.toDouble() ?? 0.0;
            final double changeGiven =
                (sale['change_given'] as num?)?.toDouble() ?? 0.0;
            final String dateStr =
                _formatDateTime(sale['date'] as String? ?? '');

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: slate,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: teal.withOpacity(0.2)),
              ),
              child: Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 4),
                  childrenPadding: const EdgeInsets.fromLTRB(
                      14, 0, 14, 14),
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        color: teal.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.receipt_rounded,
                        color: teal, size: 18),
                  ),
                  title: Text(
                    "₱${total.toStringAsFixed(2)}",
                    style: TextStyle(
                        color: textMain,
                        fontWeight: FontWeight.bold,
                        fontSize: 15),
                  ),
                  subtitle: Text(dateStr,
                      style:
                          TextStyle(color: labelColor, fontSize: 11)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children:[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: teal.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          "${items.length} item${items.length != 1 ? 's' : ''}",
                          style: TextStyle(
                              color: teal,
                              fontSize: 10,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.expand_more,
                          color: labelColor, size: 18),
                    ],
                  ),
                  children:[
                    Divider(
                        color: labelColor.withOpacity(0.15), height: 1),
                    const SizedBox(height: 10),
                    ...items.map((item) {
                      final qty = (item['qty'] as num?)?.toDouble() ?? 0;
                      final unit = item['unit'] as String? ?? '';
                      final price =
                          (item['price'] as num?)?.toDouble() ?? 0;
                      final subtotal =
                          (item['subtotal'] as num?)?.toDouble() ?? 0;
                      final bool isDecimalUnit =['kg', 'g', 'mg', 'ml', 'l'].contains(unit);
                      final qtyStr = isDecimalUnit
                          ? qty.toStringAsFixed(2)
                          : qty.toInt().toString();

                      return Padding(
                        padding:
                            const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children:[
                            Container(
                              width: 3,
                              height: 28,
                              margin: const EdgeInsets.only(right: 10),
                              decoration: BoxDecoration(
                                color: teal.withOpacity(0.5),
                                borderRadius:
                                    BorderRadius.circular(2),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(item['name'] as String? ?? '',
                                      style: TextStyle(
                                          color: textMain,
                                          fontSize: 12,
                                          fontWeight:
                                              FontWeight.w600)),
                                  Text(
                                      "$qtyStr $unit × ₱${price.toStringAsFixed(2)}",
                                      style: TextStyle(
                                          color: labelColor,
                                          fontSize: 10)),
                                ],
                              ),
                            ),
                            Text(
                                "₱${subtotal.toStringAsFixed(2)}",
                                style: TextStyle(
                                    color: teal,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12)),
                          ],
                        ),
                      );
                    }),
                    Divider(
                        color: labelColor.withOpacity(0.15), height: 1),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children:[
                        Text("Change given: ",
                            style: TextStyle(
                                color: labelColor, fontSize: 11)),
                        Text(
                          "₱${changeGiven.toStringAsFixed(2)}",
                          style: const TextStyle(
                              color: teal,
                              fontWeight: FontWeight.bold,
                              fontSize: 12),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSummaryCard(
      String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: slate,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(
          children:[
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(7)),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children:[
                  Text(label,
                      style: TextStyle(color: labelColor, fontSize: 10)),
                  Text(value,
                      style: TextStyle(
                          color: textMain,
                          fontWeight: FontWeight.bold,
                          fontSize: 14),
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildBarChart(List<Map<String, dynamic>> data) {
    if (data.isEmpty) return const SizedBox.shrink();
    double maxVal = data
        .map((d) => d['total'] as double)
        .reduce((a, b) => a > b ? a : b);
    if (maxVal == 0) maxVal = 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children:[
        Text(
          "Revenue by ${_reportPeriod == 'Day' ? 'Hour' : _reportPeriod == 'Week' ? 'Day' : _reportPeriod == 'Month' ? 'Day' : 'Month'}",
          style: TextStyle(
              color: labelColor,
              fontSize: 11,
              fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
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
                      double ratio = (d['total'] as num) / maxVal;
                      double barH =
                          ratio * (constraints.maxHeight - 50);

                      return Padding(
                        padding: EdgeInsets.only(
                            right: idx < data.length - 1 ? 6 : 0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children:[
                            Text(
                              "₱${(d['total'] as num).toStringAsFixed(0)}",
                              style: const TextStyle(
                                  color: teal,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 3),
                            AnimatedContainer(
                              duration: Duration(
                                  milliseconds: 400 + idx * 50),
                              curve: Curves.easeOutCubic,
                              width: barWidth,
                              height: barH.clamp(
                                  4, constraints.maxHeight - 50),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors:[
                                    teal,
                                    teal.withOpacity(0.5),
                                  ],
                                ),
                                borderRadius:
                                    const BorderRadius.vertical(
                                        top: Radius.circular(5)),
                              ),
                            ),
                            const SizedBox(height: 6),
                            SizedBox(
                              width: barWidth,
                              child: Text(
                                d['label'].toString(),
                                textAlign: TextAlign.center,
                                style:
                                    TextStyle(color: labelColor, fontSize: 9),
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

  // ────────────────────────────────────────────
  // FRAME 5: SETTINGS
  // ────────────────────────────────────────────
Future<void> _pickStoreLogo() async {
  String? selectedPath;
  try {
    const typeGroup = XTypeGroup(
      label: 'Images',
      extensions: ['jpg', 'jpeg', 'png', 'webp', 'gif'],
    );
    final file = await openFile(acceptedTypeGroups: [typeGroup]);
    if (file != null) selectedPath = file.path;
  } catch (e) {
    debugPrint('file_selector failed: $e');
  }
  if (selectedPath == null) {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        dialogTitle: 'Select Store Logo',
      );
      if (result != null && result.files.single.path != null) {
        selectedPath = result.files.single.path;
      }
    } catch (e) {
      debugPrint('file_picker failed: $e');
    }
  }
  if (selectedPath != null) {
    try {
      final url = await _db.uploadImage(
          localPath: selectedPath, bucket: 'store-logos');
      if (url != null) {
        setState(() => _storeLogoPath = url);
        await _db.saveSetting('store_logo', url);
      } else {
        setState(() => _storeLogoPath = selectedPath);
        await _db.saveSetting('store_logo', selectedPath);
      }
    } catch (e) {
      debugPrint('logo upload error: $e');
      setState(() => _storeLogoPath = selectedPath);
      await _db.saveSetting('store_logo', selectedPath);
    }
  }
}

Widget _buildSettingsFrame() {
  bool isDark = themeNotifier.value;
  bool hasLogo = _storeLogoPath != null && _storeLogoPath!.isNotEmpty;

  // Get logged-in user email from Supabase
  final String? userEmail = Supabase.instance.client.auth.currentUser?.email;

  return SingleChildScrollView(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("System Settings",
            style: TextStyle(
                color: textMain,
                fontSize: 18,
                fontWeight: FontWeight.bold)),
        const SizedBox(height: 24),

        // ── STORE PROFILE (now on top) ──
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
              color: slate, borderRadius: BorderRadius.circular(12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Store Profile",
                  style: TextStyle(
                      color: textMain,
                      fontSize: 14,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: slateDeep,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: teal.withOpacity(0.3)),
                    ),
                    clipBehavior: Clip.hardEdge,
                    child: hasLogo
                        ? _buildLogoWidget(size: 80)
                        : Icon(Icons.storefront,
                            color: labelColor, size: 32),
                  ),
                  const SizedBox(width: 18),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: teal,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                        icon: const Icon(Icons.image, size: 16),
                        label: const Text("Upload Logo"),
                        onPressed: _pickStoreLogo,
                      ),
                      if (hasLogo) ...[
                        const SizedBox(height: 6),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                              foregroundColor: Colors.redAccent),
                          icon: const Icon(Icons.delete_outline, size: 16),
                          label: const Text("Remove Logo"),
                          onPressed: () async {
                            setState(() => _storeLogoPath = null);
                            try {
                              await _db.saveSetting('store_logo', '');
                            } catch (e) {
                              debugPrint('remove logo error: $e');
                            }
                          },
                        )
                      ]
                    ],
                  )
                ],
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _storeNameCtrl,
                style: TextStyle(color: textMain),
                decoration: InputDecoration(
                  labelText: "Store Name",
                  labelStyle: TextStyle(color: labelColor),
                  prefixIcon: const Icon(Icons.store, color: teal),
                  filled: true,
                  fillColor: slateDeep,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none),
                ),
              ),

              // ── LOGGED-IN ACCOUNT ──
              if (userEmail != null && userEmail.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: slateDeep,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: teal.withOpacity(0.2)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.account_circle_rounded,
                          color: teal, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("Signed in as",
                                style: TextStyle(
                                    color: labelColor, fontSize: 10)),
                            Text(userEmail,
                                style: TextStyle(
                                    color: textMain,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600),
                                overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: teal,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () async {
                    String newName = _storeNameCtrl.text.trim();
                    if (newName.isEmpty) newName = "MINI MART";
                    setState(() => _storeName = newName);
                    try {
                      await _db.saveSetting('store_name', newName);
                    } catch (e) {
                      debugPrint('saveSetting name error: $e');
                    }
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text("Store profile saved"),
                          backgroundColor: teal,
                        ),
                      );
                    }
                  },
                  child: const Text("SAVE PROFILE",
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2)),
                ),
              )
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ── DARK MODE TOGGLE (now below) ──
        Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
              color: slate, borderRadius: BorderRadius.circular(12)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(isDark ? Icons.dark_mode : Icons.light_mode,
                      color: teal),
                  const SizedBox(width: 14),
                  Text("Dark Mode",
                      style: TextStyle(
                          color: textMain,
                          fontSize: 15,
                          fontWeight: FontWeight.w600)),
                ],
              ),
              Switch(
                value: isDark,
                activeColor: teal,
                onChanged: (val) async {
                  applyTheme(val);
                  setState(() {});
                  try {
                    await _db.saveSetting(
                        'theme', val ? 'dark' : 'light');
                  } catch (e) {
                    debugPrint('saveSetting theme error: $e');
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
      ],
    ),
  );
}

  // ── SIDEBAR ITEM ──
  Widget _buildSidebarItem(IconData icon, String title) {
    bool isActive = _activeMenu == title;
    Color inactiveColor = _isSidebarOpen ? sidebarFg : labelColor;

    return InkWell(
      onTap: () => setState(() => _activeMenu = title),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        width: _isSidebarOpen ? 150 : 48,
        height: 48,
        padding: EdgeInsets.symmetric(
            horizontal: _isSidebarOpen ? 15 : 0),
        decoration: BoxDecoration(
          color: isActive ? teal : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isActive
              ?[
                  BoxShadow(
                      color: teal.withOpacity(0.4),
                      blurRadius: 8,
                      offset: const Offset(0, 4))
                ]
              :[],
        ),
        child: Row(
          mainAxisAlignment: _isSidebarOpen
              ? MainAxisAlignment.start
              : MainAxisAlignment.center,
          children:[
            Icon(icon,
                color: isActive ? Colors.white : inactiveColor,
                size: 22),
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
                    color: isActive ? Colors.white : inactiveColor,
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

  // ── LOGOUT SIDEBAR ITEM (DESKTOP) ──
  Widget _buildLogoutSidebarItem() {
    Color redColor = Colors.redAccent.withOpacity(0.9);
    
    return InkWell(
      onTap: _performLogout,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        width: _isSidebarOpen ? 150 : 48,
        height: 48,
        padding: EdgeInsets.symmetric(horizontal: _isSidebarOpen ? 15 : 0),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: _isSidebarOpen
              ? MainAxisAlignment.start
              : MainAxisAlignment.center,
          children:[
            Icon(Icons.logout, color: redColor, size: 22),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 300),
              opacity: _isSidebarOpen ? 1.0 : 0.0,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutCubic,
                width: _isSidebarOpen ? 90 : 0,
                padding: EdgeInsets.only(left: _isSidebarOpen ? 12 : 0),
                child: Text(
                  "LOGOUT",
                  style: TextStyle(
                    color: redColor,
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
  final Color gridColor;
  GridPainter(this.gridColor);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;
    for (double i = 0; i < size.width; i += 28) {
      canvas.drawLine(Offset(i, 0), Offset(i, size.height), paint);
    }
    for (double i = 0; i < size.height; i += 28) {
      canvas.drawLine(Offset(0, i), Offset(size.width, i), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}