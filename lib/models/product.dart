const double kIvaRate = 0.21;

double conIva(num base) => base.toDouble() * (1.0 + kIvaRate);
double sinIva(num totalConIva) => totalConIva.toDouble() / (1.0 + kIvaRate);
double ivaDeTotal(num totalConIva) => totalConIva.toDouble() - sinIva(totalConIva);

String fmtEuro(num value, {bool decimals = true}) {
  final fixed = decimals
      ? value.toDouble().toStringAsFixed(2)
      : value.toDouble().toStringAsFixed(0);
  return '${fixed.replaceAll('.', ',')} €';
}

class Product {
  final int? id;
  final String nombre;
  final double precioPvpBase;
  final double precioColaboradorBase;
  final int stock;
  final int stockMinimo;
  final double costeBase;
  final String proveedor;

  const Product({
    this.id,
    required this.nombre,
    required this.precioPvpBase,
    required this.precioColaboradorBase,
    required this.stock,
    required this.stockMinimo,
    required this.costeBase,
    this.proveedor = '',
  });

  double get costeConIva => conIva(costeBase);
  double get pvpConIva => conIva(precioPvpBase);
  double get colaboradorConIva => conIva(precioColaboradorBase);
  bool get esStockBajo => stock <= stockMinimo;
  int get faltanteMinimo => (stockMinimo - stock) > 0 ? (stockMinimo - stock) : 1;

  double get margenPctConIva =>
      pvpConIva > 0 ? (((pvpConIva - costeConIva) / pvpConIva) * 100.0) : 0.0;

  double precioVentaConIva({required bool esColaborador}) {
    return esColaborador ? colaboradorConIva : pvpConIva;
  }

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'] as int?,
      nombre: (map['nombre'] ?? '').toString(),
      precioPvpBase: ((map['precio_pvp'] as num?)?.toDouble() ?? 0.0),
      precioColaboradorBase: ((map['precio_colaborador'] as num?)?.toDouble() ?? 0.0),
      stock: (map['stock'] as int?) ?? 0,
      stockMinimo: (map['stock_minimo'] as int?) ?? 5,
      costeBase: ((map['coste'] as num?)?.toDouble() ?? 0.0),
      proveedor: (map['proveedor'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'nombre': nombre,
      'precio_pvp': precioPvpBase,
      'precio_colaborador': precioColaboradorBase,
      'stock': stock,
      'stock_minimo': stockMinimo,
      'coste': costeBase,
      'proveedor': proveedor,
    };
  }
}
