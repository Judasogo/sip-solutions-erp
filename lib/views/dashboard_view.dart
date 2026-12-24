import 'package:flutter/material.dart';

import '../controllers/erp_controller.dart';
import '../models/money.dart';
import '../models/transaction_model.dart';
import 'generic_module_view.dart';

class DashboardView extends StatefulWidget {
  final String perfil;
  final ValueChanged<String> onPerfilChanged;
  final ValueChanged<int> onNavigateTab;
  final ValueChanged<String> onQuickOperacion;
  final VoidCallback onRefresh;

  const DashboardView({
    super.key,
    required this.perfil,
    required this.onPerfilChanged,
    required this.onNavigateTab,
    required this.onQuickOperacion,
    required this.onRefresh,
  });

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  late Future<DashboardData> _dashboard;

  @override
  void initState() {
    super.initState();
    _dashboard = ErpController.instance.getDashboardData(periodo: 'Este mes');
  }

  Future<void> _recargar() async {
    final request = ErpController.instance.getDashboardData(periodo: 'Este mes');
    setState(() => _dashboard = request);
    await request;
  }

  List<_MonthlyPoint> _calcularSerieMensual(List<TransactionModel> movimientos) {
    const mesesNombres = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];
    final now = DateTime.now();
    final puntos = <_MonthlyPoint>[];

