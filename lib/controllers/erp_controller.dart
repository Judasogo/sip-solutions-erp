import '../database/database_helper.dart';
import '../models/money.dart';
import '../models/product.dart';
import '../models/transaction_model.dart';

class ErpController {
  ErpController._init();
  static final ErpController instance = ErpController._init();

  final DatabaseHelper _db = DatabaseHelper.instance;

  Future<List<Product>> getProducts() => _db.getProducts();

  Future<int> addProductConIva({
    required String nombre,
    required String proveedor,
    required int stock,
    required int stockMinimo,
    required double costeConIva,
    required double pvpConIva,
    required double colaboradorConIva,
  }) {
    _validarProducto(
      nombre: nombre,
      stock: stock,
      stockMinimo: stockMinimo,
      precios: [costeConIva, pvpConIva, colaboradorConIva],
    );
    final product = Product(
      nombre: nombre.trim(),
      proveedor: proveedor.trim(),
      stock: stock,
      stockMinimo: stockMinimo,
      costeBase: sinIva(costeConIva),
      precioPvpBase: sinIva(pvpConIva),
      precioColaboradorBase: sinIva(colaboradorConIva),
    );
    return _db.insertProduct(product);
  }

  Future<void> editProductConIva({
    required int id,
    required String nombre,
    required String proveedor,
    required int stock,
    required int stockMinimo,
    required double costeConIva,
    required double pvpConIva,
    required double colaboradorConIva,
  }) {
    _validarProducto(
      nombre: nombre,
      stock: stock,
      stockMinimo: stockMinimo,
      precios: [costeConIva, pvpConIva, colaboradorConIva],
    );
    final product = Product(
      id: id,
      nombre: nombre.trim(),
      proveedor: proveedor.trim(),
      stock: stock,
      stockMinimo: stockMinimo,
      costeBase: sinIva(costeConIva),
      precioPvpBase: sinIva(pvpConIva),
      precioColaboradorBase: sinIva(colaboradorConIva),
    );
    return _db.updateProduct(product);
  }

  void _validarProducto({
    required String nombre,
    required int stock,
    required int stockMinimo,
    required List<double> precios,
  }) {
    if (nombre.trim().isEmpty) throw ArgumentError('El nombre del producto es obligatorio');
    if (stock < 0) throw ArgumentError.value(stock, 'stock', 'No puede ser negativo');
    if (stockMinimo < 0) throw ArgumentError.value(stockMinimo, 'stockMinimo', 'No puede ser negativo');
    if (precios.any((precio) => !precio.isFinite || precio < 0)) {
      throw ArgumentError('Los precios deben ser números válidos no negativos');
    }
  }

  Future<void> removeProduct(int id) => _db.deleteProduct(id);

  Future<JsonMap> restockProduct(int id) => _db.restockToMinimum(id);

  Future<JsonMap> registrarVenta({
    required int productoId,
    required int cantidad,
    required double precioUnitarioConIva,
    required String estadoPago,
    int? contactoId,
  }) {
    return _db.registerSale(
      productoId: productoId,
      cantidad: cantidad,
      precioUnitarioConIva: precioUnitarioConIva,
      estadoPago: estadoPago,
      contactoId: contactoId,
    );
  }

  Future<JsonMap> registrarCompra({
    required int productoId,
    required int cantidad,
    required double costeUnitarioConIva,
    required String estadoPago,
    int? proveedorId,
    String? proveedorNombre,
  }) {
    return _db.registerPurchase(
      productoId: productoId,
      cantidad: cantidad,
      costeUnitarioConIva: costeUnitarioConIva,
      estadoPago: estadoPago,
      proveedorId: proveedorId,
      proveedorNombre: proveedorNombre,
    );
  }

  Future<void> eliminarMovimiento(int movId) => _db.revertAndDeleteTransaction(movId);

  Future<List<ContactModel>> getContactosParaVentas() {
    return _db.getContacts(categoriasPermitidas: const ['Cliente', 'Colaborador']);
  }

  Future<List<ContactModel>> getProveedoresParaCompras() {
    return _db.getContacts(categoriasPermitidas: const ['Proveedor']);
  }

  Future<List<ContactModel>> getContactosAgenda({String? categoria, String? query}) {
    return _db.getContacts(categoria: categoria, query: query);
  }

  Future<int> addContacto(ContactModel contact) => _db.insertContact(contact);

  Future<void> editContacto(ContactModel contact) => _db.updateContact(contact);

  Future<void> removeContacto(int id) => _db.deleteContact(id);

  Future<List<TransactionModel>> getMovimientos({String? tipo}) => _db.getTransactions(tipo: tipo);

  Future<List<TransactionModel>> getCobrosPendientes() async {
    final ventas = await _db.getTransactions(tipo: 'VENTA');
    return ventas.where((v) => v.estaPendienteCobro).toList();
  }

  Future<void> cobrarVenta(int movId) => _db.markAsPaid(movId);

