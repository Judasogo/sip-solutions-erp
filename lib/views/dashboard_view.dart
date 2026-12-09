import 'package:flutter/material.dart';

import '../controllers/erp_controller.dart';
import '../models/product.dart';
import '../models/transaction_model.dart';
import 'generic_module_view.dart';

class DashboardView extends StatefulWidget {
  final String perfil;
  final ValueChanged<String> onPerfilChanged;
  final ValueChanged<int> onNavigateTab;
  final VoidCallback onRefresh;

  const DashboardView({
    super.key,
    required this.perfil,
    required this.onPerfilChanged,
    required this.onNavigateTab,
    required this.onRefresh,
  });

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  String _periodo = 'Este mes';

  @override
  Widget build(BuildContext context) {
    final esAdmin = widget.perfil == 'Administrador';
    final horaNow = TimeOfDay.now().format(context);

    return FutureBuilder<DashboardSummary>(
      future: ErpController.instance.getDashboardSummary(periodo: _periodo),
      builder: (context, snapshot) {
        final d = snapshot.data ?? const DashboardSummary();
        final maxBar = d.ingresosConIva > d.comprasConIva ? d.ingresosConIva : d.comprasConIva;

        return RefreshIndicator(
          onRefresh: () async => widget.onRefresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: const Text('J', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('ERP Juan · IVA 21% inc.', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        Text(
                          'EN VIVO $horaNow · ${d.ventasCount} ventas · ${d.comprasCount} compras',
                          style: const TextStyle(fontSize: 11, color: AppColors.emerald, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  DropdownButtonHideUnderline(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: cardBox(color: AppColors.surfaceAlt, radius: 10),
                      child: DropdownButton<String>(
                        value: widget.perfil,
                        dropdownColor: AppColors.surface,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                        items: const [
                          DropdownMenuItem(value: 'Administrador', child: Text('Admin')),
                          DropdownMenuItem(value: 'Empleado', child: Text('Empleado')),
                        ],
                        onChanged: (v) {
                          if (v != null) widget.onPerfilChanged(v);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    onPressed: widget.onRefresh,
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final p in const ['Este mes', 'Esta semana', 'Hoy', 'Este año']) ...[
                      ChoiceChip(
                        label: Text(p, style: const TextStyle(fontSize: 12)),
                        selected: _periodo == p,
                        selectedColor: AppColors.primary,
                        onSelected: (_) => setState(() => _periodo = p),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (!esAdmin)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: cardBox(),
                  child: const Text(
                    'Modo Empleado activo: registra ventas/compras o consulta stock desde la barra inferior.',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                )
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: _KpiTile(
                        titulo: 'Por Cobrar (IVA inc.)',
                        valor: fmtEuro(d.porCobrarConIva),
                        sub: '${d.pendientes.length} pendientes',
                        color: AppColors.danger,
                        onTap: () => widget.onNavigateTab(3),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _KpiTile(
                        titulo: 'Ingresos (IVA inc.)',
                        valor: fmtEuro(d.ingresosConIva),
                        sub: '${d.ventasCount} ventas',
                        color: AppColors.emerald,
                        onTap: () => widget.onNavigateTab(1),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _KpiTile(
                        titulo: 'Valor Stock (IVA inc.)',
                        valor: fmtEuro(d.valorStockConIva),
                        sub: 'Inventario activo',
                        color: AppColors.primaryBright,
                        onTap: () => widget.onNavigateTab(2),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _KpiTile(
                        titulo: 'Stock Bajo',
                        valor: '${d.stockBajoCount} prod.',
                        sub: 'Requieren reposición',
                        color: AppColors.amber,
                        onTap: () => widget.onNavigateTab(2),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _KpiTile(
                        titulo: 'Margen Bruto (IVA inc.)',
                        valor: fmtEuro(d.margenBrutoConIva),
                        sub: 'Ventas - Coste',
                        color: AppColors.primaryBright,
                        onTap: () => widget.onNavigateTab(4),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _KpiTile(
                        titulo: 'Compras (IVA inc.)',
                        valor: fmtEuro(d.comprasConIva),
                        sub: '${d.comprasCount} compras',
                        color: AppColors.amber,
                        onTap: () => widget.onNavigateTab(4),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: cardBox(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Ventas vs Compras (IVA inc.) — $_periodo',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      const SizedBox(height: 12),
                      _Barra(label: 'Ventas', valor: d.ingresosConIva, max: maxBar <= 0 ? 1 : maxBar, color: AppColors.primaryBright),
                      const SizedBox(height: 10),
                      _Barra(label: 'Compras', valor: d.comprasConIva, max: maxBar <= 0 ? 1 : maxBar, color: AppColors.amber),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _KpiTile extends StatelessWidget {
  final String titulo;
  final String valor;
  final String sub;
  final Color color;
  final VoidCallback onTap;

  const _KpiTile({
    required this.titulo,
    required this.valor,
    required this.sub,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: cardBox(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: const TextStyle(color: AppColors.textMuted, fontSize: 12), overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            Text(valor, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text(sub, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _Barra extends StatelessWidget {
  final String label;
  final double valor;
  final double max;
  final Color color;

  const _Barra({required this.label, required this.valor, required this.max, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
            Text(fmtEuro(valor), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: (valor / max).clamp(0.0, 1.0),
            minHeight: 10,
            backgroundColor: AppColors.inputBg,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}
