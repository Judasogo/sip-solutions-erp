import 'package:flutter/material.dart';

import '../controllers/erp_controller.dart';
import '../models/product.dart';
import '../models/transaction_model.dart';
import 'generic_module_view.dart';

class CobrosView extends StatefulWidget {
  final VoidCallback onChanged;
  const CobrosView({super.key, required this.onChanged});

  @override
  State<CobrosView> createState() => _CobrosViewState();
}

class _CobrosViewState extends State<CobrosView> {
  List<TransactionModel> _pendientes = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final items = await ErpController.instance.getCobrosPendientes();
    if (!mounted) return;
    setState(() => _pendientes = items);
  }

  @override
  Widget build(BuildContext context) {
    final totalPendiente = _pendientes.fold<double>(0, (acc, m) => acc + m.totalConIva);

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cobros pendientes: ${fmtEuro(totalPendiente)} (IVA inc.)',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _pendientes.isEmpty
                ? const Center(child: Text('Sin cobros pendientes', style: TextStyle(color: AppColors.textMuted)))
                : ListView.builder(
                    itemCount: _pendientes.length,
                    itemBuilder: (ctx, i) {
                      final m = _pendientes[i];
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
                                  Text('${m.contactoNombre} · ${m.productoNombre}',
                                      style: const TextStyle(fontWeight: FontWeight.bold)),
                                  Text('${m.cantidad} uds · ${m.fechaCorta}',
                                      style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(fmtEuro(m.totalConIva), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                                if (m.id != null)
                                  TextButton(
                                    onPressed: () async {
                                      await ErpController.instance.cobrarVenta(m.id!);
                                      await _cargar();
                                      widget.onChanged();
                                    },
                                    child: const Text('Cobrar'),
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
