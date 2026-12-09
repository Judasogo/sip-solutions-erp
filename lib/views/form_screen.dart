import 'package:flutter/material.dart';

import '../controllers/erp_controller.dart';
import '../models/product.dart';
import '../models/transaction_model.dart';
import 'generic_module_view.dart';

class FormScreen extends StatefulWidget {
  final VoidCallback onChanged;
  final ValueChanged<int> onGoTab;

  const FormScreen({
    super.key,
    required this.onChanged,
    required this.onGoTab,
  });

  @override
  State<FormScreen> createState() => _FormScreenState();
}

class _FormScreenState extends State<FormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _cantidadCtrl = TextEditingController(text: '1');
  final _importeUnitConIvaCtrl = TextEditingController(text: '0,00');
  final _filtroProdCtrl = TextEditingController();

  String _modo = 'VENTA'; // 'VENTA' | 'COMPRA'
  List<Product> _productos = [];
  List<ContactModel> _contactosFiltrados = [];
  List<TransactionModel> _recientes = [];
  int? _productoId;
  int? _contactoId;
  bool _pagadoEnActo = true;
  bool _procesando = false;
  String? _feedback;

  @override
  void initState() {
    super.initState();
    _cargarDatos();
  }

  @override
  void dispose() {
    _cantidadCtrl.dispose();
    _importeUnitConIvaCtrl.dispose();
    _filtroProdCtrl.dispose();
    super.dispose();
  }

  bool get _esVenta => _modo == 'VENTA';

  Product? get _productoActual {
    if (_productos.isEmpty) return null;
    return _productos.firstWhere(
      (p) => p.id == _productoId,
      orElse: () => _productos.first,
    );
  }

  ContactModel? get _contactoActual {
    if (_contactoId == null) return null;
    for (final c in _contactosFiltrados) {
      if (c.id == _contactoId) return c;
    }
    return null;
  }

  List<Product> get _productosBuscados {
    final q = _filtroProdCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return _productos;
    final res = _productos
        .where((p) => p.nombre.toLowerCase().contains(q) || p.proveedor.toLowerCase().contains(q))
        .toList();
    return res.isNotEmpty ? res : _productos;
  }

  void _syncImporteUnitario(Product prod) {
    final valor = _esVenta
        ? prod.precioVentaConIva(esColaborador: _contactoActual?.esColaborador == true)
        : prod.costeConIva;
    _importeUnitConIvaCtrl.text = valor.toStringAsFixed(2).replaceAll('.', ',');
  }

  Future<void> _cargarDatos({bool resetCantidad = false}) async {
    final prods = await ErpController.instance.getProducts();
    final contactos = _esVenta
        ? await ErpController.instance.getContactosParaVentas()
        : await ErpController.instance.getProveedoresParaCompras();
    final movs = await ErpController.instance.getMovimientos(tipo: _modo);

    if (!mounted) return;
    setState(() {
      _productos = prods;
      _contactosFiltrados = contactos;
      _recientes = movs.take(5).toList();
      if (resetCantidad) _cantidadCtrl.text = '1';

      if (_contactoId != null && !contactos.any((c) => c.id == _contactoId)) {
        _contactoId = null;
      }

      if (prods.isNotEmpty) {
        if (_productoId == null || !prods.any((p) => p.id == _productoId)) {
          _productoId = prods.first.id;
        }
        _syncImporteUnitario(_productoActual!);
      }
    });
  }

  Future<void> _cambiarModo(String nuevoModo) async {
    if (_modo == nuevoModo) return;
    _filtroProdCtrl.clear();
    setState(() {
      _modo = nuevoModo;
      _contactoId = null;
      _feedback = null;
      _pagadoEnActo = true;
      _cantidadCtrl.text = '1';
    });
    await _cargarDatos();
  }

  void _sumarCantidad(int delta) {
    final actual = int.tryParse(_cantidadCtrl.text.trim()) ?? 0;
    final sig = (actual + delta) < 1 ? 1 : (actual + delta);
    _cantidadCtrl.text = '$sig';
    setState(() {});
  }

  double get _totalConIva {
    final cant = int.tryParse(_cantidadCtrl.text.trim()) ?? 0;
    final unit = double.tryParse(_importeUnitConIvaCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    return (cant > 0 ? cant : 0) * (unit > 0 ? unit : 0.0);
  }

  Future<void> _guardarOperacion() async {
    if (!_formKey.currentState!.validate() || _procesando) return;
    final prod = _productoActual;
    if (prod?.id == null) return;

    final cant = int.parse(_cantidadCtrl.text.trim());
    final unitConIva = double.parse(_importeUnitConIvaCtrl.text.trim().replaceAll(',', '.'));

    setState(() {
      _procesando = true;
      _feedback = null;
    });

    try {
      String msg;
      if (_esVenta) {
        final res = await ErpController.instance.registrarVenta(
          productoId: prod!.id!,
          cantidad: cant,
          precioUnitarioConIva: unitConIva,
          estadoPago: _pagadoEnActo ? 'Pagado' : 'Pendiente',
          contactoId: _contactoId,
        );
        msg = 'Venta registrada: ${res['nombre']} x$cant (${fmtEuro(res['totalConIva'] as num)} IVA inc.) · Stock: ${res['nuevoStock']}';
      } else {
        final res = await ErpController.instance.registrarCompra(
          productoId: prod!.id!,
          cantidad: cant,
          costeUnitarioConIva: unitConIva,
          estadoPago: _pagadoEnActo ? 'Pagado' : 'Pendiente',
          proveedorId: _contactoId,
          proveedorNombre: _contactoActual?.nombre,
        );
        msg = 'Compra registrada: ${res['nombre']} +$cant uds (${fmtEuro(res['totalConIva'] as num)} IVA inc.) · Stock: ${res['nuevoStock']}';
      }

      if (!mounted) return;
      setState(() => _feedback = msg);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: _esVenta ? AppColors.emerald : AppColors.amber,
        ),
      );
      widget.onChanged();
      await _cargarDatos(resetCantidad: true);
    } catch (e) {
      final err = e.toString().replaceFirst('Exception: ', '');
      if (!mounted) return;
      setState(() => _feedback = 'Error: $err');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: AppColors.danger),
      );
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prod = _productoActual;
    final listaProds = _productosBuscados;
    final prodValue = listaProds.any((p) => p.id == _productoId)
        ? _productoId
        : (listaProds.isNotEmpty ? listaProds.first.id : null);

    final acento = _esVenta ? AppColors.teal : AppColors.amber;
    final baseSinIva = sinIva(_totalConIva);
    final cuotaIva = ivaDeTotal(_totalConIva);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        onChanged: () => setState(() {}),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('ERP Juan', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                TextButton.icon(
                  onPressed: () => widget.onGoTab(5),
                  icon: const Icon(Icons.people_alt_outlined, size: 16),
                  label: const Text('Contactos', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _ModeCard(
                    title: 'Venta rápida',
                    subtitle: 'Clientes y Colaboradores',
                    icon: Icons.point_of_sale_rounded,
                    selected: _esVenta,
                    color: AppColors.teal,
                    onTap: () => _cambiarModo('VENTA'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ModeCard(
                    title: 'Compra rápida',
                    subtitle: 'Solo Proveedores',
                    icon: Icons.add_shopping_cart_rounded,
                    selected: !_esVenta,
                    color: AppColors.amber,
                    onTap: () => _cambiarModo('COMPRA'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: cardBox(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_productos.isNotEmpty) ...[
                    TextField(
                      controller: _filtroProdCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: uiInput(
                        hint: 'Buscar producto...',
                        prefixIcon: const Icon(Icons.search, size: 18),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      value: prodValue,
                      dropdownColor: AppColors.surface,
                      decoration: uiInput(label: 'Producto (IVA 21% inc.)'),
                      items: listaProds.map((p) {
                        final unitVal = _esVenta
                            ? p.precioVentaConIva(esColaborador: _contactoActual?.esColaborador == true)
                            : p.costeConIva;
                        return DropdownMenuItem<int>(
                          value: p.id,
                          child: Text(
                            '${p.nombre} · ${fmtEuro(unitVal)} · ${p.stock} uds',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val == null) return;
                        final sel = _productos.firstWhere((p) => p.id == val);
                        setState(() {
                          _productoId = val;
                          _syncImporteUnitario(sel);
                        });
                      },
                    ),
                    if (prod != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _esVenta
                                ? (_contactoActual?.esColaborador == true
                                    ? 'Tarifa: Colaborador (IVA inc.)'
                                    : 'Tarifa: PVP (IVA inc.)')
                                : 'Stock mínimo: ${prod.stockMinimo} uds',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _esVenta ? AppColors.primaryBright : AppColors.textMuted,
                            ),
                          ),
                          Text(
                            'Stock: ${prod.stock} uds',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: prod.esStockBajo ? AppColors.danger : AppColors.emerald,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ] else
                    const Text(
                      'No hay productos registrados. Crea uno en Stock.',
                      style: TextStyle(color: AppColors.amber, fontSize: 12),
                    ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int?>(
                    value: _contactoId,
                    dropdownColor: AppColors.surface,
                    decoration: uiInput(
                      label: _esVenta ? 'Cliente o Colaborador' : 'Proveedor',
                    ),
                    items: [
                      DropdownMenuItem<int?>(
                        value: null,
                        child: Text(
                          _esVenta
                              ? 'Cliente Mostrador (PVP IVA inc.)'
                              : (prod != null && prod.proveedor.trim().isNotEmpty
                                  ? 'Proveedor habitual: ${prod.proveedor}'
                                  : 'Proveedor General'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ..._contactosFiltrados.map(
                        (c) => DropdownMenuItem<int?>(
                          value: c.id,
                          child: Text(
                            _esVenta ? '${c.nombre} (${c.categoria})' : c.nombre,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      setState(() {
                        _contactoId = val;
                        if (_esVenta && prod != null) {
                          _syncImporteUnitario(prod);
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => _sumarCantidad(-1),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Expanded(
                        child: TextFormField(
                          controller: _cantidadCtrl,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          decoration: uiInput(label: 'Cantidad'),
                          validator: (v) {
                            final n = int.tryParse((v ?? '').trim());
                            return (n == null || n <= 0) ? 'Mínimo 1' : null;
                          },
                        ),
                      ),
                      IconButton(
                        onPressed: () => _sumarCantidad(1),
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: _importeUnitConIvaCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: uiInput(
                            label: _esVenta ? 'Precio IVA inc.' : 'Coste IVA inc.',
                          ),
                          validator: (v) {
                            final p = double.tryParse((v ?? '').trim().replaceAll(',', '.'));
                            return (p == null || p <= 0) ? 'Inválido' : null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    value: _pagadoEnActo,
                    activeColor: acento,
                    checkColor: Colors.black,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(
                      _esVenta ? 'Cobrado en el acto' : 'Pagado en el acto',
                      style: const TextStyle(fontSize: 13),
                    ),
                    onChanged: (v) => setState(() => _pagadoEnActo = v ?? true),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: cardBox(),
              child: Column(
                children: [
                  _TotalLine(label: 'Base sin IVA', value: fmtEuro(baseSinIva)),
                  const SizedBox(height: 4),
                  _TotalLine(label: 'IVA (21%)', value: fmtEuro(cuotaIva)),
                  const Divider(color: AppColors.border, height: 14),
                  _TotalLine(label: 'Total IVA inc.', value: fmtEuro(_totalConIva), bold: true),
                ],
              ),
            ),
            if (_feedback != null) ...[
              const SizedBox(height: 10),
              Text(
                _feedback!,
                style: TextStyle(
                  fontSize: 12,
                  color: _feedback!.startsWith('Error') ? AppColors.danger : AppColors.emerald,
                ),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: acento,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _procesando ? null : _guardarOperacion,
                icon: const Icon(Icons.check_circle_outline),
                label: Text(
                  _esVenta ? 'Guardar venta (IVA inc.)' : 'Guardar compra (IVA inc.)',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: cardBox(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _esVenta ? 'Últimas ventas (IVA inc.)' : 'Últimas compras (IVA inc.)',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  if (_recientes.isEmpty)
                    const Text(
                      'Sin operaciones recientes.',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                    )
                  else
                    for (final m in _recientes)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: cardBox(color: AppColors.inputBg, radius: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${m.productoNombre} · ${m.cantidad} uds · ${m.contactoNombre} · ${fmtEuro(m.totalConIva)}',
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (m.id != null)
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.danger),
                                onPressed: () async {
                                  await ErpController.instance.eliminarMovimiento(m.id!);
                                  widget.onChanged();
                                  await _cargarDatos();
                                },
                              ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _ModeCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.16) : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? color : AppColors.border, width: selected ? 1.4 : 1),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: selected ? color : AppColors.textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  Text(subtitle, style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TotalLine extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _TotalLine({required this.label, required this.value, this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: bold ? 14 : 12,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            color: bold ? Colors.white : AppColors.textMuted,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: bold ? 15 : 12,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
