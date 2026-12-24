import 'package:flutter/material.dart';

import '../controllers/erp_controller.dart';
import '../models/money.dart';
import '../models/transaction_model.dart';
import 'generic_module_view.dart';

class CobrosView extends StatefulWidget {
  final VoidCallback onChanged;

  const CobrosView({
    super.key,
    required this.onChanged,
  });

  @override
  State<CobrosView> createState() => _CobrosViewState();
}

class _CobrosViewState extends State<CobrosView> {
  List<TransactionModel> _pendientes = [];
  String _query = '';
  bool _ordenMayorImporte = true;
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final list = await ErpController.instance.getCobrosPendientes();
      if (!mounted) return;
      setState(() {
        _pendientes = list;
        _error = null;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _cargando = false;
      });
    }
  }

  Future<void> _confirmarCobro(TransactionModel mov) async {
    final id = mov.id;
    if (id == null) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Confirmar cobro'),
        content: Text(
          '¿Registrar como cobrada la venta a ${mov.contactoNombre} por ${fmtEuro(mov.totalConIva)} (IVA 21% inc.)?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.emerald,
              foregroundColor: Colors.black,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí, Cobrado', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );

    if (ok != true) return;

    try {
      await ErpController.instance.cobrarVenta(id);
      await _cargar();
      widget.onChanged();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Bad state: ', '')),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Cobro registrado: ${fmtEuro(mov.totalConIva)} (${mov.contactoNombre})'),
        backgroundColor: AppColors.emerald,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final visibles = _pendientes.where((m) {
      if (q.isEmpty) return true;
      return m.contactoNombre.toLowerCase().contains(q) ||
          m.productoNombre.toLowerCase().contains(q) ||
          m.fechaCorta.toLowerCase().contains(q);
    }).toList();

    if (_ordenMayorImporte) {
      visibles.sort((a, b) => b.totalConIva.compareTo(a.totalConIva));
    } else {
      visibles.sort((a, b) => a.fechaIso.compareTo(b.fechaIso));
    }

    double totalPendiente = 0;
    final deudoresUnicos = <String>{};
    for (final m in _pendientes) {
      totalPendiente += m.totalConIva;
      deudoresUnicos.add(m.contactoNombre);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Cuentas por Cobrar', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const Text(
            'Gestión de ventas pendientes de liquidación (IVA 21% inc.)',
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
          const SizedBox(height: 12),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: totalPendiente > 0
                    ? AppColors.danger.withValues(alpha: 0.55)
                    : AppColors.emerald.withValues(alpha: 0.5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'TOTAL POR COBRAR (IVA INC.)',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textMuted),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: (totalPendiente > 0 ? AppColors.danger : AppColors.emerald).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        totalPendiente > 0 ? '${_pendientes.length} pendientes' : 'Al día',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: totalPendiente > 0 ? AppColors.danger : AppColors.emerald,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  fmtEuro(totalPendiente),
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: totalPendiente > 0 ? AppColors.danger : AppColors.emerald,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Base: ${fmtEuro(sinIva(totalPendiente))} · IVA 21%: ${fmtEuro(ivaDeTotal(totalPendiente))} · ${deudoresUnicos.length} clientes',
                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          Row(
            children: [
              ChoiceChip(
                label: const Text('Mayor importe', style: TextStyle(fontSize: 12)),
                selected: _ordenMayorImporte,
                onSelected: (_) => setState(() => _ordenMayorImporte = true),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Más antiguos', style: TextStyle(fontSize: 12)),
                selected: !_ordenMayorImporte,
                onSelected: (_) => setState(() => _ordenMayorImporte = false),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: uiInput(
              hint: 'Buscar por cliente, colaborador o artículo...',
              prefixIcon: const Icon(Icons.search, size: 18),
            ),
          ),
          const SizedBox(height: 10),

          Expanded(
            child: _cargando
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Error al cargar cobros: $_error'),
                            TextButton(onPressed: _cargar, child: const Text('Intentar de nuevo')),
                          ],
                        ),
                      )
                    : visibles.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              size: 42,
                              color: AppColors.emerald.withValues(alpha: 0.7),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'No hay cobros pendientes.',
                              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        itemCount: visibles.length,
                        itemBuilder: (ctx, i) {
                          final m = visibles[i];
                          final unitConIva = m.cantidad > 0 ? (m.totalConIva / m.cantidad) : 0.0;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.danger.withValues(alpha: 0.45)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            m.contactoNombre,
                                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${m.productoNombre} · ${m.cantidad} uds · ${m.fechaCorta}',
                                            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          fmtEuro(m.totalConIva),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 16,
                                            color: AppColors.danger,
                                          ),
                                        ),
                                        const Text(
                                          'IVA inc.',
                                          style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Unit.: ${fmtEuro(unitConIva)}',
                                      style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                                    ),
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.emerald,
                                        foregroundColor: Colors.black,
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: () => _confirmarCobro(m),
                                      icon: const Icon(Icons.check_circle_rounded, size: 16),
                                      label: const Text(
                                        'Marcar Cobrado',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                                      ),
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