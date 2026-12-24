import 'package:flutter_test/flutter_test.dart';
import 'package:erp_juan/models/product.dart';

void main() {
  group('Product stock threshold', () {
    const product = Product(
      id: 1,
      nombre: 'Producto',
      precioPvpBase: 10,
      precioColaboradorBase: 9,
      stock: 3,
      stockMinimo: 5,
      costeBase: 4,
    );

    test('calculates only the quantity missing to reach the minimum', () {
      expect(product.faltanteMinimo, 2);
      expect(product.esStockBajo, isTrue);
    });

    test('does not request replenishment when stock is at or above minimum', () {
      const atMinimum = Product(
        nombre: 'Producto',
        precioPvpBase: 10,
        precioColaboradorBase: 9,
        stock: 5,
        stockMinimo: 5,
        costeBase: 4,
      );
      const aboveMinimum = Product(
        nombre: 'Producto',
        precioPvpBase: 10,
        precioColaboradorBase: 9,
        stock: 7,
        stockMinimo: 5,
        costeBase: 4,
      );

      expect(atMinimum.faltanteMinimo, 0);
      expect(atMinimum.esStockBajo, isFalse);
      expect(aboveMinimum.faltanteMinimo, 0);
      expect(aboveMinimum.esStockBajo, isFalse);
    });
  });
}
