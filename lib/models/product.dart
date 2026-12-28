
import 'money.dart';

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
    this.stockMinimo = 5,
    required this.costeBase,
    this.proveedor = '',
  });

  double get pvpConIva => conIva(precioPvpBase);
  double get colaboradorConIva => conIva(precioColaboradorBase);
  double get costeConIva => conIva(costeBase);
  bool get esStockBajo => stock < stockMinimo;
  int get faltanteMinimo => esStockBajo ? stockMinimo - stock : 0;

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'] as int?,
      nombre: (map['nombre'] ?? '').toString(),
      precioPvpBase: (map['precio_pvp'] as num).toDouble(),
      precioColaboradorBase: (map['precio_colaborador'] as num).toDouble(),
      stock: (map['stock'] as num).toInt(),
      stockMinimo: (map['stock_minimo'] as num?)?.toInt() ?? 5,
      costeBase: (map['coste'] as num?)?.toDouble() ?? 0,
      proveedor: (map['proveedor'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() => {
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

class SaleLineItem {
  final Product product;
  final int cantidad;
  final double precioUnitarioConIva;

  const SaleLineItem({
    required this.product,
    required this.cantidad,
    required this.precioUnitarioConIva,
  });

  double get subtotalConIva => cantidad * precioUnitarioConIva;

  SaleLineItem copyWith({
    Product? product,
    int? cantidad,
    double? precioUnitarioConIva,
  }) {
    return SaleLineItem(
      product: product ?? this.product,
      cantidad: cantidad ?? this.cantidad,
      precioUnitarioConIva: precioUnitarioConIva ?? this.precioUnitarioConIva,
    );
  }
}