    for (int offset = 5; offset >= 0; offset--) {
      final target = DateTime(now.year, now.month - offset, 1);
      double totalMes = 0;
      for (final m in movimientos) {
        if (!m.isVenta) continue;
        final dt = DateTime.tryParse(m.fechaIso);
        if (dt != null && dt.year == target.year && dt.month == target.month) {
          totalMes += m.totalConIva;
        }
      }
      puntos.add(_MonthlyPoint(label: mesesNombres[target.month - 1], valor: totalMes));
    }
    return puntos;
  }

  @override
  Widget build(BuildContext context) {
    final esAdmin = widget.perfil == 'Administrador';

    return FutureBuilder<DashboardData>(
      future: _dashboard,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return RefreshIndicator(
            onRefresh: _recargar,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 180),
                const Center(child: Text('No se pudo cargar el panel.')),
                Center(
                  child: TextButton(
                    onPressed: _recargar,
                    child: const Text('Intentar de nuevo'),
                  ),
                ),
              ],
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final d = snapshot.data!.summary;
        final movimientos = snapshot.data!.movimientos;
        final serieMensual = _calcularSerieMensual(movimientos);

        return RefreshIndicator(
          onRefresh: _recargar,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              // 1. Cabecera ejecutiva con botón '+' arriba a la derecha
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.primaryBright,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'J',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Flexible(
                              child: Text(
                                'ERP Juan',
                                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: AppColors.primaryBright.withValues(alpha: 0.5)),
                              ),
                              child: const Text(
                                'DARK UI',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryBright,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: AppColors.emerald,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            const Flexible(
                              child: Text(
                                'Cuentas & Alertas Activas · IVA 21%',
                                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  DropdownButtonHideUnderline(
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: cardBox(color: AppColors.surfaceAlt, radius: 10),
                      child: DropdownButton<String>(
                        value: widget.perfil,
                        dropdownColor: AppColors.surface,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white),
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
                  IconButton(
                    onPressed: widget.onRefresh,
                    icon: const Icon(Icons.refresh_rounded, size: 21, color: Colors.white70),
                    tooltip: 'Actualizar',
                  ),
                  // Botón '+' flotante en la esquina superior derecha con menú desplegable
                  PopupMenuButton<String>(
                    tooltip: 'Acción rápida',
                    color: AppColors.surface,
                    offset: const Offset(0, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: AppColors.border),
                    ),
                    onSelected: (modo) => widget.onQuickOperacion(modo),
                    itemBuilder: (context) => [
                      PopupMenuItem<String>(
                        value: 'VENTA',
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: AppColors.teal.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.point_of_sale_rounded, color: AppColors.teal, size: 18),
                            ),
                            const SizedBox(width: 10),
                            const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('Nueva Venta', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                Text('Clientes y colaboradores', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(height: 1),
                      PopupMenuItem<String>(
                        value: 'COMPRA',
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: AppColors.amber.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.add_shopping_cart_rounded, color: AppColors.amber, size: 18),
                            ),
                            const SizedBox(width: 10),
                            const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('Nueva Compra', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                Text('Solo proveedores', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.primaryBright,
                        borderRadius: BorderRadius.circular(11),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primaryBright.withValues(alpha: 0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.add_rounded, color: Colors.white, size: 24),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 2. Franja de alerta de deuda pendiente
              InkWell(
                onTap: esAdmin ? () => widget.onNavigateTab(3) : null,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: d.pendientes.isNotEmpty
                        ? AppColors.danger.withValues(alpha: 0.14)
                        : AppColors.surfaceAlt,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: d.pendientes.isNotEmpty
                          ? AppColors.danger.withValues(alpha: 0.5)
                          : AppColors.border,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: d.pendientes.isNotEmpty ? AppColors.danger : AppColors.textMuted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${d.pendientes.length} Deuda(s) Pendiente(s) · Cobrar ${fmtEuro(d.porCobrarConIva)}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.primaryBright),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              if (!esAdmin)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: cardBox(),
                  child: const Text(
                    'Modo Empleado activo: pulsa el botón + arriba a la derecha para registrar una Nueva Venta o Nueva Compra, o revisa inventario en Stock.',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                )
              else ...[
                // 3. Cuadrícula 2x2 de KPIs ejecutivos
                Row(
                  children: [
                    Expanded(
                      child: _ExecutiveKpiCard(
                        titulo: 'Por Cobrar',
                        valor: fmtEuro(d.porCobrarConIva),
                        subtitulo: '${d.pendientes.length} Pendientes (${fmtEuro(d.porCobrarConIva)})',
                        subColor: d.pendientes.isNotEmpty ? AppColors.danger : AppColors.textMuted,
                        borderColor: d.pendientes.isNotEmpty
                            ? AppColors.danger.withValues(alpha: 0.55)
                            : AppColors.border,
                        icon: Icons.access_time_rounded,
                        iconColor: AppColors.danger,
                        onTap: () => widget.onNavigateTab(3),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ExecutiveKpiCard(
                        titulo: 'Ingresos',
                        valor: fmtEuro(d.ingresosConIva),
                        subtitulo: '+${fmtEuro(d.ingresosConIva)} este mes',
                        subColor: AppColors.emerald,
                        icon: Icons.euro_rounded,
                        iconColor: AppColors.primaryBright,
                        onTap: () => widget.onQuickOperacion('VENTA'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _ExecutiveKpiCard(
                        titulo: 'Valor Stock',
                        valor: fmtEuro(d.valorStockConIva),
                        subtitulo: 'En inventario activo',
                        subColor: AppColors.textMuted,
                        icon: Icons.inventory_2_outlined,
                        iconColor: AppColors.primaryBright,
                        onTap: () => widget.onNavigateTab(2),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ExecutiveKpiCard(
                        titulo: 'Stock Bajo',
                        valor: '${d.stockBajoCount} Prod.',
                        subtitulo: d.stockBajoCount > 0 ? 'Requieren reposición' : 'Stock óptimo',
                        subColor: d.stockBajoCount > 0 ? AppColors.amber : AppColors.emerald,
                        icon: Icons.error_outline_rounded,
                        iconColor: AppColors.amber,
                        onTap: () => widget.onNavigateTab(2),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 4. Tarjeta Próximos Vencimientos de Cobro
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: cardBox(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.notifications_none_rounded, color: AppColors.amber, size: 18),
                              SizedBox(width: 6),
                              Text(
                                'Próximos Vencimientos de Cobro',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.amber),
                              ),
                            ],
                          ),
                          InkWell(
                            onTap: () => d.pendientes.isEmpty
                                ? widget.onQuickOperacion('VENTA')
                                : widget.onNavigateTab(3),
                            child: Text(
                              d.pendientes.isEmpty ? '+ Nuevo' : 'Ver Todo',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryBright,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (d.pendientes.isEmpty)
                        const Text(
                          'Sin cobros pendientes. ¡Todo al día!',
                          style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                        )
                      else
                        for (final p in d.pendientes.take(3)) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppColors.inputBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${p.contactoNombre} · ${p.productoNombre} (x${p.cantidad})',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  fmtEuro(p.totalConIva),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.danger,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 5. Gráfica Rendimiento de Ventas (EUR €)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: cardBox(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Rendimiento de Ventas',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Ingresos vs Cuentas cobradas (IVA inc.)',
                                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppColors.inputBg,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: const Text(
                              'EUR (€)',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryBright,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 155,
                        width: double.infinity,
                        child: _SalesLineChart(points: serieMensual),
                      ),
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

class _ExecutiveKpiCard extends StatelessWidget {
  final String titulo;
  final String valor;
  final String subtitulo;
  final Color subColor;
  final Color? borderColor;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;

  const _ExecutiveKpiCard({
    required this.titulo,
    required this.valor,
    required this.subtitulo,
    required this.subColor,
    this.borderColor,
    required this.icon,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor ?? AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600),
                ),
                Icon(icon, size: 17, color: iconColor),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              valor,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            Text(
              subtitulo,
              style: TextStyle(color: subColor, fontSize: 11, fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthlyPoint {
  final String label;
  final double valor;

  const _MonthlyPoint({required this.label, required this.valor});
}

class _SalesLineChart extends StatelessWidget {
  final List<_MonthlyPoint> points;

  const _SalesLineChart({required this.points});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SalesChartPainter(points: points),
      child: const SizedBox.expand(),
    );
  }
}

class _SalesChartPainter extends CustomPainter {
  final List<_MonthlyPoint> points;

  _SalesChartPainter({required this.points});

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const leftPad = 36.0;
    const rightPad = 14.0;
    const topPad = 10.0;
    const bottomPad = 24.0;

    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;
    if (chartW <= 0 || chartH <= 0) return;

    double maxVal = 0;
    for (final p in points) {
      if (p.valor > maxVal) maxVal = p.valor;
    }
    if (maxVal <= 0) maxVal = 100;

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1;

    // Líneas horizontales y etiquetas Y
    for (int step = 0; step <= 4; step++) {
      final ratio = step / 4.0;
      final y = topPad + chartH - (chartH * ratio);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + chartW, y), gridPaint);

      final valLabel = (maxVal * ratio).round().toString();
      final tp = TextPainter(
        text: TextSpan(
          text: valLabel,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y - tp.height / 2));
    }

    final offsets = <Offset>[];
    final stepX = points.length > 1 ? chartW / (points.length - 1) : chartW;

    for (int i = 0; i < points.length; i++) {
      final x = leftPad + (stepX * i);
      final normalized = (points[i].valor / maxVal).clamp(0.0, 1.0);
      final y = topPad + chartH - (chartH * normalized);
      offsets.add(Offset(x, y));

      final labelPainter = TextPainter(
        text: TextSpan(
          text: points[i].label,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      labelPainter.paint(canvas, Offset(x - labelPainter.width / 2, topPad + chartH + 6));
    }

    // Área sombreada bajo la curva
    final fillPath = Path()..moveTo(offsets.first.dx, topPad + chartH);
    for (final o in offsets) {
      fillPath.lineTo(o.dx, o.dy);
    }
    fillPath.lineTo(offsets.last.dx, topPad + chartH);
    fillPath.close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppColors.primaryBright.withValues(alpha: 0.32),
          AppColors.primaryBright.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(leftPad, topPad, chartW, chartH));

    canvas.drawPath(fillPath, fillPaint);

    // Línea principal azul
    final linePath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (int i = 1; i < offsets.length; i++) {
      linePath.lineTo(offsets[i].dx, offsets[i].dy);
    }

    final linePaint = Paint()
      ..color = AppColors.primaryBright
      ..strokeWidth = 2.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(linePath, linePaint);

    // Puntos en cada mes
    final outerDot = Paint()..color = AppColors.primaryBright;
    final innerDot = Paint()..color = AppColors.bg;
    for (final o in offsets) {
      canvas.drawCircle(o, 4.2, outerDot);
      canvas.drawCircle(o, 2.0, innerDot);
    }
  }

  @override
  bool shouldRepaint(covariant _SalesChartPainter oldDelegate) => true;
}