  Future<DashboardData> getDashboardData({String periodo = 'Este mes'}) async {
    final productos = await getProducts();
    final movimientos = await getMovimientos();

    DateTime? desde;
    final now = DateTime.now();
    if (periodo == 'Hoy') {
      desde = DateTime(now.year, now.month, now.day);
    } else if (periodo == 'Esta semana') {
      final lunes = now.subtract(Duration(days: now.weekday - 1));
      desde = DateTime(lunes.year, lunes.month, lunes.day);
    } else if (periodo == 'Este mes') {
      desde = DateTime(now.year, now.month, 1);
    } else if (periodo == 'Este año') {
      desde = DateTime(now.year, 1, 1);
    }

  Future<void> registrarVentaMultiple({
    required List<SaleLineItem> items,
    required String contactoNombre,
    required String estadoPago,
    required String fechaIso,
  }) async {
    if (items.isEmpty) {
      throw Exception('Añade al menos un producto a la venta.');
    }

    // Agrupar cantidades por producto por si el usuario repite el mismo ID en dos líneas.
    final Map<int, int> demandaPorProducto = {};
    for (final item in items) {
      final prodId = item.product.id;
      if (prodId == null) {
        throw Exception('Hay un producto sin ID válido.');
      }
      if (item.cantidad <= 0) {
        throw Exception('La cantidad de "${item.product.nombre}" debe ser mayor que 0.');
      }
      demandaPorProducto[prodId] = (demandaPorProducto[prodId] ?? 0) + item.cantidad;
    }

    final db = await database;
    await db.transaction((txn) async {
      final Map<int, int> stockActualPorId = {};

      // 1) Validar stock de TODOS los productos antes de descontar nada.
      for (final entry in demandaPorProducto.entries) {
        final rows = await txn.query(
          'products',
          where: 'id = ?',
          whereArgs: [entry.key],
          limit: 1,
        );
        if (rows.isEmpty) {
          throw Exception('Uno de los productos seleccionados ya no existe.');
        }
        final stockActual = (rows.first['stock'] as num?)?.toInt() ?? 0;
        if (stockActual < entry.value) {
          final nombre = (rows.first['nombre'] as String?) ?? 'Producto';
          throw Exception(
            'Stock insuficiente para "$nombre" (disponible: $stockActual, pedido: ${entry.value}).',
          );
        }
        stockActualPorId[entry.key] = stockActual;
      }

      // 2) Descontar stock acumulado por producto.
      for (final entry in demandaPorProducto.entries) {
        final nuevoStock = stockActualPorId[entry.key]! - entry.value;
        await txn.update(
          'products',
          {'stock': nuevoStock},
          where: 'id = ?',
          whereArgs: [entry.key],
        );
      }

      // 3) Insertar cada línea en transactions_log (compatible con Kardex y Cobros).
      final estadoNormalizado = estadoPago.toUpperCase();
      for (final item in items) {
        await txn.insert('transactions_log', {
          'tipo': 'VENTA',
          'producto_id': item.product.id,
          'producto_nombre': item.product.nombre,
          'contacto_nombre': contactoNombre.trim(),
          'cantidad': item.cantidad,
          'total_con_iva': item.subtotalConIva,
          'estado_pago': estadoNormalizado,
          'fecha_iso': fechaIso,
        });
      }
    });
  }

    bool dentroPeriodo(String iso) {
      if (desde == null) return true;
      final dt = DateTime.tryParse(iso);
      if (dt == null) return false;
      return !dt.isBefore(desde);
    }

    final prodMap = <int, Product>{};
    for (final p in productos) {
      final id = p.id;
      if (id != null) prodMap[id] = p;
    }

    double porCobrar = 0;
    double ingresos = 0;
    double compras = 0;
    double margen = 0;
    int ventasCount = 0;
    int comprasCount = 0;
    final pendientes = <TransactionModel>[];

    for (final m in movimientos) {
      if (m.estaPendienteCobro) {
        porCobrar += m.totalConIva;
        pendientes.add(m);
      }
      if (!dentroPeriodo(m.fechaIso)) continue;

      if (m.isVenta) {
        ventasCount++;
        ingresos += m.totalConIva;
        final costeBase = m.costeUnitarioBase ?? prodMap[m.productoId]?.costeBase ?? 0.0;
        final costeProd = conIva(costeBase);
        margen += (m.totalConIva - (costeProd * m.cantidad));
      } else if (m.isCompra) {
        comprasCount++;
        compras += m.totalConIva;
      }
    }

    double valorStock = 0;
    int bajos = 0;
    for (final p in productos) {
      valorStock += p.stock * p.pvpConIva;
      if (p.esStockBajo) bajos++;
    }

    final summary = DashboardSummary(
      porCobrarConIva: porCobrar,
      ingresosConIva: ingresos,
      comprasConIva: compras,
      margenBrutoConIva: margen,
      valorStockConIva: valorStock,
      stockBajoCount: bajos,
      ventasCount: ventasCount,
      comprasCount: comprasCount,
      pendientes: pendientes,
    );
    return DashboardData(summary: summary, movimientos: movimientos);
  }

  Future<DashboardSummary> getDashboardSummary({String periodo = 'Este mes'}) async {
    return (await getDashboardData(periodo: periodo)).summary;
  }
}