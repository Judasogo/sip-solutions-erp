import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

typedef RowMap = Map<String, dynamic>;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ErpJuanApp());
}

class AppColors {
  static const bg = Color(0xFF0F172A);
  static const navBg = Color(0xFF0B1120);
  static const surface = Color(0xFF1E293B);
  static const inputBg = Color(0xFF0F172A);
  static const primary = Color(0xFF3B82F6);
  static const primaryDark = Color(0xFF1D4ED8);
  static const success = Color(0xFF10B981);
  static const warning = Colors.amber;
  static const danger = Colors.redAccent;
}

InputDecoration appInputDecoration({
  String? label,
  String? hint,
  Widget? prefixIcon,
  Color fillColor = AppColors.inputBg,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: prefixIcon,
    filled: true,
    fillColor: fillColor,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
  );
}

class ErpJuanApp extends StatelessWidget {
  const ErpJuanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ERP Juan',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: AppColors.bg,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.primary,
          secondary: AppColors.success,
          surface: AppColors.surface,
        ),
        cardColor: AppColors.surface,
      ),
      home: const MainNavigationScreen(),
    );
  }
}

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('erp_juan.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, filePath);

    return openDatabase(
      path,
      version: 1,
      onCreate: _createDB,
      onOpen: _onOpenDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS productos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        precio_pvp REAL NOT NULL,
        precio_colaborador REAL NOT NULL,
        stock INTEGER NOT NULL DEFAULT 0,
        stock_minimo INTEGER NOT NULL DEFAULT 5
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS clientes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        categoria TEXT NOT NULL,
        telefono TEXT,
        notas TEXT,
        rol TEXT DEFAULT 'N/A'
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS movimientos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        tipo TEXT NOT NULL,
        producto_id INTEGER,
        contacto_id INTEGER,
        cantidad INTEGER NOT NULL,
        total REAL NOT NULL,
        estado_pago TEXT NOT NULL,
        fecha TEXT NOT NULL
      )
    ''');
  }

  Future<void> _onOpenDB(Database db) async {
    await _createDB(db, 1);

    final columns = await db.rawQuery('PRAGMA table_info(clientes)');
    final hasRol = columns.any((col) => col['name'] == 'rol');
    if (!hasRol) {
      await db.execute("ALTER TABLE clientes ADD COLUMN rol TEXT DEFAULT 'N/A'");
    }
  }

  Future<List<RowMap>> getContactos({
    String? categoria,
    String? query,
  }) async {
    final db = await database;
    final conditions = <String>[];
    final args = <dynamic>[];

    if (categoria != null && categoria != 'Todos') {
      conditions.add('categoria = ?');
      args.add(categoria);
    }

    if (query != null && query.trim().isNotEmpty) {
      final q = '%${query.trim()}%';
      conditions.add('(nombre LIKE ? OR telefono LIKE ?)');
      args.addAll([q, q]);
    }

    return db.query(
      'clientes',
      where: conditions.isEmpty ? null : conditions.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'id DESC',
    );
  }

  Future<int> insertContacto(RowMap row) async {
    final db = await database;
    final columns = await db.rawQuery('PRAGMA table_info(clientes)');
    final hasRol = columns.any((col) => col['name'] == 'rol');
    final data = RowMap.from(row);
    if (!hasRol) {
      data.remove('rol');
    }
    return db.insert('clientes', data);
  }

  Future<int> deleteContacto(int id) async {
    final db = await database;
    return db.delete('clientes', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<RowMap>> getProductos() async {
    final db = await database;
    return db.query('productos', orderBy: 'nombre ASC');
  }

  Future<RowMap> registrarVentaAtomica({
    required int productoId,
    required int cantidad,
    required double precioUnitario,
    required String estadoPago,
  }) async {
    final db = await database;
    final totalVenta = cantidad * precioUnitario;

    return db.transaction((txn) async {
      final rows = await txn.query(
        'productos',
        where: 'id = ?',
        whereArgs: [productoId],
        limit: 1,
      );

      if (rows.isEmpty) {
        throw Exception('No existe un producto con ID $productoId.');
      }

      final producto = rows.first;
      final nombreProducto = (producto['nombre'] ?? 'Producto #$productoId').toString();
      final stockActual = (producto['stock'] as int?) ?? 0;

      if (cantidad > stockActual) {
        throw Exception(
          'Stock insuficiente para "$nombreProducto" (disponible: $stockActual uds).',
        );
      }

      final nuevoStock = stockActual - cantidad;

      await txn.update(
        'productos',
        {'stock': nuevoStock},
        where: 'id = ?',
        whereArgs: [productoId],
      );

      await txn.insert('movimientos', {
        'tipo': 'VENTA',
        'producto_id': productoId,
        'contacto_id': null,
        'cantidad': cantidad,
        'total': totalVenta,
        'estado_pago': estadoPago,
        'fecha': DateTime.now().toIso8601String(),
      });

      return {
        'nombreProducto': nombreProducto,
        'nuevoStock': nuevoStock,
        'totalVenta': totalVenta,
      };
    });
  }

  Future<RowMap> getResumenMetricas() async {
    final db = await database;
    final productos = await db.query('productos');
    final movimientos = await db.query('movimientos');

    double porCobrar = 0;
    double ingresos = 0;
    for (final m in movimientos) {
      if (m['tipo'] == 'VENTA') {
        final total = (m['total'] as num?)?.toDouble() ?? 0;
        ingresos += total;
        if (m['estado_pago'] != 'Pagado') {
          porCobrar += total;
        }
      }
    }

    double valorStock = 0;
    int stockBajo = 0;
    for (final p in productos) {
      final stock = (p['stock'] as int?) ?? 0;
      final minimo = (p['stock_minimo'] as int?) ?? 5;
      final pvp = (p['precio_pvp'] as num?)?.toDouble() ?? 0;
      valorStock += stock * pvp;
      if (stock <= minimo) stockBajo++;
    }

    return {
      'porCobrar': porCobrar,
      'ingresos': ingresos,
      'valorStock': valorStock,
      'stockBajo': stockBajo,
    };
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;
  String _perfilActivo = 'Administrador';
  int _refreshTick = 0;

  void _cambiarPerfil(String nuevoPerfil) {
    setState(() {
      _perfilActivo = nuevoPerfil;
      if (_perfilActivo == 'Empleado' && _selectedIndex > 2) {
        _selectedIndex = 0;
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Perfil cambiado a $_perfilActivo'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _notificarCambio() {
    setState(() => _refreshTick++);
  }

  @override
  Widget build(BuildContext context) {
    final esAdmin = _perfilActivo == 'Administrador';

    final pages = <Widget>[
      DashboardScreen(
        key: ValueKey('dash_$_refreshTick'),
        perfilActivo: _perfilActivo,
        onCambiarPerfil: _cambiarPerfil,
      ),
      VentasScreen(onChanged: _notificarCambio),
      StockScreen(key: ValueKey('stock_$_refreshTick')),
      if (esAdmin) ...[
        const CobrosScreen(),
        const KardexScreen(),
        const AgendaComercialScreen(),
      ],
    ];

    final navItems = <BottomNavigationBarItem>[
      const BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Inicio'),
      const BottomNavigationBarItem(icon: Icon(Icons.receipt_long), label: 'Ventas'),
      const BottomNavigationBarItem(icon: Icon(Icons.local_offer), label: 'Stock'),
      if (esAdmin) ...[
        const BottomNavigationBarItem(icon: Icon(Icons.access_time), label: 'Cobros'),
        const BottomNavigationBarItem(icon: Icon(Icons.swap_vert), label: 'Kardex'),
        const BottomNavigationBarItem(icon: Icon(Icons.people), label: 'Clientes'),
      ],
    ];

    final safeIndex = _selectedIndex.clamp(0, pages.length - 1);

    return Scaffold(
      body: SafeArea(child: pages[safeIndex]),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: safeIndex,
        onTap: (index) => setState(() => _selectedIndex = index),
        type: BottomNavigationBarType.fixed,
        backgroundColor: AppColors.navBg,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: Colors.grey,
        selectedFontSize: 11,
        unselectedFontSize: 11,
        items: navItems,
      ),
    );
  }
}

class DashboardScreen extends StatelessWidget {
  final String perfilActivo;
  final ValueChanged<String> onCambiarPerfil;

  const DashboardScreen({
    super.key,
    required this.perfilActivo,
    required this.onCambiarPerfil,
  });

  String _formatEuro(double value) => '€ ${value.toStringAsFixed(2).replaceAll('.', ',')}';

  @override
  Widget build(BuildContext context) {
    final esAdmin = perfilActivo == 'Administrador';

    return FutureBuilder<RowMap>(
      future: esAdmin ? DatabaseHelper.instance.getResumenMetricas() : null,
      builder: (context, snapshot) {
        final data = snapshot.data ??
            const {
              'porCobrar': 0.0,
              'ingresos': 0.0,
              'valorStock': 0.0,
              'stockBajo': 0,
            };

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white10),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text('ERP', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'ERP Juan',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.white10,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text('v1.2', style: TextStyle(fontSize: 11)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.circle,
                              size: 8,
                              color: esAdmin ? AppColors.success : AppColors.warning,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              esAdmin ? 'Modo Administrador' : 'Modo Empleado',
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  DropdownButtonHideUnderline(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.inputBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: DropdownButton<String>(
                        value: perfilActivo,
                        dropdownColor: AppColors.surface,
                        style: const TextStyle(fontSize: 12, color: Colors.white),
                        items: const [
                          DropdownMenuItem(value: 'Administrador', child: Text('Admin')),
                          DropdownMenuItem(value: 'Empleado', child: Text('Empleado')),
                        ],
                        onChanged: (val) {
                          if (val != null) onCambiarPerfil(val);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (esAdmin) ...[
              if (snapshot.connectionState == ConnectionState.waiting)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: LinearProgressIndicator(),
                ),
              Row(
                children: [
                  Expanded(
                    child: _MetricCard(
                      title: 'Por Cobrar',
                      value: _formatEuro((data['porCobrar'] as double?) ?? 0),
                      subtitle: 'Cuentas pendientes',
                      icon: Icons.schedule,
                      accent: Colors.orange,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MetricCard(
                      title: 'Ingresos',
                      value: _formatEuro((data['ingresos'] as double?) ?? 0),
                      subtitle: 'Ventas totales',
                      icon: Icons.euro,
                      accent: AppColors.success,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MetricCard(
                      title: 'Valor Stock',
                      value: _formatEuro((data['valorStock'] as double?) ?? 0),
                      subtitle: 'Inventario activo',
                      icon: Icons.inventory_2,
                      accent: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MetricCard(
                      title: 'Stock Bajo',
                      value: '${data['stockBajo'] ?? 0} Prod.',
                      subtitle: 'Revisar reposición',
                      icon: Icons.warning_amber,
                      accent: AppColors.warning,
                    ),
                  ),
                ],
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white10),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.badge_outlined, color: AppColors.primary, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Acceso Operativo (Empleado)',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Puedes registrar ventas y consultar el inventario disponible desde la barra inferior.',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accent;

  const _MetricCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              Icon(icon, size: 16, color: accent),
            ],
          ),
          const SizedBox(height: 8),
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(subtitle, style: TextStyle(color: accent, fontSize: 11)),
        ],
      ),
    );
  }
}

class VentasScreen extends StatefulWidget {
  final VoidCallback onChanged;

  const VentasScreen({super.key, required this.onChanged});

  @override
  State<VentasScreen> createState() => _VentasScreenState();
}

class _VentasScreenState extends State<VentasScreen> {
  final _formKey = GlobalKey<FormState>();
  final _clienteCtrl = TextEditingController();
  final _productoIdCtrl = TextEditingController(text: '1');
  final _cantidadCtrl = TextEditingController(text: '1');
  final _precioCtrl = TextEditingController(text: '10.00');

  String _estadoPago = 'Pagado';
  bool _procesando = false;
  String? _ultimoFeedback;

  @override
  void dispose() {
    _clienteCtrl.dispose();
    _productoIdCtrl.dispose();
    _cantidadCtrl.dispose();
    _precioCtrl.dispose();
    super.dispose();
  }

  double get _totalCalculado {
    final cant = int.tryParse(_cantidadCtrl.text.trim()) ?? 0;
    final precio = double.tryParse(_precioCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    return (cant > 0 ? cant : 0) * (precio > 0 ? precio : 0);
  }

  void _mostrarSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade700 : AppColors.success,
      ),
    );
  }

  Future<void> _registrarVenta() async {
    if (!_formKey.currentState!.validate() || _procesando) return;

    final productoId = int.parse(_productoIdCtrl.text.trim());
    final cantidad = int.parse(_cantidadCtrl.text.trim());
    final precioUnitario = double.parse(_precioCtrl.text.trim().replaceAll(',', '.'));

    setState(() {
      _procesando = true;
      _ultimoFeedback = null;
    });

    try {
      final res = await DatabaseHelper.instance.registrarVentaAtomica(
        productoId: productoId,
        cantidad: cantidad,
        precioUnitario: precioUnitario,
        estadoPago: _estadoPago,
      );

      final resumenMsg =
          'Venta confirmada: ${res['nombreProducto']} x$cantidad (€ ${(res['totalVenta'] as double).toStringAsFixed(2)}) · Stock restante: ${res['nuevoStock']} uds';

      if (!mounted) return;
      setState(() => _ultimoFeedback = resumenMsg);
      _mostrarSnack(resumenMsg);
      widget.onChanged();
    } catch (e) {
      final errorMsg = e.toString().replaceFirst('Exception: ', '');
      if (!mounted) return;
      setState(() => _ultimoFeedback = 'Error: $errorMsg');
      _mostrarSnack(errorMsg, isError: true);
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        onChanged: () => setState(() {}),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nueva venta',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'Descuenta inventario de forma atómica al registrar el movimiento.',
              style: TextStyle(color: Colors.white60, fontSize: 12),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white10),
              ),
              child: Column(
                children: [
                  TextFormField(
                    controller: _clienteCtrl,
                    decoration: appInputDecoration(
                      label: 'Nombre del Cliente',
                      hint: 'Cliente o referencia de venta',
                      prefixIcon: const Icon(Icons.person_outline, color: Colors.white54),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Campo requerido' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _productoIdCtrl,
                          keyboardType: TextInputType.number,
                          decoration: appInputDecoration(label: 'ID Producto'),
                          validator: (v) {
                            final n = int.tryParse((v ?? '').trim());
                            return (n == null || n <= 0) ? 'ID inválido' : null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _cantidadCtrl,
                          keyboardType: TextInputType.number,
                          decoration: appInputDecoration(label: 'Cantidad'),
                          validator: (v) {
                            final n = int.tryParse((v ?? '').trim());
                            return (n == null || n <= 0) ? 'Mínimo 1' : null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _precioCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: appInputDecoration(label: 'Precio Unitario (€)'),
                          validator: (v) {
                            final p = double.tryParse((v ?? '').trim().replaceAll(',', '.'));
                            return (p == null || p <= 0) ? 'Precio inválido' : null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _estadoPago,
                          dropdownColor: AppColors.surface,
                          decoration: appInputDecoration(label: 'Estado de cobro'),
                          items: const [
                            DropdownMenuItem(value: 'Pagado', child: Text('Pagado')),
                            DropdownMenuItem(value: 'Pendiente', child: Text('Pendiente')),
                          ],
                          onChanged: (val) {
                            if (val != null) setState(() => _estadoPago = val);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Total operación', style: TextStyle(color: Colors.white70)),
                  Text(
                    '€ ${_totalCalculado.toStringAsFixed(2).replaceAll('.', ',')}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.success,
                    ),
                  ),
                ],
              ),
            ),
            if (_ultimoFeedback != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _ultimoFeedback!.startsWith('Error')
                      ? Colors.red.withValues(alpha: 0.15)
                      : AppColors.success.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _ultimoFeedback!,
                  style: TextStyle(
                    fontSize: 12,
                    color: _ultimoFeedback!.startsWith('Error')
                        ? AppColors.danger
                        : Colors.tealAccent,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _procesando ? null : _registrarVenta,
                child: _procesando
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text(
                        'Confirmar venta y descontar stock',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StockScreen extends StatefulWidget {
  const StockScreen({super.key});

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  String _busqueda = '';
  bool _soloStockBajo = false;
  bool _cargando = true;
  List<RowMap> _productos = [];

  @override
  void initState() {
    super.initState();
    _cargarStock();
  }

  Future<void> _cargarStock() async {
    setState(() => _cargando = true);
    final prods = await DatabaseHelper.instance.getProductos();
    if (!mounted) return;
    setState(() {
      _productos = prods;
      _cargando = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final filtrados = _productos.where((prod) {
      final nombre = (prod['nombre'] ?? '').toString().toLowerCase();
      final stock = (prod['stock'] as int?) ?? 0;
      final minimo = (prod['stock_minimo'] as int?) ?? 5;
      final coincideNombre = nombre.contains(_busqueda.trim().toLowerCase());
      final coincideStock = !_soloStockBajo || stock <= minimo;
      return coincideNombre && coincideStock;
    }).toList();

    return RefreshIndicator(
      onRefresh: _cargarStock,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              onChanged: (val) => setState(() => _busqueda = val),
              decoration: appInputDecoration(
                hint: 'Buscar producto por nombre...',
                prefixIcon: const Icon(Icons.search, color: Colors.white54),
                fillColor: AppColors.surface,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                FilterChip(
                  label: const Text('Stock bajo'),
                  selected: _soloStockBajo,
                  onSelected: (v) => setState(() => _soloStockBajo = v),
                  selectedColor: AppColors.primaryDark,
                  backgroundColor: AppColors.surface,
                ),
                Text(
                  '${filtrados.length} productos',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _cargando
                  ? const Center(child: CircularProgressIndicator())
                  : filtrados.isEmpty
                      ? const Center(
                          child: Text(
                            'No hay productos que coincidan con el filtro.',
                            style: TextStyle(color: Colors.white54),
                          ),
                        )
                      : ListView.builder(
                          itemCount: filtrados.length,
                          itemBuilder: (context, index) {
                            final prod = filtrados[index];
                            final stock = (prod['stock'] as int?) ?? 0;
                            final minimo = (prod['stock_minimo'] as int?) ?? 5;
                            final bajoStock = stock <= minimo;

                            return Card(
                              color: AppColors.surface,
                              margin: const EdgeInsets.only(bottom: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: ListTile(
                                title: Text(
                                  prod['nombre'] ?? '',
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text(
                                  'ID ${prod['id']} · PVP: €${prod['precio_pvp']} · Colab: €${prod['precio_colaborador']}',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                                trailing: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: bajoStock
                                        ? Colors.red.withValues(alpha: 0.2)
                                        : AppColors.success.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '$stock uds',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: bajoStock ? AppColors.danger : Colors.tealAccent,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class AgendaComercialScreen extends StatefulWidget {
  const AgendaComercialScreen({super.key});

  @override
  State<AgendaComercialScreen> createState() => _AgendaComercialScreenState();
}

class _AgendaComercialScreenState extends State<AgendaComercialScreen> {
  String _filtroCategoria = 'Todos';
  String _busqueda = '';
  List<RowMap> _contactos = [];
  Map<String, int> _conteos = {
    'Todos': 0,
    'Cliente': 0,
    'Colaborador': 0,
    'Proveedor': 0,
  };

  @override
  void initState() {
    super.initState();
    _cargarContactos();
  }

  Future<void> _cargarContactos() async {
    final todos = await DatabaseHelper.instance.getContactos();
    final filtrados = await DatabaseHelper.instance.getContactos(
      categoria: _filtroCategoria,
      query: _busqueda,
    );

    if (!mounted) return;
    setState(() {
      _contactos = filtrados;
      _conteos = {
        'Todos': todos.length,
        'Cliente': todos.where((c) => c['categoria'] == 'Cliente').length,
        'Colaborador': todos.where((c) => c['categoria'] == 'Colaborador').length,
        'Proveedor': todos.where((c) => c['categoria'] == 'Proveedor').length,
      };
    });
  }

  void _mostrarDialogoAgregarContacto() {
    final nombreCtrl = TextEditingController();
    final telefonoCtrl = TextEditingController();
    final notasCtrl = TextEditingController();
    String categoriaSeleccionada = 'Cliente';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Agregar contacto', style: TextStyle(fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nombreCtrl,
                  decoration: appInputDecoration(hint: 'Nombre o empresa'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: categoriaSeleccionada,
                  dropdownColor: AppColors.surface,
                  decoration: appInputDecoration(label: 'Categoría'),
                  items: const [
                    DropdownMenuItem(value: 'Cliente', child: Text('Cliente (Tarifa PVP)')),
                    DropdownMenuItem(value: 'Colaborador', child: Text('Colaborador (Tarifa especial)')),
                    DropdownMenuItem(value: 'Proveedor', child: Text('Proveedor (Compras / Stock)')),
                  ],
                  onChanged: (val) {
                    if (val != null) setDialogState(() => categoriaSeleccionada = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: telefonoCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: appInputDecoration(hint: 'Teléfono / WhatsApp'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notasCtrl,
                  decoration: appInputDecoration(hint: 'Notas / Dirección / Referencia'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar', style: TextStyle(color: Colors.white70)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
              onPressed: () async {
                final nombre = nombreCtrl.text.trim();
                if (nombre.isEmpty) return;

                await DatabaseHelper.instance.insertContacto({
                  'nombre': nombre,
                  'categoria': categoriaSeleccionada,
                  'telefono': telefonoCtrl.text.trim(),
                  'notas': notasCtrl.text.trim(),
                  'rol': 'N/A',
                });

                if (!context.mounted) return;
                Navigator.pop(ctx);
                await _cargarContactos();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Contacto "$nombre" guardado.')),
                );
              },
              child: const Text('Guardar', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Agenda comercial',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Clientes, colaboradores con tarifa especial y proveedores.',
                      style: TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryDark,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _mostrarDialogoAgregarContacto,
                icon: const Icon(Icons.person_add, size: 18),
                label: const Text('Agregar'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final entry in const {
                  'Todos': 'Todos',
                  'Cliente': 'Clientes',
                  'Colaborador': 'Colaboradores',
                  'Proveedor': 'Proveedores',
                }.entries) ...[
                  ChoiceChip(
                    label: Text('${entry.value} (${_conteos[entry.key] ?? 0})'),
                    selected: _filtroCategoria == entry.key,
                    onSelected: (_) {
                      setState(() => _filtroCategoria = entry.key);
                      _cargarContactos();
                    },
                    selectedColor: AppColors.primaryDark,
                    backgroundColor: AppColors.surface,
                    labelStyle: TextStyle(
                      color: _filtroCategoria == entry.key ? Colors.white : Colors.white70,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (val) {
              _busqueda = val;
              _cargarContactos();
            },
            decoration: appInputDecoration(
              hint: 'Buscar por nombre o teléfono...',
              prefixIcon: const Icon(Icons.search, color: Colors.white54),
              fillColor: AppColors.surface,
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _contactos.isEmpty
                ? const Center(
                    child: Text('No hay contactos registrados', style: TextStyle(color: Colors.white54)),
                  )
                : ListView.builder(
                    itemCount: _contactos.length,
                    itemBuilder: (context, index) {
                      final item = _contactos[index];
                      final cat = (item['categoria'] ?? 'Cliente').toString();

                      final (icon, badgeColor) = switch (cat) {
                        'Colaborador' => (Icons.handshake, AppColors.warning),
                        'Proveedor' => (Icons.local_shipping, AppColors.success),
                        _ => (Icons.person, AppColors.primary),
                      };

                      final notas = (item['notas'] ?? '').toString().trim();

                      return Card(
                        color: AppColors.surface,
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: badgeColor.withValues(alpha: 0.15),
                            child: Icon(icon, color: badgeColor, size: 20),
                          ),
                          title: Text(
                            (item['nombre'] ?? '').toString(),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$cat • ${(item['telefono'] ?? '').toString().isEmpty ? 'Sin teléfono' : item['telefono']}',
                                style: const TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                              if (notas.isNotEmpty)
                                Text(
                                  notas,
                                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                                ),
                            ],
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.white54),
                            onPressed: () async {
                              await DatabaseHelper.instance.deleteContacto(item['id'] as int);
                              await _cargarContactos();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Contacto eliminado.')),
                              );
                            },
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class CobrosScreen extends StatelessWidget {
  const CobrosScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text('Módulo de Cobros', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
    );
  }
}

class KardexScreen extends StatelessWidget {
  const KardexScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text('Módulo de Kardex', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
    );
  }
}
