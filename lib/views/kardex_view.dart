import 'package:flutter/material.dart';

import '../controllers/erp_controller.dart';
import '../models/product.dart';
import '../models/transaction_model.dart';
import 'generic_module_view.dart';

class KardexView extends StatefulWidget {
  const KardexView({super.key});

  @override
  State<KardexView> createState() => _KardexViewState();
}

class _KardexViewState extends State<KardexView> {
  String _filtro = 'TODOS';
  List<TransactionModel> _movs = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final rows = await ErpController.instance.getMovimientos(tipo: _filtro);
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
          const Text('Movimientos & Kardex (IVA inc.)', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final t in const ['TODOS', 'VENTA', 'COMPRA', 'AJUSTE']) ...[
                  ChoiceChip(
                    label: Text(t, style: const TextStyle(fontSize: 12)),
                    selected: _filtro == t,
                    onSelected: (_) {
                      setState(() => _filtro = t);
                      _cargar();
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView.builder(
              itemCount: _movs.length,
              itemBuilder: (ctx, i) {
                final m = _movs[i];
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
                            Text('${m.tipo} · ${m.productoNombre} (${m.cantidad} uds)',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                            Text('${m.contactoNombre} · ${m.estadoPago} · ${m.fechaCorta}',
                                style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                          ],
                        ),
                      ),
                      Text(
                        fmtEuro(m.totalConIva),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: m.isVenta ? AppColors.emerald : AppColors.amber,
                        ),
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
