import 'package:flutter_test/flutter_test.dart';
import 'package:erp_juan/models/transaction_model.dart';

void main() {
  test('reads the unit-cost snapshot from a transaction row', () {
    final transaction = TransactionModel.fromMap({
      'id': 42,
      'tipo': 'VENTA',
      'cantidad': 2,
      'total': 24.2,
      'coste_unitario': 5.5,
      'estado_pago': 'Pagado',
      'fecha': '2026-12-24T12:00:00.000',
    });

    expect(transaction.costeUnitarioBase, 5.5);
  });

  test('identifies stock adjustment movements', () {
    final transaction = TransactionModel.fromMap({
      'id': 43,
      'tipo': 'AJUSTE',
      'cantidad': -2,
      'total': 10,
      'estado_pago': 'Pagado',
      'fecha': '2026-12-24T12:00:00.000',
    });

    expect(transaction.isAjuste, isTrue);
  });
}
