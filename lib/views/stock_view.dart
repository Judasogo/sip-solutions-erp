import 'package:flutter/material.dart';

import '../controllers/erp_controller.dart';
import '../models/money.dart';
import '../models/product.dart';
import 'generic_module_view.dart';

double? _parseEuroStock(String raw) {
  final cleaned = raw.trim().replaceAll('€', '').replaceAll(' ', '').replaceAll(',', '.');
  final value = double.tryParse(cleaned);
  return value != null && value.isFinite ? value : null;
}

class StockView extends StatefulWidget {
  final VoidCallback onChanged;
  final ValueChanged<int> onGoTab;

  const StockView({
    super.key,
    required this.onChanged,
    required this.onGoTab,
  });

  @override
  State<StockView> createState() => _StockViewState();
}

class _StockViewState extends State<StockView> {
  List<Product> _productos = [];
  String _query = '';
  bool _soloStockBajo = false;
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final list = await ErpController.instance.getProducts();
      if (!mounted) return;
      setState(() {
        _productos = list;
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

  Future<void> _reponerAlMinimo(Product p) async {
    if (p.id == null) return;
    try {
      final res = await ErpController.instance.restockProduct(p.id!);
      await _cargar();
      widget.onChanged();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Repuesto: +${res['cantidad']} uds de ${res['nombre']} (Stock actual: ${res['nuevoStock']})',
          ),
          backgroundColor: AppColors.emerald,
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

  void _dialogoProducto({Product? existente}) {
    final isEdit = existente != null;
    final nombreCtrl = TextEditingController(text: existente?.nombre ?? '');
    final provCtrl = TextEditingController(text: existente?.proveedor ?? '');
    final stockCtrl = TextEditingController(text: '${existente?.stock ?? 0}');
    final minCtrl = TextEditingController(text: '${existente?.stockMinimo ?? 5}');
    final costeCtrl = TextEditingController(
      text: (existente?.costeConIva ?? 0).toStringAsFixed(2).replaceAll('.', ','),
    );
    final pvpCtrl = TextEditingController(
      text: (existente?.pvpConIva ?? 0).toStringAsFixed(2).replaceAll('.', ','),
    );
    final colabCtrl = TextEditingController(
      text: (existente?.colaboradorConIva ?? 0).toStringAsFixed(2).replaceAll('.', ','),
    );

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) {
          final costeVal = _parseEuroStock(costeCtrl.text) ?? 0.0;
          final pvpVal = _parseEuroStock(pvpCtrl.text) ?? 0.0;
          final margenUnit = pvpVal - costeVal;

          return AlertDialog(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Text(isEdit ? 'Editar Producto' : 'Nuevo Producto (IVA 21% inc.)'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nombreCtrl,
                    decoration: uiInput(label: 'Nombre del artículo'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: provCtrl,
                    decoration: uiInput(label: 'Proveedor habitual (opcional)'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: stockCtrl,
                          keyboardType: TextInputType.number,
                          decoration: uiInput(label: 'Stock actual'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: minCtrl,
                          keyboardType: TextInputType.number,
                          decoration: uiInput(label: 'Stock mínimo'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: costeCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setDlg(() {}),
                    decoration: uiInput(label: 'Coste unitario (IVA 21% inc.)'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: pvpCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setDlg(() {}),
                          decoration: uiInput(label: 'PVP Cliente (IVA inc.)'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: colabCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setDlg(() {}),
                          decoration: uiInput(label: 'Tarifa Colab. (IVA inc.)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PVP sin IVA: ${fmtEuro(sinIva(pvpVal))} · Margen PVP: ${fmtEuro(margenUnit)}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: margenUnit >= 0 ? AppColors.emerald : AppColors.danger,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBright,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  final nombre = nombreCtrl.text.trim();
                  if (nombre.isEmpty) return;

                  final stock = int.tryParse(stockCtrl.text.trim());
                  final stockMin = int.tryParse(minCtrl.text.trim());
                  final coste = _parseEuroStock(costeCtrl.text);
                  final pvp = _parseEuroStock(pvpCtrl.text);
                  final colabRaw = _parseEuroStock(colabCtrl.text);
                  if (stock == null ||
                      stock < 0 ||
                      stockMin == null ||
                      stockMin < 0 ||
                      coste == null ||
                      coste < 0 ||
                      pvp == null ||
                      pvp < 0 ||
                      colabRaw == null ||
                      colabRaw < 0) {
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      const SnackBar(
                        content: Text('Revisa stock y precios: deben ser números válidos no negativos.'),
                        backgroundColor: AppColors.danger,
                      ),
                    );
                    return;
                  }
                  final colab = colabRaw > 0 ? colabRaw : pvp;

                  try {
                    if (isEdit && existente.id != null) {
                      await ErpController.instance.editProductConIva(
                        id: existente.id!,
                        nombre: nombre,
                        proveedor: provCtrl.text.trim(),
                        stock: stock,
                        stockMinimo: stockMin,
                        costeConIva: coste,
                        pvpConIva: pvp,
                        colaboradorConIva: colab,
                      );
                    } else {
                      await ErpController.instance.addProductConIva(
                        nombre: nombre,
                        proveedor: provCtrl.text.trim(),
                        stock: stock,
                        stockMinimo: stockMin,
                        costeConIva: coste,
                        pvpConIva: pvp,
                        colaboradorConIva: colab,
                      );
                    }
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      SnackBar(
                        content: Text(e.toString().replaceFirst('Invalid argument(s): ', '')),
                        backgroundColor: AppColors.danger,
                      ),
                    );
                    return;
                  }

                  if (!context.mounted) return;
                  Navigator.pop(ctx);
                  await _cargar();
                  widget.onChanged();
                  if (!mounted) return;
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    SnackBar(
                      content: Text(isEdit ? 'Producto actualizado: $nombre' : 'Producto creado: $nombre'),
                      backgroundColor: AppColors.emerald,
                    ),
                  );
                },
                child: Text(isEdit ? 'Actualizar' : 'Guardar', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          );
        },
      ),
    ).whenComplete(() {
      nombreCtrl.dispose();
      provCtrl.dispose();
      stockCtrl.dispose();
      minCtrl.dispose();
      costeCtrl.dispose();
      pvpCtrl.dispose();
      colabCtrl.dispose();
    });
  }

  Future<void> _confirmarEliminar(Product p) async {
    if (p.id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Eliminar producto'),
        content: Text('¿Seguro que deseas eliminar "${p.nombre}" del catálogo?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (ok == true) {
      await ErpController.instance.removeProduct(p.id!);
      await _cargar();
      widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final visibles = _productos.where((p) {
      if (_soloStockBajo && !p.esStockBajo) return false;
      if (q.isEmpty) return true;
      return p.nombre.toLowerCase().contains(q) || p.proveedor.toLowerCase().contains(q);
    }).toList();

    final bajosCount = _productos.where((p) => p.esStockBajo).length;
    double valorTotalPvp = 0;
    for (final p in _productos) {
      valorTotalPvp += p.stock * p.pvpConIva;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Catálogo & Stock', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  Text('Precios con IVA 21% incluido', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                ],
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBright,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => _dialogoProducto(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Nuevo', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Resumen ejecutivo del inventario
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: cardBox(color: AppColors.surfaceAlt, radius: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _MiniStat(label: 'Artículos', value: '${_productos.length}', color: Colors.white),
                _MiniStat(
                  label: 'Stock Bajo',
                  value: '$bajosCount',
                  color: bajosCount > 0 ? AppColors.amber : AppColors.emerald,
                ),
                _MiniStat(label: 'Valor PVP', value: fmtEuro(valorTotalPvp), color: AppColors.primaryBright),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Filtros y búsqueda
          Row(
            children: [
              ChoiceChip(
                label: Text('Todos (${_productos.length})', style: const TextStyle(fontSize: 12)),
                selected: !_soloStockBajo,
                onSelected: (_) => setState(() => _soloStockBajo = false),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text('Stock Bajo ($bajosCount)', style: const TextStyle(fontSize: 12)),
                selected: _soloStockBajo,
                selectedColor: AppColors.amber.withValues(alpha: 0.28),
                onSelected: (_) => setState(() => _soloStockBajo = true),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: uiInput(
              hint: 'Buscar por producto o proveedor...',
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
                            Text('Error al cargar productos: $_error'),
                            TextButton(onPressed: _cargar, child: const Text('Intentar de nuevo')),
                          ],
                        ),
                      )
                : visibles.isEmpty
                    ? Center(
                        child: Text(
                          _soloStockBajo
                              ? 'No hay productos por debajo del stock mínimo.'
                              : 'No hay productos registrados.',
                          style: const TextStyle(color: AppColors.textMuted),
                        ),
                      )
                    : ListView.builder(
                        itemCount: visibles.length,
                        itemBuilder: (ctx, i) {
                          final p = visibles[i];
                          final bajo = p.esStockBajo;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: bajo ? AppColors.amber.withValues(alpha: 0.7) : AppColors.border,
                              ),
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
                                            p.nombre,
                                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                                          ),
                                          if (p.proveedor.trim().isNotEmpty)
                                            Text(
                                              'Prov: ${p.proveedor}',
                                              style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: (bajo ? AppColors.amber : AppColors.emerald).withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: (bajo ? AppColors.amber : AppColors.emerald).withValues(alpha: 0.6),
                                        ),
                                      ),
                                      child: Text(
                                        'Stock: ${p.stock} / mín ${p.stockMinimo}',
                                        style: TextStyle(
                                          color: bajo ? AppColors.amber : AppColors.emerald,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    _PriceBadge('PVP: ${fmtEuro(p.pvpConIva)}', AppColors.primaryBright),
                                    _PriceBadge('Colab: ${fmtEuro(p.colaboradorConIva)}', AppColors.teal),
                                    _PriceBadge('Coste: ${fmtEuro(p.costeConIva)}', AppColors.textMuted),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    if (bajo)
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.amber,
                                          foregroundColor: Colors.black,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        onPressed: () => _reponerAlMinimo(p),
                                        icon: const Icon(Icons.bolt_rounded, size: 16),
                                        label: Text(
                                          'Reponer (+${p.faltanteMinimo})',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                    const Spacer(),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.primaryBright,
                                        side: const BorderSide(color: AppColors.border),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: () => _dialogoProducto(existente: p),
                                      icon: const Icon(Icons.edit_outlined, size: 15),
                                      label: const Text('Editar', style: TextStyle(fontSize: 12)),
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.delete_outline, color: AppColors.danger, size: 20),
                                      onPressed: () => _confirmarEliminar(p),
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

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MiniStat({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: color)),
      ],
    );
  }
}

class _PriceBadge extends StatelessWidget {
  final String text;
  final Color color;

  const _PriceBadge(this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.inputBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}