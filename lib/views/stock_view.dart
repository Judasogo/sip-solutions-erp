import 'package:flutter/material.dart';

import '../controllers/erp_controller.dart';
import '../models/product.dart';
import 'generic_module_view.dart';

class StockView extends StatefulWidget {
  final VoidCallback onChanged;
  final ValueChanged<int> onGoTab;

  const StockView({super.key, required this.onChanged, required this.onGoTab});

  @override
  State<StockView> createState() => _StockViewState();
}

class _StockViewState extends State<StockView> {
  String _query = '';
  bool _soloBajo = false;
  List<Product> _productos = [];
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    final rows = await ErpController.instance.getProducts();
    if (!mounted) return;
    setState(() {
      _productos = rows;
      _cargando = false;
    });
  }

  void _dialogoProducto({Product? existente}) {
    final isEdit = existente != null;
    final nomCtrl = TextEditingController(text: existente?.nombre ?? '');
    final provCtrl = TextEditingController(text: existente?.proveedor ?? '');
    final stockCtrl = TextEditingController(text: '${existente?.stock ?? 10}');
    final minCtrl = TextEditingController(text: '${existente?.stockMinimo ?? 5}');
    final costeCtrl = TextEditingController(
      text: (existente?.costeConIva ?? 5.0).toStringAsFixed(2).replaceAll('.', ','),
    );
    final pvpCtrl = TextEditingController(
      text: (existente?.pvpConIva ?? 12.0).toStringAsFixed(2).replaceAll('.', ','),
    );
    final colabCtrl = TextEditingController(
      text: (existente?.colaboradorConIva ?? 9.5).toStringAsFixed(2).replaceAll('.', ','),
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(isEdit ? 'Editar Producto (IVA inc.)' : 'Nuevo Producto (IVA inc.)'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nomCtrl, decoration: uiInput(label: 'Nombre')),
              const SizedBox(height: 10),
              TextField(controller: provCtrl, decoration: uiInput(label: 'Proveedor habitual')),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: stockCtrl,
                      keyboardType: TextInputType.number,
                      decoration: uiInput(label: 'Stock'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: minCtrl,
                      keyboardType: TextInputType.number,
                      decoration: uiInput(label: 'Mínimo'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: costeCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: uiInput(label: 'Coste IVA inc.'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: pvpCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: uiInput(label: 'PVP IVA inc.'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: colabCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: uiInput(label: 'Colaborador IVA inc.'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.teal, foregroundColor: Colors.black),
            onPressed: () async {
              final nombre = nomCtrl.text.trim();
              if (nombre.isEmpty) return;

              final st = int.tryParse(stockCtrl.text.trim()) ?? 0;
              final mn = int.tryParse(minCtrl.text.trim()) ?? 5;
              final cIva = double.tryParse(costeCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
              final pIva = double.tryParse(pvpCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
              final colIva = double.tryParse(colabCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;

              if (isEdit && existente.id != null) {
                await ErpController.instance.editProductConIva(
                  id: existente.id!,
                  nombre: nombre,
                  proveedor: provCtrl.text.trim(),
                  stock: st,
                  stockMinimo: mn,
                  costeConIva: cIva,
                  pvpConIva: pIva,
                  colaboradorConIva: colIva,
                );
              } else {
                await ErpController.instance.addProductConIva(
                  nombre: nombre,
                  proveedor: provCtrl.text.trim(),
                  stock: st,
                  stockMinimo: mn,
                  costeConIva: cIva,
                  pvpConIva: pIva,
                  colaboradorConIva: colIva,
                );
              }

              if (!context.mounted) return;
              Navigator.pop(ctx);
              await _cargar();
              widget.onChanged();
            },
            child: const Text('Guardar', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final valorTotal = _productos.fold<double>(0, (acc, p) => acc + (p.stock * p.pvpConIva));
    final bajos = _productos.where((p) => p.esStockBajo).toList();
    final filtrados = _productos
        .where((p) => p.nombre.toLowerCase().contains(_query.trim().toLowerCase()) && (!_soloBajo || p.esStockBajo))
        .toList();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Inventario y tarifas', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.teal, foregroundColor: Colors.black),
                onPressed: () => _dialogoProducto(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Producto', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: cardBox(),
                  child: Text('Valor inv. (IVA inc.): ${fmtEuro(valorTotal)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 10),
              FilterChip(
                label: Text('Stock bajo (${bajos.length})'),
                selected: _soloBajo,
                onSelected: (v) => setState(() => _soloBajo = v),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: uiInput(hint: 'Buscar producto...', prefixIcon: const Icon(Icons.search, size: 18)),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _cargando
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    itemCount: filtrados.length,
                    itemBuilder: (ctx, i) {
                      final p = filtrados[i];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: cardBox(border: p.esStockBajo ? AppColors.amber : AppColors.border),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(p.nombre, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                ),
                                Text(
                                  '${p.stock} / ${p.stockMinimo} mín.',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: p.esStockBajo ? AppColors.danger : AppColors.emerald,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Coste ${fmtEuro(p.costeConIva)} · PVP ${fmtEuro(p.pvpConIva)} · Colab. ${fmtEuro(p.colaboradorConIva)} · margen ${p.margenPctConIva.toStringAsFixed(1)}% (IVA inc.)',
                              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (p.esStockBajo && p.id != null)
                                  OutlinedButton(
                                    onPressed: () async {
                                      await ErpController.instance.restockProduct(p.id!);
                                      await _cargar();
                                      widget.onChanged();
                                    },
                                    child: Text('Reponer +${p.faltanteMinimo}'),
                                  ),
                                OutlinedButton(
                                  onPressed: () => _dialogoProducto(existente: p),
                                  child: const Text('Editar'),
                                ),
                                if (p.id != null)
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                                    onPressed: () async {
                                      await ErpController.instance.removeProduct(p.id!);
                                      await _cargar();
                                      widget.onChanged();
                                    },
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
