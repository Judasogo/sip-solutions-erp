class ContactModel {
  final int? id;
  final String nombre;
  final String categoria; // 'Cliente' | 'Colaborador' | 'Proveedor'
  final String telefono;
  final String notas;
  final String rol;

  const ContactModel({
    this.id,
    required this.nombre,
    required this.categoria,
    this.telefono = '',
    this.notas = '',
    this.rol = 'N/A',
  });

  bool get esProveedor => categoria == 'Proveedor';
  bool get esColaborador => categoria == 'Colaborador';
  bool get esCliente => categoria == 'Cliente';
  bool get aplicaEnVentas => categoria == 'Cliente' || categoria == 'Colaborador';

  factory ContactModel.fromMap(Map<String, dynamic> map) {
    return ContactModel(
      id: map['id'] as int?,
      nombre: (map['nombre'] ?? '').toString(),
      categoria: (map['categoria'] ?? 'Cliente').toString(),
      telefono: (map['telefono'] ?? '').toString(),
      notas: (map['notas'] ?? '').toString(),
      rol: (map['rol'] ?? 'N/A').toString(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'nombre': nombre,
      'categoria': categoria,
      'telefono': telefono,
      'notas': notas,
      'rol': rol,
    };
  }
}

class TransactionModel {
  final int? id;
  final String tipo; // 'VENTA' | 'COMPRA' | 'AJUSTE'
  final int? productoId;
  final int? contactoId;
  final int cantidad;
  final double totalConIva;
  final double? costeUnitarioBase;
  final String estadoPago; // 'Pagado' | 'Pendiente'
  final String fechaIso;
  final String productoNombre;
  final String contactoNombre;

  const TransactionModel({
    this.id,
    required this.tipo,
    this.productoId,
    this.contactoId,
    required this.cantidad,
    required this.totalConIva,
    this.costeUnitarioBase,
    required this.estadoPago,
    required this.fechaIso,
    this.productoNombre = 'General',
    this.contactoNombre = 'Mostrador',
  });

  bool get isVenta => tipo == 'VENTA';
  bool get isCompra => tipo == 'COMPRA';
  bool get isAjuste => tipo == 'AJUSTE';
  bool get estaPendienteCobro => isVenta && estadoPago != 'Pagado';
  String get fechaCorta => fechaIso.split('T').first;

  factory TransactionModel.fromMap(
    Map<String, dynamic> map, {
    String productoNombre = 'General',
    String contactoNombre = 'Mostrador',
  }) {
    return TransactionModel(
      id: map['id'] as int?,
      tipo: (map['tipo'] ?? '').toString(),
      productoId: map['producto_id'] as int?,
      contactoId: map['contacto_id'] as int?,
      cantidad: (map['cantidad'] as int?) ?? 0,
      totalConIva: ((map['total'] as num?)?.toDouble() ?? 0.0),
      costeUnitarioBase: (map['coste_unitario'] as num?)?.toDouble(),
      estadoPago: (map['estado_pago'] ?? 'Pagado').toString(),
      fechaIso: (map['fecha'] ?? '').toString(),
      productoNombre: productoNombre,
      contactoNombre: contactoNombre,
    );
  }
}

class DashboardSummary {
  final double porCobrarConIva;
  final double ingresosConIva;
  final double comprasConIva;
  final double margenBrutoConIva;
  final double valorStockConIva;
  final int stockBajoCount;
  final int ventasCount;
  final int comprasCount;
  final List<TransactionModel> pendientes;

  const DashboardSummary({
    this.porCobrarConIva = 0,
    this.ingresosConIva = 0,
    this.comprasConIva = 0,
    this.margenBrutoConIva = 0,
    this.valorStockConIva = 0,
    this.stockBajoCount = 0,
    this.ventasCount = 0,
    this.comprasCount = 0,
    this.pendientes = const [],
  });
}

class DashboardData {
  final DashboardSummary summary;
  final List<TransactionModel> movimientos;

  const DashboardData({
    required this.summary,
    required this.movimientos,
  });
}
