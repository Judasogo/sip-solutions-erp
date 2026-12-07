import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

typedef RowMap = Map<String, dynamic>;

const double kIvaRate = 0.21;

double conIva(num base) => base.toDouble() * (1 + kIvaRate);

double sinIva(num totalConIva) => totalConIva.toDouble() / (1 + kIvaRate);

double ivaDeTotal(num totalConIva) => totalConIva.toDouble() - sinIva(totalConIva);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ErpJuanApp());
}

// --- PALETA Y ESTILOS EJECUTIVOS ---
class AppColors {
  static const bg = Color(0xFF070B14);
  static const navBg = Color(0xFF090E1A);
  static const surface = Color(0xFF101827);
  static const surfaceAlt = Color(0xFF152033);
  static const inputBg = Color(0xFF0B1220);
  static const border = Color(0xFF1E293B);
  static const primary = Color(0xFF2563EB);
  static const primaryBright = Color(0xFF3B82F6);
  static const emerald = Color(0xFF10B981);
  static const teal = Color(0xFF14B8A6);
  static const amber = Color(0xFFF59E0B);
  static const danger = Color(0xFFEF4444);
  static const textMuted = Color(0xFF94A3B8);
}

String fmtEuro(num value, {bool decimals = true}) {
  final fixed = decimals
      ? value.toDouble().toStringAsFixed(2)
      : value.toDouble().toStringAsFixed(0);
  return '${fixed.replaceAll('.', ',')} €';
}

InputDecoration uiInput({
  String? label,
  String? hint,
  Widget? prefixIcon,
  Color fillColor = AppColors.inputBg,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13),
    labelStyle: const TextStyle(color: AppColors.textMuted, fontSize: 12),
    prefixIcon: prefixIcon,
    filled: true,
    fillColor: fillColor,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.primaryBright, width: 1.4),
    ),
  );
}

BoxDecoration cardBox({
  Color color = AppColors.surface,
  Color border = AppColors.border,
  double radius = 16,
}) {
  return BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: border),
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
          primary: AppColors.primaryBright,
          secondary: AppColors.emerald,
          surface: AppColors.surface,
        ),
      ),
      home: const MainNavigationScreen(),
    );
  }
}

