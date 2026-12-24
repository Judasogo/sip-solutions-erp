
import 'product.dart';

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
