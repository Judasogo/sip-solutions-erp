import 'package:flutter/material.dart';

import '../controllers/erp_controller.dart';
import '../models/money.dart';
import '../models/transaction_model.dart';
import 'generic_module_view.dart';

class KardexView extends StatefulWidget {
  final VoidCallback? onChanged;

  const KardexView({
    super.key,
    this.onChanged,
  });

  @override
  State<KardexView> createState() => _KardexViewState();
}

class _KardexViewState extends State<KardexView> {
  String _filtroTipo = 'TODOS';
  String _query = '';
  List<TransactionModel> _movimientos = [];
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final tipoParam = _filtroTipo == 'TODOS' ? null : _filtroTipo;
    try {
      final rows = await ErpController.instance.getMovimientos(tipo: tipoParam);
      if (!mounted) return;
      setState(() {
        _movimientos = rows;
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

  Future<void> _revertirMovimiento(TransactionModel mov) async {
    final id = mov.id;
    if (id == null) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Anular movimiento'),
        content: Text(mov.isAjuste
            ? '¿Deshacer el ajuste de ${mov.cantidad > 0 ? '+' : ''}${mov.cantidad} uds de "${mov.productoNombre}"?'
            : '¿Revertir ${mov.tipo.toLowerCase()} de ${mov.cantidad} uds de "${mov.productoNombre}"? Se ajustará el stock automáticamente.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Anular', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );

    if (ok != true) return;

    try {
      await ErpController.instance.eliminarMovimiento(id);
      await _cargar();
      widget.onChanged?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Movimiento revertido y stock actualizado.'),
          backgroundColor: AppColors.amber,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  Future<void> _marcarCobrada(TransactionModel mov) async {
    final id = mov.id;
    if (id == null) return;
    try {
      await ErpController.instance.cobrarVenta(id);
      await _cargar();
      widget.onChanged?.call();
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
        content: Text('Venta marcada como cobrada: ${fmtEuro(mov.totalConIva)}'),
        backgroundColor: AppColors.emerald,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final visibles = _movimientos.where((m) {
      if (q.isEmpty) return true;
      return m.productoNombre.toLowerCase().contains(q) ||
          m.contactoNombre.toLowerCase().contains(q) ||
          m.fechaCorta.toLowerCase().contains(q) ||
          m.estadoPago.toLowerCase().contains(q);
    }).toList();

    double totalFiltrado = 0;
    for (final m in visibles) {
      totalFiltrado += m.totalConIva;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Kardex & Movimientos', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const Text(
            'Trazabilidad de entradas y salidas (IVA 21% inc.)',
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
          const SizedBox(height: 12),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: cardBox(color: AppColors.surfaceAlt, radius: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('MOVIMIENTOS', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                    Text('${visibles.length}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text('TOTAL FILTRO (IVA INC.)', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                    Text(
                      fmtEuro(totalFiltrado),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.primaryBright),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final tipo in const ['TODOS', 'VENTA', 'COMPRA', 'AJUSTE']) ...[
                ChoiceChip(
                  label: Text(tipo, style: const TextStyle(fontSize: 12)),
                  selected: _filtroTipo == tipo,
                  onSelected: (_) {
                    setState(() {
                      _filtroTipo = tipo;
                      _cargando = true;
                    });
                    _cargar();
                  },
                ),
                const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: uiInput(
              hint: 'Buscar por producto, contacto o estado...',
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
                            Text('Error al cargar movimientos: $_error'),
                            TextButton(onPressed: _cargar, child: const Text('Intentar de nuevo')),
                          ],
                        ),
                      )
                    : visibles.isEmpty
                    ? const Center(
                        child: Text('No hay movimientos para el filtro actual.', style: TextStyle(color: AppColors.textMuted)),
                      )
                    : ListView.builder(
                        itemCount: visibles.length,
                        itemBuilder: (ctx, i) {
                          final m = visibles[i];
                          final esVenta = m.isVenta;
                          final esAjuste = m.isAjuste;
                          final colorTipo = esVenta ? AppColors.teal : AppColors.amber;
                          final unitConIva = m.cantidad != 0 ? (m.totalConIva / m.cantidad.abs()) : 0.0;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: cardBox(),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: colorTipo.withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: colorTipo.withValues(alpha: 0.6)),
                                      ),
                                      child: Text(
                                        m.tipo,
                                        style: TextStyle(color: colorTipo, fontSize: 10, fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        esAjuste
                                            ? '${m.productoNombre} · ${m.cantidad > 0 ? '+' : ''}${m.cantidad} uds'
                                            : '${m.productoNombre} · x${m.cantidad}',
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Text(
                                      fmtEuro(m.totalConIva),
                                      style: TextStyle(color: colorTipo, fontWeight: FontWeight.w900, fontSize: 15),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${m.contactoNombre} · ${m.fechaCorta} · Unit.: ${fmtEuro(unitConIva)}',
                                  style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: (m.estaPendienteCobro ? AppColors.danger : AppColors.emerald)
                                            .withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        m.estadoPago,
                                        style: TextStyle(
                                          color: m.estaPendienteCobro ? AppColors.danger : AppColors.emerald,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    if (esVenta && m.estaPendienteCobro)
                                      TextButton.icon(
                                        style: TextButton.styleFrom(
                                          foregroundColor: AppColors.emerald,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        onPressed: () => _marcarCobrada(m),
                                        icon: const Icon(Icons.check_circle_outline, size: 16),
                                        label: const Text('Cobrar', style: TextStyle(fontSize: 12)),
                                      ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Revertir movimiento',
                                      icon: const Icon(Icons.undo_rounded, color: AppColors.danger, size: 20),
                                      onPressed: () => _revertirMovimiento(m),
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
 