// --- MOTOR SQLITE SINÉRGICO (CONSERVA DATOS EXISTENTES) ---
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
        stock_minimo INTEGER NOT NULL DEFAULT 5,
        coste REAL DEFAULT 0,
        proveedor TEXT DEFAULT ''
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

    final colsProductos = await db.rawQuery('PRAGMA table_info(productos)');
    if (!colsProductos.any((c) => c['name'] == 'coste')) {
      await db.execute('ALTER TABLE productos ADD COLUMN coste REAL DEFAULT 0');
    }
    if (!colsProductos.any((c) => c['name'] == 'proveedor')) {
      await db.execute("ALTER TABLE productos ADD COLUMN proveedor TEXT DEFAULT ''");
    }

    final colsClientes = await db.rawQuery('PRAGMA table_info(clientes)');
    if (!colsClientes.any((c) => c['name'] == 'rol')) {
      await db.execute("ALTER TABLE clientes ADD COLUMN rol TEXT DEFAULT 'N/A'");
    }
  }

  Future<List<RowMap>> getProductos() async {
    final db = await database;
    return db.query('productos', orderBy: 'nombre ASC');
  }

  Future<int> insertProducto(RowMap row) async {
    final db = await database;
    return db.transaction((txn) async {
      final id = await txn.insert('productos', row);
      final stockInicial = (row['stock'] as int?) ?? 0;
      final costeConIva = conIva(((row['coste'] as num?)?.toDouble() ?? 0.0));
      if (stockInicial > 0) {
        await txn.insert('movimientos', {
          'tipo': 'COMPRA',
          'producto_id': id,
          'contacto_id': null,
          'cantidad': stockInicial,
          'total': stockInicial * costeConIva,
          'estado_pago': 'Pagado',
          'fecha': DateTime.now().toIso8601String(),
        });
      }
      return id;
    });
  }

  Future<void> updateProducto(int id, RowMap data) async {
    final db = await database;
    await db.update('productos', data, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteProducto(int id) async {
    final db = await database;
    await db.delete('productos', where: 'id = ?', whereArgs: [id]);
  }

  Future<RowMap> registrarCompraStock({
    required int productoId,
    required int cantidad,
    required double costeUnitarioConIva,
    required String estadoPago,
    int? proveedorId,
    String? proveedorNombre,
  }) async {
    final db = await database;
    final totalCompraConIva = cantidad * costeUnitarioConIva;
    final costeBaseGuardado = sinIva(costeUnitarioConIva);

    return db.transaction((txn) async {
      final rows = await txn.query('productos', where: 'id = ?', whereArgs: [productoId], limit: 1);
      if (rows.isEmpty) throw Exception('Producto no encontrado');
      final prod = rows.first;
      final nombre = (prod['nombre'] ?? 'Producto #$productoId').toString();
      final actual = (prod['stock'] as int?) ?? 0;
      final nuevoStock = actual + cantidad;

      final updateData = <String, dynamic>{
        'stock': nuevoStock,
        'coste': costeBaseGuardado,
      };
      if (proveedorNombre != null && proveedorNombre.trim().isNotEmpty) {
        updateData['proveedor'] = proveedorNombre.trim();
      }

      await txn.update(
        'productos',
        updateData,
        where: 'id = ?',
        whereArgs: [productoId],
      );

      final movId = await txn.insert('movimientos', {
        'tipo': 'COMPRA',
        'producto_id': productoId,
        'contacto_id': proveedorId,
        'cantidad': cantidad,
        'total': totalCompraConIva,
        'estado_pago': estadoPago,
        'fecha': DateTime.now().toIso8601String(),
      });

      return {
        'movId': movId,
        'nombre': nombre,
        'cantidad': cantidad,
        'nuevoStock': nuevoStock,
        'total': totalCompraConIva,
      };
    });
  }

  Future<RowMap> reponerHastaMinimoAuto(int productoId) async {
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query('productos', where: 'id = ?', whereArgs: [productoId], limit: 1);
      if (rows.isEmpty) throw Exception('Producto no encontrado');
      final prod = rows.first;
      final nombre = (prod['nombre'] ?? 'Producto #$productoId').toString();
      final actual = (prod['stock'] as int?) ?? 0;
      final minimo = (prod['stock_minimo'] as int?) ?? 5;
      final costeConIva = conIva(((prod['coste'] as num?)?.toDouble() ?? 0.0));

      final faltan = (minimo - actual) > 0 ? (minimo - actual) : 1;
      final nuevoStock = actual + faltan;
      final totalCompraConIva = faltan * costeConIva;

      await txn.update(
        'productos',
        {'stock': nuevoStock},
        where: 'id = ?',
        whereArgs: [productoId],
      );

      final movId = await txn.insert('movimientos', {
        'tipo': 'COMPRA',
        'producto_id': productoId,
        'contacto_id': null,
        'cantidad': faltan,
        'total': totalCompraConIva,
        'estado_pago': 'Pagado',
        'fecha': DateTime.now().toIso8601String(),
      });

      return {
        'movId': movId,
        'nombre': nombre,
        'cantidad': faltan,
        'nuevoStock': nuevoStock,
        'total': totalCompraConIva,
      };
    });
  }

  Future<int> ajustarStockProducto(int productoId, int delta, {String motivo = 'AJUSTE'}) async {
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query('productos', where: 'id = ?', whereArgs: [productoId], limit: 1);
      if (rows.isEmpty) throw Exception('Producto no encontrado');
      final prod = rows.first;
      final actual = (prod['stock'] as int?) ?? 0;
      final nuevo = (actual + delta) < 0 ? 0 : (actual + delta);
      final realDelta = (nuevo - actual).abs();
      final costeConIva = conIva(((prod['coste'] as num?)?.toDouble() ?? 0.0));

      await txn.update('productos', {'stock': nuevo}, where: 'id = ?', whereArgs: [productoId]);
      if (realDelta > 0) {
        await txn.insert('movimientos', {
          'tipo': delta >= 0 ? 'COMPRA' : motivo,
          'producto_id': productoId,
          'contacto_id': null,
          'cantidad': realDelta,
          'total': delta >= 0 ? realDelta * costeConIva : 0.0,
          'estado_pago': 'Pagado',
          'fecha': DateTime.now().toIso8601String(),
        });
      }
      return nuevo;
    });
  }

  Future<RowMap> registrarVenta({
    required int productoId,
    required int cantidad,
    required double precioUnitarioConIva,
    required String estadoPago,
    int? contactoId,
  }) async {
    final db = await database;
    final totalVentaConIva = cantidad * precioUnitarioConIva;

    return db.transaction((txn) async {
      final rows = await txn.query('productos', where: 'id = ?', whereArgs: [productoId], limit: 1);
      if (rows.isEmpty) {
        throw Exception('No existe producto con ID $productoId');
      }
      final prod = rows.first;
      final nombre = (prod['nombre'] ?? 'Producto #$productoId').toString();
      final stockActual = (prod['stock'] as int?) ?? 0;
      final costeConIva = conIva(((prod['coste'] as num?)?.toDouble() ?? 0.0));

      if (cantidad > stockActual) {
        throw Exception('Stock insuficiente para "$nombre" ($stockActual uds disp.)');
      }

      final nuevoStock = stockActual - cantidad;

      await txn.update('productos', {'stock': nuevoStock}, where: 'id = ?', whereArgs: [productoId]);
      final movId = await txn.insert('movimientos', {
        'tipo': 'VENTA',
        'producto_id': productoId,
        'contacto_id': contactoId,
        'cantidad': cantidad,
        'total': totalVentaConIva,
        'estado_pago': estadoPago,
        'fecha': DateTime.now().toIso8601String(),
      });

      return {
        'movId': movId,
        'nombre': nombre,
        'nuevoStock': nuevoStock,
        'total': totalVentaConIva,
        'margen': totalVentaConIva - (costeConIva * cantidad),
      };
    });
  }

  Future<void> revertirYBorrarMovimiento(int movimientoId) async {
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('movimientos', where: 'id = ?', whereArgs: [movimientoId], limit: 1);
      if (rows.isEmpty) return;
      final mov = rows.first;
      final tipo = (mov['tipo'] ?? '').toString();
      final pid = mov['producto_id'] as int?;
      final cant = (mov['cantidad'] as int?) ?? 0;

      if (pid != null && cant > 0) {
        final prods = await txn.query('productos', where: 'id = ?', whereArgs: [pid], limit: 1);
        if (prods.isNotEmpty) {
          final actual = (prods.first['stock'] as int?) ?? 0;
          final nuevoStock = tipo == 'VENTA'
              ? actual + cant
              : ((actual - cant) < 0 ? 0 : actual - cant);
          await txn.update('productos', {'stock': nuevoStock}, where: 'id = ?', whereArgs: [pid]);
        }
      }

      await txn.delete('movimientos', where: 'id = ?', whereArgs: [movimientoId]);
    });
  }

  Future<List<RowMap>> getContactos({String? categoria, String? query}) async {
    final db = await database;
    final where = <String>[];
    final args = <dynamic>[];

    if (categoria != null && categoria != 'Todos') {
      where.add('categoria = ?');
      args.add(categoria);
    }
    if (query != null && query.trim().isNotEmpty) {
      final q = '%${query.trim()}%';
      where.add('(nombre LIKE ? OR telefono LIKE ?)');
      args.addAll([q, q]);
    }
    return db.query(
      'clientes',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'id DESC',
    );
  }

  Future<int> insertContacto(RowMap row) async {
    final db = await database;
    return db.insert('clientes', row);
  }

  Future<int> deleteContacto(int id) async {
    final db = await database;
    return db.delete('clientes', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<RowMap>> getMovimientosEnriquecidos({String? tipo}) async {
    final db = await database;
    final movs = (tipo != null && tipo != 'TODOS')
        ? await db.query('movimientos', where: 'tipo = ?', whereArgs: [tipo], orderBy: 'id DESC')
        : await db.query('movimientos', orderBy: 'id DESC');

    final prods = await db.query('productos');
    final conts = await db.query('clientes');

    final prodNames = <int, String>{
      for (final p in prods)
        if (p['id'] != null) p['id'] as int: (p['nombre'] ?? '').toString(),
    };
    final contNames = <int, String>{
      for (final c in conts)
        if (c['id'] != null) c['id'] as int: (c['nombre'] ?? '').toString(),
    };

    return movs.map((m) {
      final pid = m['producto_id'] as int?;
      final cid = m['contacto_id'] as int?;
      return {
        ...m,
        'producto_nombre': pid != null ? (prodNames[pid] ?? 'Producto #$pid') : 'General',
        'contacto_nombre': cid != null ? (contNames[cid] ?? 'Contacto #$cid') : 'Cliente / Mostrador',
      };
    }).toList();
  }

  Future<void> marcarCobrado(int movimientoId) async {
    final db = await database;
    await db.update(
      'movimientos',
      {'estado_pago': 'Pagado'},
      where: 'id = ?',
      whereArgs: [movimientoId],
    );
  }

  Future<RowMap> getDashboardData({String periodo = 'Este mes'}) async {
    final db = await database;
    final productos = await db.query('productos');
    final movimientos = await db.query('movimientos', orderBy: 'id DESC');
    final clientes = await db.query('clientes');

    final clienteMap = <int, String>{
      for (final c in clientes)
        if (c['id'] != null) c['id'] as int: (c['nombre'] ?? '').toString(),
    };
    final prodMap = <int, RowMap>{
      for (final p in productos)
        if (p['id'] != null) p['id'] as int: p,
    };

    DateTime? desde;
    final now = DateTime.now();
    if (periodo == 'Hoy') {
      desde = DateTime(now.year, now.month, now.day);
    } else if (periodo == 'Esta semana') {
      desde = now.subtract(Duration(days: now.weekday - 1));
      desde = DateTime(desde.year, desde.month, desde.day);
    } else if (periodo == 'Este mes') {
      desde = DateTime(now.year, now.month, 1);
    } else if (periodo == 'Este año') {
      desde = DateTime(now.year, 1, 1);
    }

    bool dentroPeriodo(String iso) {
      if (desde == null) return true;
      final dt = DateTime.tryParse(iso);
      if (dt == null) return true;
      return !dt.isBefore(desde);
    }

    double porCobrarConIva = 0;
    double ingresosConIva = 0;
    double comprasConIva = 0;
    double margenBrutoConIva = 0;
    int ventasCount = 0;
    int comprasCount = 0;
    final pendientes = <RowMap>[];

    for (final m in movimientos) {
      final tipo = (m['tipo'] ?? '').toString();
      final total = ((m['total'] as num?)?.toDouble() ?? 0.0);
      final cant = (m['cantidad'] as int?) ?? 0;
      final pid = m['producto_id'] as int?;
      final cid = m['contacto_id'] as int?;
      final fechaIso = (m['fecha'] ?? '').toString();

      if (tipo == 'VENTA' && m['estado_pago'] != 'Pagado') {
        porCobrarConIva += total;
        pendientes.add({
          'id': m['id'],
          'cliente': clienteMap[cid] ?? 'Cliente general',
          'producto': (prodMap[pid]?['nombre'] ?? 'Venta #$pid').toString(),
          'total': total,
          'fecha': fechaIso.split('T').first,
        });
      }

      if (!dentroPeriodo(fechaIso)) continue;

      if (tipo == 'VENTA') {
        ventasCount++;
        ingresosConIva += total;
        final costeProdConIva = conIva(((prodMap[pid]?['coste'] as num?)?.toDouble() ?? 0.0));
        margenBrutoConIva += (total - (costeProdConIva * cant));
      } else if (tipo == 'COMPRA') {
        comprasCount++;
        comprasConIva += total;
      }
    }

    double valorStockConIva = 0;
    int stockBajo = 0;
    for (final p in productos) {
      final stock = (p['stock'] as int?) ?? 0;
      final minStock = (p['stock_minimo'] as int?) ?? 5;
      final pvpConIva = conIva(((p['precio_pvp'] as num?)?.toDouble() ?? 0.0));
      valorStockConIva += stock * pvpConIva;
      if (stock <= minStock) stockBajo++;
    }

    return {
      'porCobrar': porCobrarConIva,
      'ingresos': ingresosConIva,
      'comprasTotal': comprasConIva,
      'margenBruto': margenBrutoConIva,
      'valorStock': valorStockConIva,
      'stockBajo': stockBajo,
      'ventasCount': ventasCount,
      'comprasCount': comprasCount,
      'pendientes': pendientes,
    };
  }
}

// --- NAVEGACIÓN PRINCIPAL ---
class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _tabIndex = 0;
  String _perfil = 'Administrador';
  int _tick = 0;

  void _refreshAll() => setState(() => _tick++);

  void _goTab(int index) => setState(() => _tabIndex = index);

  @override
  Widget build(BuildContext context) {
    final esAdmin = _perfil == 'Administrador';
    final safeIndex = _tabIndex.clamp(0, 5);

    final pages = <Widget>[
      DashboardScreen(
        key: ValueKey('dash_$_tick'),
        perfil: _perfil,
        onPerfilChanged: (p) {
          setState(() {
            _perfil = p;
            if (p == 'Empleado' && _tabIndex > 2) _tabIndex = 0;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Perfil activo: $p'), duration: const Duration(seconds: 1)),
          );
        },
        onNavigateTab: _goTab,
        onRefresh: _refreshAll,
      ),
      VentasScreen(
        key: ValueKey('ventas_$_tick'),
        onChanged: _refreshAll,
        onGoTab: _goTab,
      ),
      StockScreen(
        key: ValueKey('stock_$_tick'),
        onChanged: _refreshAll,
        onGoTab: _goTab,
      ),
      if (esAdmin) ...[
        CobrosScreen(key: ValueKey('cobros_$_tick'), onChanged: _refreshAll),
        KardexScreen(key: ValueKey('kardex_$_tick'), onChanged: _refreshAll),
        AgendaComercialScreen(key: ValueKey('agenda_$_tick')),
      ],
    ];

    final activePage = safeIndex < pages.length ? pages[safeIndex] : pages.first;

    return Scaffold(
      body: SafeArea(child: activePage),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: safeIndex < pages.length ? safeIndex : 0,
        onTap: (i) {
          if (!esAdmin && i > 2) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Sección reservada para Administrador')),
            );
            return;
          }
          _goTab(i);
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: AppColors.navBg,
        selectedItemColor: AppColors.primaryBright,
        unselectedItemColor: AppColors.textMuted,
        selectedFontSize: 11,
        unselectedFontSize: 11,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Inicio'),
          BottomNavigationBarItem(icon: Icon(Icons.receipt_long_rounded), label: 'Ventas'),
          BottomNavigationBarItem(icon: Icon(Icons.sell_rounded), label: 'Stock'),
          BottomNavigationBarItem(icon: Icon(Icons.schedule_rounded), label: 'Cobros'),
          BottomNavigationBarItem(icon: Icon(Icons.swap_vert_rounded), label: 'Kardex'),
          BottomNavigationBarItem(icon: Icon(Icons.people_alt_rounded), label: 'Clientes'),
        ],
      ),
    );
  }
}

