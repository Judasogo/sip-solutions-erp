import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/product.dart';
import '../models/transaction_model.dart';

typedef JsonMap = Map<String, dynamic>;

class DatabaseHelper {
  DatabaseHelper._init();
  static final DatabaseHelper instance = DatabaseHelper._init();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('erp_juan.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, filePath);
    return openDatabase(
      fullPath,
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

    final colsProd = await db.rawQuery('PRAGMA table_info(productos)');
    if (!colsProd.any((c) => c['name'] == 'coste')) {
      await db.execute('ALTER TABLE productos ADD COLUMN coste REAL DEFAULT 0');
    }
    if (!colsProd.any((c) => c['name'] == 'proveedor')) {
      await db.execute("ALTER TABLE productos ADD COLUMN proveedor TEXT DEFAULT ''");
    }

    final colsCli = await db.rawQuery('PRAGMA table_info(clientes)');
    if (!colsCli.any((c) => c['name'] == 'rol')) {
      await db.execute("ALTER TABLE clientes ADD COLUMN rol TEXT DEFAULT 'N/A'");
    }
  }

  Future<List<Product>> getProducts() async {
    final db = await database;
    final rows = await db.query('productos', orderBy: 'nombre ASC');
    return rows.map(Product.fromMap).toList();
  }

  Future<int> insertProduct(Product product) async {
    final db = await database;
    return db.transaction((txn) async {
      final id = await txn.insert('productos', product.toMap());
      if (product.stock > 0) {
        await txn.insert('movimientos', {
          'tipo': 'COMPRA',
          'producto_id': id,
          'contacto_id': null,
          'cantidad': product.stock,
          'total': product.stock * product.costeConIva,
          'estado_pago': 'Pagado',
          'fecha': DateTime.now().toIso8601String(),
        });
      }
      return id;
    });
  }

  Future<void> updateProduct(Product product) async {
    if (product.id == null) return;
    final db = await database;
    await db.update(
      'productos',
      product.toMap(),
      where: 'id = ?',
      whereArgs: [product.id],
    );
  }

  Future<void> deleteProduct(int id) async {
    final db = await database;
    await db.delete('productos', where: 'id = ?', whereArgs: [id]);
  }

  Future<JsonMap> registerSale({
    required int productoId,
    required int cantidad,
    required double precioUnitarioConIva,
    required String estadoPago,
    int? contactoId,
  }) async {
    final db = await database;
    final totalConIva = cantidad * precioUnitarioConIva;

    return db.transaction((txn) async {
      final rows = await txn.query('productos', where: 'id = ?', whereArgs: [productoId], limit: 1);
      if (rows.isEmpty) throw Exception('Producto no encontrado');
      final prod = Product.fromMap(rows.first);

      if (cantidad > prod.stock) {
        throw Exception('Stock insuficiente para "${prod.nombre}" (${prod.stock} uds disp.)');
      }

      final nuevoStock = prod.stock - cantidad;
      await txn.update('productos', {'stock': nuevoStock}, where: 'id = ?', whereArgs: [productoId]);

      final movId = await txn.insert('movimientos', {
        'tipo': 'VENTA',
        'producto_id': productoId,
        'contacto_id': contactoId,
        'cantidad': cantidad,
        'total': totalConIva,
        'estado_pago': estadoPago,
        'fecha': DateTime.now().toIso8601String(),
      });

      return {
        'movId': movId,
        'nombre': prod.nombre,
        'nuevoStock': nuevoStock,
        'totalConIva': totalConIva,
      };
    });
  }

  Future<JsonMap> registerPurchase({
    required int productoId,
    required int cantidad,
    required double costeUnitarioConIva,
    required String estadoPago,
    int? proveedorId,
    String? proveedorNombre,
  }) async {
    final db = await database;
    final totalConIva = cantidad * costeUnitarioConIva;
    final costeBase = sinIva(costeUnitarioConIva);

    return db.transaction((txn) async {
      final rows = await txn.query('productos', where: 'id = ?', whereArgs: [productoId], limit: 1);
      if (rows.isEmpty) throw Exception('Producto no encontrado');
      final prod = Product.fromMap(rows.first);
      final nuevoStock = prod.stock + cantidad;

      final updateData = JsonMap.from({
        'stock': nuevoStock,
        'coste': costeBase,
      });
      if (proveedorNombre != null && proveedorNombre.trim().isNotEmpty) {
        updateData['proveedor'] = proveedorNombre.trim();
      }

      await txn.update('productos', updateData, where: 'id = ?', whereArgs: [productoId]);
      final movId = await txn.insert('movimientos', {
        'tipo': 'COMPRA',
        'producto_id': productoId,
        'contacto_id': proveedorId,
        'cantidad': cantidad,
        'total': totalConIva,
        'estado_pago': estadoPago,
        'fecha': DateTime.now().toIso8601String(),
      });

      return {
        'movId': movId,
        'nombre': prod.nombre,
        'nuevoStock': nuevoStock,
        'totalConIva': totalConIva,
      };
    });
  }

  Future<JsonMap> restockToMinimum(int productoId) async {
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query('productos', where: 'id = ?', whereArgs: [productoId], limit: 1);
      if (rows.isEmpty) throw Exception('Producto no encontrado');
      final prod = Product.fromMap(rows.first);
      final faltan = prod.faltanteMinimo;
      final nuevoStock = prod.stock + faltan;
      final totalConIva = faltan * prod.costeConIva;

      await txn.update('productos', {'stock': nuevoStock}, where: 'id = ?', whereArgs: [productoId]);
      final movId = await txn.insert('movimientos', {
        'tipo': 'COMPRA',
        'producto_id': productoId,
        'contacto_id': null,
        'cantidad': faltan,
        'total': totalConIva,
        'estado_pago': 'Pagado',
        'fecha': DateTime.now().toIso8601String(),
      });

      return {
        'movId': movId,
        'nombre': prod.nombre,
        'cantidad': faltan,
        'nuevoStock': nuevoStock,
        'totalConIva': totalConIva,
      };
    });
  }

  Future<void> revertAndDeleteTransaction(int movId) async {
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('movimientos', where: 'id = ?', whereArgs: [movId], limit: 1);
      if (rows.isEmpty) return;
      final mov = TransactionModel.fromMap(rows.first);

      if (mov.productoId != null && mov.cantidad > 0) {
        final pRows = await txn.query('productos', where: 'id = ?', whereArgs: [mov.productoId], limit: 1);
        if (pRows.isNotEmpty) {
          final prod = Product.fromMap(pRows.first);
          final nuevoStock = mov.isVenta
              ? prod.stock + mov.cantidad
              : ((prod.stock - mov.cantidad) < 0 ? 0 : prod.stock - mov.cantidad);
          await txn.update('productos', {'stock': nuevoStock}, where: 'id = ?', whereArgs: [prod.id]);
        }
      }
      await txn.delete('movimientos', where: 'id = ?', whereArgs: [movId]);
    });
  }

  Future<List<ContactModel>> getContacts({
    String? categoria,
    List<String>? categoriasPermitidas,
    String? query,
  }) async {
    final db = await database;
    final where = <String>[];
    final args = <dynamic>[];

    if (categoriasPermitidas != null && categoriasPermitidas.isNotEmpty) {
      final placeholders = List.filled(categoriasPermitidas.length, '?').join(', ');
      where.add('categoria IN ($placeholders)');
      args.addAll(categoriasPermitidas);
    } else if (categoria != null && categoria != 'Todos') {
      where.add('categoria = ?');
      args.add(categoria);
    }

    if (query != null && query.trim().isNotEmpty) {
      final q = '%${query.trim()}%';
      where.add('(nombre LIKE ? OR telefono LIKE ?)');
      args.addAll([q, q]);
    }

    final rows = await db.query(
      'clientes',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'id DESC',
    );
    return rows.map(ContactModel.fromMap).toList();
  }

  Future<int> insertContact(ContactModel contact) async {
    final db = await database;
    return db.insert('clientes', contact.toMap());
  }

  Future<void> updateContact(ContactModel contact) async {
    if (contact.id == null) return;
    final db = await database;
    await db.update(
      'clientes',
      contact.toMap(),
      where: 'id = ?',
      whereArgs: [contact.id],
    );
  }

  Future<void> deleteContact(int id) async {
    final db = await database;
    await db.delete('clientes', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<TransactionModel>> getTransactions({String? tipo}) async {
    final db = await database;
    final movRows = (tipo != null && tipo != 'TODOS')
        ? await db.query('movimientos', where: 'tipo = ?', whereArgs: [tipo], orderBy: 'id DESC')
        : await db.query('movimientos', orderBy: 'id DESC');

    final pRows = await db.query('productos');
    final cRows = await db.query('clientes');

    final prodMap = <int, String>{};
    for (final r in pRows) {
      final id = r['id'];
      if (id is int) prodMap[id] = (r['nombre'] ?? '').toString();
    }

    final contMap = <int, String>{};
    for (final r in cRows) {
      final id = r['id'];
      if (id is int) contMap[id] = (r['nombre'] ?? '').toString();
    }

    return movRows.map((m) {
      final pid = m['producto_id'] as int?;
      final cid = m['contacto_id'] as int?;
      return TransactionModel.fromMap(
        m,
        productoNombre: pid != null ? (prodMap[pid] ?? 'Producto #$pid') : 'General',
        contactoNombre: cid != null ? (contMap[cid] ?? 'Contacto #$cid') : 'Mostrador',
      );
    }).toList();
  }

  Future<void> markAsPaid(int movId) async {
    final db = await database;
    await db.update(
      'movimientos',
      {'estado_pago': 'Pagado'},
      where: 'id = ?',
      whereArgs: [movId],
    );
  }
}