// --- DASHBOARD EJECUTIVO ---
class DashboardScreen extends StatefulWidget {
  final String perfil;
  final ValueChanged<String> onPerfilChanged;
  final ValueChanged<int> onNavigateTab;
  final VoidCallback onRefresh;

  const DashboardScreen({
    super.key,
    required this.perfil,
    required this.onPerfilChanged,
    required this.onNavigateTab,
    required this.onRefresh,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _periodo = 'Este mes';

  @override
  Widget build(BuildContext context) {
    final esAdmin = widget.perfil == 'Administrador';
    final horaNow = TimeOfDay.now().format(context);

    return FutureBuilder<RowMap>(
      future: DatabaseHelper.instance.getDashboardData(periodo: _periodo),
      builder: (context, snapshot) {
        final d = snapshot.data ??
            const {
              'porCobrar': 0.0,
              'ingresos': 0.0,
              'comprasTotal': 0.0,
              'margenBruto': 0.0,
              'valorStock': 0.0,
              'stockBajo': 0,
              'ventasCount': 0,
              'comprasCount': 0,
              'pendientes': <RowMap>[],
            };

        final porCobrar = (d['porCobrar'] as num?)?.toDouble() ?? 0.0;
        final ingresos = (d['ingresos'] as num?)?.toDouble() ?? 0.0;
        final comprasTotal = (d['comprasTotal'] as num?)?.toDouble() ?? 0.0;
        final margenBruto = (d['margenBruto'] as num?)?.toDouble() ?? 0.0;
        final valorStock = (d['valorStock'] as num?)?.toDouble() ?? 0.0;
        final stockBajo = (d['stockBajo'] as int?) ?? 0;
        final ventasCount = (d['ventasCount'] as int?) ?? 0;
        final comprasCount = (d['comprasCount'] as int?) ?? 0;
        final pendientes = (d['pendientes'] as List?)?.cast<RowMap>() ?? const <RowMap>[];
        final maxBar = (ingresos > comprasTotal ? ingresos : comprasTotal);

        return RefreshIndicator(
          onRefresh: () async => widget.onRefresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'J',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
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
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceAlt,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: const Text(
                                'IVA 21% INC.',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primaryBright,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'EN VIVO $horaNow · $ventasCount ventas · $comprasCount compras',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.emerald,
                          ),
                        ),
                      ],
                    ),
                  ),
                  DropdownButtonHideUnderline(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: cardBox(color: AppColors.surfaceAlt, radius: 10),
                      child: DropdownButton<String>(
                        value: widget.perfil,
                        dropdownColor: AppColors.surface,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                        items: const [
                          DropdownMenuItem(value: 'Administrador', child: Text('Admin')),
                          DropdownMenuItem(value: 'Empleado', child: Text('Empleado')),
                        ],
                        onChanged: (v) {
                          if (v != null) widget.onPerfilChanged(v);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _IconActionBtn(icon: Icons.refresh_rounded, onTap: widget.onRefresh),
                  const SizedBox(width: 8),
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.emerald,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.add, color: Colors.black, size: 20),
                      onPressed: () => widget.onNavigateTab(1),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final pItem in const ['Este mes', 'Esta semana', 'Hoy', 'Este año']) ...[
                      _PeriodPill(
                        label: pItem,
                        selected: _periodo == pItem,
                        onTap: () => setState(() => _periodo = pItem),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F1218),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.danger.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 17),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${pendientes.length} Cuenta(s) Pendiente(s) · Cobrar ${fmtEuro(porCobrar)} (IVA inc.)',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFECACA),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => widget.onNavigateTab(3),
                      icon: const Icon(Icons.open_in_new_rounded, size: 13, color: Colors.white70),
                      label: const Text('Cobros', style: TextStyle(fontSize: 11, color: Colors.white)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (!esAdmin)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: cardBox(),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Modo Empleado Activo', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      SizedBox(height: 6),
                      Text(
                        'Registra ventas/compras rápidas y consulta o ajusta inventario desde la barra inferior.',
                        style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                )
              else ...[
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: _ExecKpiCard(
                        title: 'Por Cobrar (IVA inc.)',
                        linkText: 'Cobros →',
                        linkColor: AppColors.danger,
                        value: fmtEuro(porCobrar),
                        subText: '${pendientes.length} Pendientes (${fmtEuro(porCobrar)})',
                        subColor: AppColors.danger,
                        icon: Icons.schedule_rounded,
                        iconColor: AppColors.danger,
                        onTap: () => widget.onNavigateTab(3),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ExecKpiCard(
                        title: 'Ingresos (IVA inc.)',
                        linkText: 'Ventas →',
                        linkColor: AppColors.emerald,
                        value: fmtEuro(ingresos),
                        subText: '$ventasCount ventas registradas',
                        subColor: AppColors.emerald,
                        icon: Icons.euro_rounded,
                        iconColor: AppColors.emerald,
                        onTap: () => widget.onNavigateTab(1),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _ExecKpiCard(
                        title: 'Valor Stock (IVA inc.)',
                        linkText: 'Stock →',
                        linkColor: AppColors.primaryBright,
                        value: fmtEuro(valorStock),
                        subText: 'En inventario activo',
                        subColor: AppColors.textMuted,
                        icon: Icons.inventory_2_outlined,
                        iconColor: AppColors.primaryBright,
                        onTap: () => widget.onNavigateTab(2),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ExecKpiCard(
                        title: 'Stock Bajo',
                        linkText: 'Reponer →',
                        linkColor: AppColors.amber,
                        value: '$stockBajo Prod.',
                        subText: 'Requieren reposición',
                        subColor: AppColors.amber,
                        icon: Icons.warning_amber_rounded,
                        iconColor: AppColors.amber,
                        onTap: () => widget.onNavigateTab(2),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _ExecKpiCard(
                        title: 'Margen Bruto (IVA inc.)',
                        linkText: 'Kardex →',
                        linkColor: AppColors.primaryBright,
                        value: fmtEuro(margenBruto),
                        subText: 'Ventas - Coste producto',
                        subColor: AppColors.primaryBright,
                        icon: Icons.trending_up_rounded,
                        iconColor: AppColors.primaryBright,
                        onTap: () => widget.onNavigateTab(4),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ExecKpiCard(
                        title: 'Compras (IVA inc.)',
                        linkText: 'Kardex →',
                        linkColor: AppColors.amber,
                        value: fmtEuro(comprasTotal),
                        subText: '$comprasCount entradas proveedor',
                        subColor: AppColors.amber,
                        icon: Icons.shopping_bag_outlined,
                        iconColor: AppColors.amber,
                        onTap: () => widget.onNavigateTab(4),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: cardBox(border: AppColors.amber.withValues(alpha: 0.3)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.notifications_none_rounded, color: AppColors.amber, size: 18),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Próximos Vencimientos de Cobro (IVA inc.)',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => widget.onNavigateTab(3),
                            child: const Text(
                              'Ver Todo',
                              style: TextStyle(
                                color: AppColors.primaryBright,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (pendientes.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: cardBox(color: AppColors.inputBg, radius: 10),
                          child: const Text(
                            'No hay cobros pendientes.',
                            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                          ),
                        )
                      else
                        for (final item in pendientes.take(3))
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: cardBox(color: AppColors.inputBg, radius: 10),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (item['cliente'] ?? '').toString(),
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                    ),
                                    Text(
                                      '${item['producto']} · ${item['fecha']}',
                                      style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                                    ),
                                  ],
                                ),
                                Text(
                                  fmtEuro((item['total'] as num?) ?? 0),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: cardBox(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ventas vs Compras (IVA inc.) — $_periodo',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Se actualiza en tiempo real al registrar ventas, compras o cobros.',
                        style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                      ),
                      const SizedBox(height: 14),
                      _CompareBarRow(
                        label: 'Ventas',
                        amount: ingresos,
                        maxAmount: maxBar <= 0 ? 1 : maxBar,
                        barColor: AppColors.primaryBright,
                      ),
                      const SizedBox(height: 10),
                      _CompareBarRow(
                        label: 'Compras',
                        amount: comprasTotal,
                        maxAmount: maxBar <= 0 ? 1 : maxBar,
                        barColor: AppColors.amber,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _IconActionBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _IconActionBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 36,
        height: 36,
        decoration: cardBox(color: AppColors.surfaceAlt, radius: 10),
        child: Icon(icon, size: 18, color: Colors.white70),
      ),
    );
  }
}

class _PeriodPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PeriodPill({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: selected ? AppColors.primaryBright : AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              const Icon(Icons.check, size: 14, color: Colors.white),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExecKpiCard extends StatelessWidget {
  final String title;
  final String linkText;
  final Color linkColor;
  final String value;
  final String subText;
  final Color subColor;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;

  const _ExecKpiCard({
    required this.title,
    required this.linkText,
    required this.linkColor,
    required this.value,
    required this.subText,
    required this.subColor,
    required this.icon,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: cardBox(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w500),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(linkText, style: TextStyle(color: linkColor, fontSize: 11, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    value,
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(icon, size: 18, color: iconColor),
              ],
            ),
            const SizedBox(height: 6),
            Text(subText, style: TextStyle(color: subColor, fontSize: 11, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}

class _CompareBarRow extends StatelessWidget {
  final String label;
  final double amount;
  final double maxAmount;
  final Color barColor;

  const _CompareBarRow({
    required this.label,
    required this.amount,
    required this.maxAmount,
    required this.barColor,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = (amount / maxAmount).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
            Text(fmtEuro(amount), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 10,
            backgroundColor: AppColors.inputBg,
            valueColor: AlwaysStoppedAnimation<Color>(barColor),
          ),
        ),
      ],
    );
  }
}

// --- VENTA RÁPIDA Y COMPRA RÁPIDA (CON IVA INCLUIDO) ---
class VentasScreen extends StatefulWidget {
  final VoidCallback onChanged;
  final ValueChanged<int> onGoTab;

  const VentasScreen({super.key, required this.onChanged, required this.onGoTab});

  @override
  State<VentasScreen> createState() => _VentasScreenState();
}

class _VentasScreenState extends State<VentasScreen> {
  final _formKey = GlobalKey<FormState>();
  final _cantidadCtrl = TextEditingController(text: '1');
  final _importeUnitarioConIvaCtrl = TextEditingController(text: '12,10');
  final _filtroProdCtrl = TextEditingController();

  String _modo = 'VENTA'; // 'VENTA' | 'COMPRA'
  List<RowMap> _productos = [];
  List<RowMap> _contactos = [];
  List<RowMap> _recientes = [];
  int? _productoId;
  int? _contactoId;
  bool _pagadoEnActo = true;
  bool _procesando = false;
  String? _feedback;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _cantidadCtrl.dispose();
    _importeUnitarioConIvaCtrl.dispose();
    _filtroProdCtrl.dispose();
    super.dispose();
  }

  bool get _esVenta => _modo == 'VENTA';

  bool get _esColaborador {
    if (_contactoId == null) return false;
    final match = _contactos.where((c) => c['id'] == _contactoId).toList();
    return match.isNotEmpty && match.first['categoria'] == 'Colaborador';
  }

  List<RowMap> get _productosFiltrados {
    final q = _filtroProdCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return _productos;
    final filtered = _productos.where((p) {
      final nom = (p['nombre'] ?? '').toString().toLowerCase();
      final prov = (p['proveedor'] ?? '').toString().toLowerCase();
      return nom.contains(q) || prov.contains(q);
    }).toList();
    return filtered.isNotEmpty ? filtered : _productos;
  }

  RowMap? get _productoSeleccionado {
    if (_productos.isEmpty) return null;
    return _productos.firstWhere(
      (p) => p['id'] == _productoId,
      orElse: () => _productos.first,
    );
  }

  double _precioVentaConIva(RowMap prod, int? contactId) {
    final pvpConIva = conIva(((prod['precio_pvp'] as num?)?.toDouble() ?? 0.0));
    final colabConIva = conIva(((prod['precio_colaborador'] as num?)?.toDouble() ?? pvpConIva));
    if (contactId != null) {
      final match = _contactos.where((c) => c['id'] == contactId).toList();
      if (match.isNotEmpty && match.first['categoria'] == 'Colaborador') {
        return colabConIva;
      }
    }
    return pvpConIva;
  }

  double _costeCompraConIva(RowMap prod) {
    return conIva(((prod['coste'] as num?)?.toDouble() ?? 0.0));
  }

  void _sincronizarImporteUnitarioConIva(RowMap prod) {
    final valor = _esVenta ? _precioVentaConIva(prod, _contactoId) : _costeCompraConIva(prod);
    _importeUnitarioConIvaCtrl.text = valor.toStringAsFixed(2).replaceAll('.', ',');
  }

  Future<void> _loadData({bool resetCantidad = false}) async {
    final prods = await DatabaseHelper.instance.getProductos();
    final conts = await DatabaseHelper.instance.getContactos();
    final movs = await DatabaseHelper.instance.getMovimientosEnriquecidos(tipo: _modo);
    if (!mounted) return;
    setState(() {
      _productos = prods;
      _contactos = conts;
      _recientes = movs.take(5).toList();
      if (resetCantidad) {
        _cantidadCtrl.text = '1';
      }
      if (prods.isNotEmpty) {
        if (_productoId == null || !prods.any((p) => p['id'] == _productoId)) {
          _productoId = prods.first['id'] as int;
        }
        final selProd = _productoSeleccionado!;
        _sincronizarImporteUnitarioConIva(selProd);
      }
    });
  }

  Future<void> _cambiarModo(String nuevoModo) async {
    if (_modo == nuevoModo) return;
    _filtroProdCtrl.clear();
    setState(() {
      _modo = nuevoModo;
      _feedback = null;
      _contactoId = null;
      _pagadoEnActo = true;
      _cantidadCtrl.text = '1';
      if (_productoSeleccionado != null) {
        _sincronizarImporteUnitarioConIva(_productoSeleccionado!);
      }
    });
    final movs = await DatabaseHelper.instance.getMovimientosEnriquecidos(tipo: _modo);
    if (!mounted) return;
    setState(() => _recientes = movs.take(5).toList());
  }

  void _sumarCantidad(int delta) {
    final actual = int.tryParse(_cantidadCtrl.text.trim()) ?? 0;
    final siguiente = (actual + delta) < 1 ? 1 : (actual + delta);
    _cantidadCtrl.text = '$siguiente';
    setState(() {});
  }

  void _reponerHastaMinimo() {
    final prod = _productoSeleccionado;
    if (prod == null) return;
    final st = (prod['stock'] as int?) ?? 0;
    final min = (prod['stock_minimo'] as int?) ?? 5;
    final faltan = (min - st) > 0 ? (min - st) : 1;
    _cantidadCtrl.text = '$faltan';
    setState(() {});
  }

  double get _totalConIva {
    final c = int.tryParse(_cantidadCtrl.text.trim()) ?? 0;
    final p = double.tryParse(_importeUnitarioConIvaCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    return (c > 0 ? c : 0) * (p > 0 ? p : 0);
  }

  Future<void> _guardarOperacion() async {
    if (!_formKey.currentState!.validate() || _procesando) return;
    if (_productoSeleccionado == null) return;
    final pid = _productoSeleccionado!['id'] as int;
    final cant = int.parse(_cantidadCtrl.text.trim());
    final importeUnitConIva = double.parse(_importeUnitarioConIvaCtrl.text.trim().replaceAll(',', '.'));

    setState(() {
      _procesando = true;
      _feedback = null;
    });

    try {
      String msg;
      if (_esVenta) {
        final res = await DatabaseHelper.instance.registrarVenta(
          productoId: pid,
          cantidad: cant,
          precioUnitarioConIva: importeUnitConIva,
          estadoPago: _pagadoEnActo ? 'Pagado' : 'Pendiente',
          contactoId: _contactoId,
        );
        msg =
            'Venta rápida registrada: ${res['nombre']} x$cant (${fmtEuro(res['total'] as num)} IVA inc.) · Stock: ${res['nuevoStock']} uds';
      } else {
        String? provNombre;
        if (_contactoId != null) {
          final match = _contactos.where((c) => c['id'] == _contactoId).toList();
          if (match.isNotEmpty) provNombre = (match.first['nombre'] ?? '').toString();
        }
        final res = await DatabaseHelper.instance.registrarCompraStock(
          productoId: pid,
          cantidad: cant,
          costeUnitarioConIva: importeUnitConIva,
          estadoPago: _pagadoEnActo ? 'Pagado' : 'Pendiente',
          proveedorId: _contactoId,
          proveedorNombre: provNombre,
        );
        msg =
            'Compra rápida registrada: ${res['nombre']} +$cant uds (${fmtEuro(res['total'] as num)} IVA inc.) · Stock: ${res['nuevoStock']} uds';
      }

      if (!mounted) return;
      setState(() => _feedback = msg);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: _esVenta ? AppColors.emerald : AppColors.amber,
        ),
      );
      widget.onChanged();
      await _loadData(resetCantidad: true);
    } catch (e) {
      final err = e.toString().replaceFirst('Exception: ', '');
      if (!mounted) return;
      setState(() => _feedback = 'Error: $err');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: AppColors.danger),
      );
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selProd = _productoSeleccionado;
    final stockDisp = (selProd?['stock'] as int?) ?? 0;
    final stockMin = (selProd?['stock_minimo'] as int?) ?? 5;
    final provHabitual = (selProd?['proveedor'] ?? '').toString().trim();

    final proveedores = _contactos.where((c) => c['categoria'] == 'Proveedor').toList();
    final compradores = _contactos.where((c) => c['categoria'] != 'Proveedor').toList();
    final listaContactos = _esVenta ? compradores : proveedores;
    final listaProductos = _productosFiltrados;
    final prodDropdownValue = listaProductos.any((p) => p['id'] == _productoId)
        ? _productoId
        : (listaProductos.isNotEmpty ? listaProductos.first['id'] as int : null);

    final baseImponible = sinIva(_totalConIva);
    final cuotaIva = ivaDeTotal(_totalConIva);
    final acento = _esVenta ? AppColors.teal : AppColors.amber;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        onChanged: () => setState(() {}),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('ERP Juan', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                TextButton.icon(
                  onPressed: () => widget.onGoTab(5),
                  icon: const Icon(Icons.person_add_alt_1, size: 16),
                  label: const Text('Contactos', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _ModeSwitchCard(
                    title: 'Venta rápida',
                    subtitle: 'Salida · IVA inc.',
                    icon: Icons.point_of_sale_rounded,
                    selected: _esVenta,
                    activeColor: AppColors.teal,
                    onTap: () => _cambiarModo('VENTA'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ModeSwitchCard(
                    title: 'Compra rápida',
                    subtitle: 'Entrada · IVA inc.',
                    icon: Icons.add_shopping_cart_rounded,
                    selected: !_esVenta,
                    activeColor: AppColors.amber,
                    onTap: () => _cambiarModo('COMPRA'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: cardBox(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_productos.isNotEmpty) ...[
                    TextField(
                      controller: _filtroProdCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: uiInput(
                        hint: 'Buscar producto o proveedor...',
                        prefixIcon: const Icon(Icons.search, size: 18),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      value: prodDropdownValue,
                      dropdownColor: AppColors.surface,
                      decoration: uiInput(label: 'Producto (IVA 21% inc.)'),
                      items: listaProductos.map((p) {
                        final id = p['id'] as int;
                        final nom = (p['nombre'] ?? '').toString();
                        final st = p['stock'] ?? 0;
                        final unitValConIva = _esVenta ? _precioVentaConIva(p, _contactoId) : _costeCompraConIva(p);
                        return DropdownMenuItem<int>(
                          value: id,
                          child: Text(
                            '$nom · ${fmtEuro(unitValConIva)} · $st uds',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val == null) return;
                        final sel = _productos.firstWhere((p) => p['id'] == val);
                        setState(() {
                          _productoId = val;
                          _sincronizarImporteUnitarioConIva(sel);
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _esVenta
                              ? (_esColaborador ? 'Tarifa: Colaborador (IVA inc.)' : 'Tarifa: PVP (IVA inc.)')
                              : 'Mínimo: $stockMin uds',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _esVenta
                                ? (_esColaborador ? AppColors.amber : AppColors.primaryBright)
                                : AppColors.textMuted,
                          ),
                        ),
                        Text(
                          'Stock: $stockDisp uds',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: stockDisp <= stockMin ? AppColors.danger : AppColors.emerald,
                          ),
                        ),
                      ],
                    ),
                  ] else
                    const Text(
                      'Sin productos en catálogo. Crea uno en Stock.',
                      style: TextStyle(color: AppColors.amber, fontSize: 12),
                    ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int?>(
                    value: listaContactos.any((c) => c['id'] == _contactoId) ? _contactoId : null,
                    dropdownColor: AppColors.surface,
                    decoration: uiInput(
                      label: _esVenta ? 'Contacto (Cliente / Colaborador)' : 'Contacto (Proveedor)',
                    ),
                    items: [
                      DropdownMenuItem<int?>(
                        value: null,
                        child: Text(
                          _esVenta
                              ? 'Cliente General (PVP)'
                              : (provHabitual.isNotEmpty
                                  ? 'Habitual: $provHabitual'
                                  : 'Proveedor General'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ...listaContactos.map((c) {
                        final id = c['id'] as int;
                        final cat = (c['categoria'] ?? '').toString();
                        return DropdownMenuItem<int?>(
                          value: id,
                          child: Text(
                            _esVenta ? '${c['nombre']} ($cat)' : '${c['nombre']}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }),
                    ],
                    onChanged: (val) {
                      setState(() {
                        _contactoId = val;
                        if (_esVenta && selProd != null) {
                          _sincronizarImporteUnitarioConIva(selProd);
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _IconActionBtn(
                        icon: Icons.remove_rounded,
                        onTap: () => _sumarCantidad(-1),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: _cantidadCtrl,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          decoration: uiInput(label: 'Cantidad'),
                          validator: (v) {
                            final n = int.tryParse((v ?? '').trim());
                            return (n == null || n <= 0) ? 'Mínimo 1' : null;
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      _IconActionBtn(
                        icon: Icons.add_rounded,
                        onTap: () => _sumarCantidad(1),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _importeUnitarioConIvaCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: uiInput(
                            label: _esVenta ? 'Precio IVA inc. (€)' : 'Coste IVA inc. (€)',
                          ),
                          validator: (v) {
                            final p = double.tryParse((v ?? '').trim().replaceAll(',', '.'));
                            return (p == null || p <= 0) ? 'Importe inválido' : null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _SmallActionChip(label: '+1 Ud', onTap: () => _sumarCantidad(1)),
                      _SmallActionChip(label: '+5 Uds', onTap: () => _sumarCantidad(5)),
                      _SmallActionChip(label: '+10 Uds', onTap: () => _sumarCantidad(10)),
                      _SmallActionChip(label: '+25 Uds', onTap: () => _sumarCantidad(25)),
                      if (!_esVenta)
                        _SmallActionChip(label: 'Hasta mín.', onTap: _reponerHastaMinimo),
                    ],
                  ),
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    value: _pagadoEnActo,
                    activeColor: acento,
                    checkColor: Colors.black,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(
                      _esVenta ? 'Cobrado en el acto' : 'Pagado en el acto',
                      style: const TextStyle(fontSize: 13),
                    ),
                    subtitle: Text(
                      _esVenta
                          ? (_pagadoEnActo ? 'Suma directo a Ingresos' : 'Pasa a Cobros Pendientes')
                          : (_pagadoEnActo ? 'Compra pagada en Kardex' : 'Compra pendiente en Kardex'),
                      style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                    onChanged: (v) => setState(() => _pagadoEnActo = v ?? true),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: cardBox(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _esVenta
                              ? (_pagadoEnActo ? 'Cobrado en el acto' : 'Pendiente de cobro')
                              : (_pagadoEnActo ? 'Pagado en el acto' : 'Pendiente de pago'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _pagadoEnActo ? AppColors.emerald : AppColors.amber,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Precios con IVA (21%) inc.',
                          style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: cardBox(),
                    child: Column(
                      children: [
                        _SummaryRow(label: 'Base sin IVA', value: fmtEuro(baseImponible)),
                        const SizedBox(height: 4),
                        _SummaryRow(label: 'IVA (21%)', value: fmtEuro(cuotaIva)),
                        const Divider(color: AppColors.border, height: 14),
                        _SummaryRow(label: 'Total IVA inc.', value: fmtEuro(_totalConIva), bold: true),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_feedback != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _feedback!.startsWith('Error')
                      ? AppColors.danger.withValues(alpha: 0.14)
                      : AppColors.emerald.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _feedback!,
                  style: TextStyle(
                    fontSize: 12,
                    color: _feedback!.startsWith('Error') ? AppColors.danger : AppColors.emerald,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: acento,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _procesando ? null : _guardarOperacion,
                icon: _procesando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                      )
                    : const Icon(Icons.check_circle_outline_rounded, size: 20),
                label: Text(
                  _esVenta ? 'Guardar venta (IVA inc.)' : 'Guardar compra (IVA inc.)',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: cardBox(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _esVenta ? 'Últimas ventas (IVA inc.)' : 'Últimas compras (IVA inc.)',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      GestureDetector(
                        onTap: () => widget.onGoTab(4),
                        child: const Text(
                          'Ver Kardex',
                          style: TextStyle(fontSize: 11, color: AppColors.primaryBright, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_recientes.isEmpty)
                    const Text(
                      'Sin operaciones recientes en este modo.',
                      style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                    )
                  else
                    for (final m in _recientes)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: cardBox(color: AppColors.inputBg, radius: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${m['producto_nombre']} · ${m['cantidad']} uds',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '${m['contacto_nombre']} · ${fmtEuro((m['total'] as num?) ?? 0)}',
                                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.danger),
                              onPressed: () async {
                                await DatabaseHelper.instance.revertirYBorrarMovimiento(m['id'] as int);
                                widget.onChanged();
                                await _loadData();
                              },
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeSwitchCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  const _ModeSwitchCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? activeColor.withValues(alpha: 0.16) : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? activeColor : AppColors.border, width: selected ? 1.4 : 1),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: selected ? activeColor : AppColors.textMuted),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : Colors.white70,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _SummaryRow({required this.label, required this.value, this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: bold ? 14 : 12,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            color: bold ? Colors.white : AppColors.textMuted,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: bold ? 15 : 12,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

// --- INVENTARIO, REPOSICIÓN AUTOMÁTICA, COMPRAS Y TARIFAS (IVA INCLUIDO) ---
class StockScreen extends StatefulWidget {
  final VoidCallback onChanged;
  final ValueChanged<int> onGoTab;

  const StockScreen({super.key, required this.onChanged, required this.onGoTab});

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  String _query = '';
  bool _soloBajo = false;
  List<RowMap> _productos = [];
  bool _cargando = true;
  bool _reponiendoTodo = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _cargando = true);
    final rows = await DatabaseHelper.instance.getProductos();
    if (!mounted) return;
    setState(() {
      _productos = rows;
      _cargando = false;
    });
  }

  Future<void> _reponerProductoAuto(RowMap prod) async {
    final id = prod['id'] as int;
    final res = await DatabaseHelper.instance.reponerHastaMinimoAuto(id);
    if (!mounted) return;
    final movId = res['movId'] as int?;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Repuesto: ${res['nombre']} +${res['cantidad']} uds (${fmtEuro(res['total'] as num)} IVA inc.) · Stock: ${res['nuevoStock']}',
        ),
        backgroundColor: AppColors.emerald,
        action: movId != null
            ? SnackBarAction(
                label: 'Deshacer',
                textColor: Colors.black,
                onPressed: () async {
                  await DatabaseHelper.instance.revertirYBorrarMovimiento(movId);
                  await _load();
                  widget.onChanged();
                },
              )
            : null,
      ),
    );
    await _load();
    widget.onChanged();
  }

  Future<void> _reponerTodosBajosAuto() async {
    final bajos = _productos.where((p) {
      final st = (p['stock'] as int?) ?? 0;
      final min = (p['stock_minimo'] as int?) ?? 5;
      return st <= min;
    }).toList();
    if (bajos.isEmpty || _reponiendoTodo) return;

    setState(() => _reponiendoTodo = true);
    try {
      double gastoTotalConIva = 0;
      int udsTotales = 0;
      for (final p in bajos) {
        final res = await DatabaseHelper.instance.reponerHastaMinimoAuto(p['id'] as int);
        udsTotales += (res['cantidad'] as int?) ?? 0;
        gastoTotalConIva += ((res['total'] as num?)?.toDouble() ?? 0.0);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Reposición automática: ${bajos.length} prod. (+$udsTotales uds · ${fmtEuro(gastoTotalConIva)} IVA inc.)',
          ),
          backgroundColor: AppColors.emerald,
        ),
      );
      await _load();
      widget.onChanged();
    } finally {
      if (mounted) setState(() => _reponiendoTodo = false);
    }
  }

  void _dialogoProducto({RowMap? existente}) {
    final isEdit = existente != null;
    final nomCtrl = TextEditingController(text: (existente?['nombre'] ?? '').toString());
    final provCtrl = TextEditingController(text: (existente?['proveedor'] ?? '').toString());
    final stockCtrl = TextEditingController(text: '${existente?['stock'] ?? 10}');
    final minCtrl = TextEditingController(text: '${existente?['stock_minimo'] ?? 5}');
    final costeConIvaCtrl = TextEditingController(
      text: conIva(((existente?['coste'] as num?)?.toDouble() ?? 5.0)).toStringAsFixed(2).replaceAll('.', ','),
    );
    final pvpConIvaCtrl = TextEditingController(
      text: conIva(((existente?['precio_pvp'] as num?)?.toDouble() ?? 12.0)).toStringAsFixed(2).replaceAll('.', ','),
    );
    final colabConIvaCtrl = TextEditingController(
      text: conIva(((existente?['precio_colaborador'] as num?)?.toDouble() ?? 9.5))
          .toStringAsFixed(2)
          .replaceAll('.', ','),
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isEdit ? 'Editar Producto (IVA inc.)' : 'Nuevo Producto (IVA inc.)',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nomCtrl, decoration: uiInput(label: 'Nombre del Producto')),
              const SizedBox(height: 10),
              TextField(controller: provCtrl, decoration: uiInput(label: 'Proveedor habitual')),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: stockCtrl,
                      keyboardType: TextInputType.number,
                      decoration: uiInput(label: 'Stock Actual'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: minCtrl,
                      keyboardType: TextInputType.number,
                      decoration: uiInput(label: 'Stock Mínimo'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: costeConIvaCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: uiInput(label: 'Coste IVA inc. (€)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: pvpConIvaCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: uiInput(label: 'PVP IVA inc. (€)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: colabConIvaCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: uiInput(label: 'Colaborador IVA inc. (€)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.teal, foregroundColor: Colors.black),
            onPressed: () async {
              final nombre = nomCtrl.text.trim();
              if (nombre.isEmpty) return;

              final costeIngresadoConIva =
                  double.tryParse(costeConIvaCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
              final pvpIngresadoConIva =
                  double.tryParse(pvpConIvaCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
              final colabIngresadoConIva =
                  double.tryParse(colabConIvaCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;

              final payload = {
                'nombre': nombre,
                'proveedor': provCtrl.text.trim(),
                'stock': int.tryParse(stockCtrl.text.trim()) ?? 0,
                'stock_minimo': int.tryParse(minCtrl.text.trim()) ?? 5,
                'coste': sinIva(costeIngresadoConIva),
                'precio_pvp': sinIva(pvpIngresadoConIva),
                'precio_colaborador': sinIva(colabIngresadoConIva),
              };

              if (isEdit) {
                await DatabaseHelper.instance.updateProducto(existente['id'] as int, payload);
              } else {
                await DatabaseHelper.instance.insertProducto(payload);
              }

              if (!context.mounted) return;
              Navigator.pop(ctx);
              await _load();
              widget.onChanged();
            },
            child: const Text('Guardar', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _dialogoCompraReposicion(RowMap prod) {
    final id = prod['id'] as int;
    final st = (prod['stock'] as int?) ?? 0;
    final min = (prod['stock_minimo'] as int?) ?? 5;
    final sugerida = (min - st) > 0 ? (min - st) : 5;
    final cantCtrl = TextEditingController(text: '$sugerida');
    final costeConIvaCtrl = TextEditingController(
      text: conIva(((prod['coste'] as num?)?.toDouble() ?? 5.0)).toStringAsFixed(2).replaceAll('.', ','),
    );
    String estadoPago = 'Pagado';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text('Reponer · ${prod['nombre']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: cantCtrl,
                keyboardType: TextInputType.number,
                decoration: uiInput(label: 'Unidades a ingresar'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: costeConIvaCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: uiInput(label: 'Coste unitario IVA inc. (€)'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: estadoPago,
                dropdownColor: AppColors.surface,
                decoration: uiInput(label: 'Estado de pago'),
                items: const [
                  DropdownMenuItem(value: 'Pagado', child: Text('Pagado')),
                  DropdownMenuItem(value: 'Pendiente', child: Text('Pendiente')),
                ],
                onChanged: (v) {
                  if (v != null) setDlg(() => estadoPago = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.amber, foregroundColor: Colors.black),
              onPressed: () async {
                final c = int.tryParse(cantCtrl.text.trim()) ?? 0;
                final pConIva = double.tryParse(costeConIvaCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
                if (c <= 0) return;

                final res = await DatabaseHelper.instance.registrarCompraStock(
                  productoId: id,
                  cantidad: c,
                  costeUnitarioConIva: pConIva,
                  estadoPago: estadoPago,
                );
                if (!context.mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Compra registrada: +$c uds · Nuevo stock: ${res['nuevoStock']}'),
                    backgroundColor: AppColors.emerald,
                  ),
                );
                await _load();
                widget.onChanged();
              },
              child: const Text('Registrar compra', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    double valorTotalConIva = 0;
    int bajosCount = 0;
    for (final p in _productos) {
      final st = (p['stock'] as int?) ?? 0;
      final min = (p['stock_minimo'] as int?) ?? 5;
      final pvpConIva = conIva(((p['precio_pvp'] as num?)?.toDouble() ?? 0.0));
      valorTotalConIva += st * pvpConIva;
      if (st <= min) bajosCount++;
    }

    final list = _productos.where((p) {
      final nom = (p['nombre'] ?? '').toString().toLowerCase();
      final st = (p['stock'] as int?) ?? 0;
      final min = (p['stock_minimo'] as int?) ?? 5;
      return nom.contains(_query.trim().toLowerCase()) && (!_soloBajo || st <= min);
    }).toList();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Inventario y tarifas', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.teal,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                ),
                onPressed: () => _dialogoProducto(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Producto', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _MiniStatCard(label: 'Productos', value: '${_productos.length}')),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStatCard(label: 'Valor inv. (IVA inc.)', value: fmtEuro(valorTotalConIva)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MiniStatCard(
                  label: 'Stock bajo',
                  value: '$bajosCount',
                  valueColor: AppColors.danger,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _soloBajo = !_soloBajo),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: cardBox(
                      color: _soloBajo ? AppColors.primary.withValues(alpha: 0.25) : AppColors.surface,
                      border: _soloBajo ? AppColors.primaryBright : AppColors.border,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Filtro rápido', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                        const SizedBox(height: 6),
                        Text(
                          _soloBajo ? 'Solo stock bajo' : 'Ver todos',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (bajosCount > 0) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.amber,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _reponiendoTodo ? null : _reponerTodosBajosAuto,
                icon: _reponiendoTodo
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                      )
                    : const Icon(Icons.autorenew_rounded, size: 18),
                label: Text(
                  'Reponer automáticos ($bajosCount prod. al mínimo)',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: uiInput(
              hint: 'Buscar producto o referencia...',
              prefixIcon: const Icon(Icons.search, size: 18),
              fillColor: AppColors.surface,
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _cargando
                ? const Center(child: CircularProgressIndicator())
                : list.isEmpty
                    ? const Center(
                        child: Text('Sin productos registrados', style: TextStyle(color: AppColors.textMuted)),
                      )
                    : ListView.builder(
                        itemCount: list.length,
                        itemBuilder: (ctx, i) {
                          final item = list[i];
                          final id = item['id'] as int;
                          final stock = (item['stock'] as int?) ?? 0;
                          final min = (item['stock_minimo'] as int?) ?? 5;
                          final bajo = stock <= min;
                          final faltanMin = (min - stock) > 0 ? (min - stock) : 1;
                          final costeConIva = conIva(((item['coste'] as num?)?.toDouble() ?? 0.0));
                          final pvpConIva = conIva(((item['precio_pvp'] as num?)?.toDouble() ?? 0.0));
                          final colabConIva = conIva(((item['precio_colaborador'] as num?)?.toDouble() ?? 0.0));
                          final margenPct =
                              pvpConIva > 0 ? (((pvpConIva - costeConIva) / pvpConIva) * 100) : 0.0;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: cardBox(
                              border: bajo ? AppColors.amber.withValues(alpha: 0.45) : AppColors.border,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        (item['nombre'] ?? '').toString(),
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: (bajo ? AppColors.danger : AppColors.emerald).withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        '$stock / $min mín.',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                          color: bajo ? AppColors.danger : AppColors.emerald,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Coste ${fmtEuro(costeConIva)} · PVP ${fmtEuro(pvpConIva)} · Colab. ${fmtEuro(colabConIva)} · margen ${margenPct.toStringAsFixed(1)}% (IVA inc.)',
                                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    if (bajo)
                                      _AccentActionChip(
                                        label: 'Reponer mín. (+$faltanMin)',
                                        accentColor: AppColors.amber,
                                        onTap: () => _reponerProductoAuto(item),
                                      ),
                                    _SmallActionChip(
                                      label: 'Comprar / Reponer',
                                      onTap: () => _dialogoCompraReposicion(item),
                                    ),
                                    _SmallActionChip(
                                      label: 'Historial',
                                      onTap: () => widget.onGoTab(4),
                                    ),
                                    _SmallActionChip(
                                      label: 'Editar',
                                      onTap: () => _dialogoProducto(existente: item),
                                    ),
                                    _SmallActionChip(
                                      label: '-1 Ud',
                                      onTap: () async {
                                        await DatabaseHelper.instance.ajustarStockProducto(id, -1);
                                        await _load();
                                        widget.onChanged();
                                      },
                                    ),
                                    InkWell(
                                      onTap: () async {
                                        await DatabaseHelper.instance.deleteProducto(id);
                                        await _load();
                                        widget.onChanged();
                                      },
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: cardBox(color: AppColors.surfaceAlt, radius: 8),
                                        child: const Icon(Icons.delete_outline, size: 16, color: AppColors.textMuted),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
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

class _MiniStatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _MiniStatCard({required this.label, required this.value, this.valueColor = Colors.white});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: cardBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: valueColor)),
        ],
      ),
    );
  }
}

class _SmallActionChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _SmallActionChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: cardBox(color: AppColors.surfaceAlt, radius: 8),
        child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class _AccentActionChip extends StatelessWidget {
  final String label;
  final Color accentColor;
  final VoidCallback onTap;

  const _AccentActionChip({
    required this.label,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: accentColor.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: accentColor),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: accentColor),
        ),
      ),
    );
  }
}

// --- COBROS PENDIENTES (IVA INCLUIDO) ---
class CobrosScreen extends StatefulWidget {
  final VoidCallback onChanged;
  const CobrosScreen({super.key, required this.onChanged});

  @override
  State<CobrosScreen> createState() => _CobrosScreenState();
}

class _CobrosScreenState extends State<CobrosScreen> {
  List<RowMap> _pendientes = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final movs = await DatabaseHelper.instance.getMovimientosEnriquecidos(tipo: 'VENTA');
    if (!mounted) return;
    setState(() {
      _pendientes = movs.where((m) => m['estado_pago'] != 'Pagado').toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    double totalPendienteConIva = 0;
    for (final m in _pendientes) {
      totalPendienteConIva += ((m['total'] as num?)?.toDouble() ?? 0.0);
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Cobros pendientes (IVA inc.)', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _MiniStatCard(label: 'Total pendiente', value: fmtEuro(totalPendienteConIva))),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStatCard(
                  label: 'Operaciones',
                  value: '${_pendientes.length}',
                  valueColor: AppColors.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: _pendientes.isEmpty
                ? const Center(
                    child: Text('No hay cobros pendientes', style: TextStyle(color: AppColors.textMuted)),
                  )
                : ListView.builder(
                    itemCount: _pendientes.length,
                    itemBuilder: (ctx, i) {
                      final m = _pendientes[i];
                      final id = m['id'] as int;
                      final totConIva = ((m['total'] as num?)?.toDouble() ?? 0.0);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: cardBox(),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${m['contacto_nombre']} · ${m['producto_nombre']}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '${m['cantidad']} uds · ${(m['fecha'] ?? '').toString().split('T').first}',
                                    style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                                  ),
                                  const SizedBox(height: 8),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.teal,
                                      foregroundColor: Colors.black,
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                      minimumSize: Size.zero,
                                    ),
                                    onPressed: () async {
                                      await DatabaseHelper.instance.marcarCobrado(id);
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Cobro registrado e ingresado a caja.'),
                                          backgroundColor: AppColors.emerald,
                                        ),
                                      );
                                      await _load();
                                      widget.onChanged();
                                    },
                                    child: const Text(
                                      'Cobrar',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(fmtEuro(totConIva), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                                const Text('IVA inc.', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                              ],
                            ),
                          ],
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

// --- KARDEX Y MOVIMIENTOS (IVA INCLUIDO) ---
class KardexScreen extends StatefulWidget {
  final VoidCallback onChanged;
  const KardexScreen({super.key, required this.onChanged});

  @override
  State<KardexScreen> createState() => _KardexScreenState();
}

class _KardexScreenState extends State<KardexScreen> {
  String _filtro = 'TODOS';
  List<RowMap> _movs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await DatabaseHelper.instance.getMovimientosEnriquecidos(tipo: _filtro);
    if (!mounted) return;
    setState(() => _movs = rows);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Movimientos & Kardex', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final t in const ['TODOS', 'VENTA', 'COMPRA', 'AJUSTE']) ...[
                  _PeriodPill(
                    label: t,
                    selected: _filtro == t,
                    onTap: () {
                      setState(() => _filtro = t);
                      _load();
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _movs.isEmpty
                ? const Center(
                    child: Text('Sin movimientos registrados', style: TextStyle(color: AppColors.textMuted)),
                  )
                : ListView.builder(
                    itemCount: _movs.length,
                    itemBuilder: (ctx, i) {
                      final m = _movs[i];
                      final tipo = (m['tipo'] ?? '').toString();
                      final totConIva = ((m['total'] as num?)?.toDouble() ?? 0.0);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: cardBox(),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '$tipo · ${m['producto_nombre']} (${m['cantidad']} uds)',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '${m['contacto_nombre']} · ${m['estado_pago']} · ${(m['fecha'] ?? '').toString().split('T').first}',
                                    style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  fmtEuro(totConIva),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: tipo == 'VENTA' ? AppColors.emerald : AppColors.amber,
                                  ),
                                ),
                                const Text('IVA inc.', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                              ],
                            ),
                          ],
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

// --- AGENDA COMERCIAL ---
class AgendaComercialScreen extends StatefulWidget {
  const AgendaComercialScreen({super.key});

  @override
  State<AgendaComercialScreen> createState() => _AgendaComercialScreenState();
}

class _AgendaComercialScreenState extends State<AgendaComercialScreen> {
  String _categoria = 'Todos';
  String _query = '';
  List<RowMap> _contactos = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await DatabaseHelper.instance.getContactos(categoria: _categoria, query: _query);
    if (!mounted) return;
    setState(() => _contactos = rows);
  }

  void _dialogoNuevoContacto() {
    final nomCtrl = TextEditingController();
    final telCtrl = TextEditingController();
    final notasCtrl = TextEditingController();
    String cat = 'Cliente';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('Nuevo Contacto', style: TextStyle(fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nomCtrl, decoration: uiInput(label: 'Nombre o empresa')),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: cat,
                  dropdownColor: AppColors.surface,
                  decoration: uiInput(label: 'Categoría'),
                  items: const [
                    DropdownMenuItem(value: 'Cliente', child: Text('Cliente (PVP IVA inc.)')),
                    DropdownMenuItem(value: 'Colaborador', child: Text('Colaborador (Tarifa IVA inc.)')),
                    DropdownMenuItem(value: 'Proveedor', child: Text('Proveedor')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlg(() => cat = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: telCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: uiInput(label: 'Teléfono'),
                ),
                const SizedBox(height: 10),
                TextField(controller: notasCtrl, decoration: uiInput(label: 'Notas')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBright,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final n = nomCtrl.text.trim();
                if (n.isEmpty) return;
                await DatabaseHelper.instance.insertContacto({
                  'nombre': n,
                  'categoria': cat,
                  'telefono': telCtrl.text.trim(),
                  'notas': notasCtrl.text.trim(),
                  'rol': 'N/A',
                });
                if (!context.mounted) return;
                Navigator.pop(ctx);
                await _load();
              },
              child: const Text('Guardar'),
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
              const Text('Agenda comercial', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBright,
                  foregroundColor: Colors.white,
                ),
                onPressed: _dialogoNuevoContacto,
                icon: const Icon(Icons.person_add, size: 17),
                label: const Text('Agregar'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final c in const ['Todos', 'Cliente', 'Colaborador', 'Proveedor']) ...[
                  _PeriodPill(
                    label: c,
                    selected: _categoria == c,
                    onTap: () {
                      setState(() => _categoria = c);
                      _load();
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (v) {
              _query = v;
              _load();
            },
            decoration: uiInput(
              hint: 'Buscar contacto...',
              prefixIcon: const Icon(Icons.search, size: 18),
              fillColor: AppColors.surface,
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _contactos.isEmpty
                ? const Center(
                    child: Text('No hay contactos', style: TextStyle(color: AppColors.textMuted)),
                  )
                : ListView.builder(
                    itemCount: _contactos.length,
                    itemBuilder: (ctx, i) {
                      final item = _contactos[i];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: cardBox(),
                        child: ListTile(
                          title: Text(
                            (item['nombre'] ?? '').toString(),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${item['categoria']} · ${((item['telefono'] ?? '').toString().isEmpty) ? 'Sin teléfono' : item['telefono']}',
                            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: AppColors.textMuted),
                            onPressed: () async {
                              await DatabaseHelper.instance.deleteContacto(item['id'] as int);
                              await _load();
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
