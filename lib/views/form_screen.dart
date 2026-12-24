import 'package:flutter/material.dart';

import '../controllers/erp_controller.dart';
import '../models/money.dart';
import '../models/product.dart';
import '../models/transaction_model.dart';
import 'generic_module_view.dart';

double parseEuro(String raw) {
  final cleaned = raw.trim().replaceAll('€', '').replaceAll(' ', '').replaceAll(',', '.');
  final value = double.tryParse(cleaned);
  return value != null && value.isFinite ? value : 0.0;
}

class FormScreen extends StatefulWidget {
  final VoidCallback onChanged;
  final ValueChanged<int> onGoTab;
  final String initialModo;

  const FormScreen({
    super.key,
    required this.onChanged,
    required this.onGoTab,
    this.initialModo = 'VENTA',
  });

  @override
  State<FormScreen> createState() => _FormScreenState();
}

class _FormScreenState extends State<FormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _cantidadCtrl = TextEditingController(text: '1');
  final _importeUnitConIvaCtrl = TextEditingController(text: '0,00');
  final _filtroProdCtrl = TextEditingController();

  late String _modo;
  List<Product> _productos = [];
  List<ContactModel> _contactosFiltrados = [];
  List<TransactionModel> _recientes = [];
  int? _productoId;
  int? _contactoId;
  bool _pagadoEnActo = true;
  bool _procesando = false;
  int _loadGeneration = 0;
  String? _loadError;
  String? _feedback;

  @override
  void initState() {
    super.initState();
    _modo = widget.initialModo;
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

  Product? get _productoSeleccionado {
    for (final p in _productos) {
      if (p.id == _productoId) return p;
    }
    return null;
  }

  ContactModel? get _contactoSeleccionado {
    for (final c in _contactosFiltrados) {
      if (c.id == _contactoId) return c;
    }
    return null;
  }

  Future<void> _cargarDatos() async {
    final generation = ++_loadGeneration;
    final modo = _modo;
    try {
      final prods = await ErpController.instance.getProducts();
      final contactos = modo == 'VENTA'
          ? await ErpController.instance.getContactosParaVentas()
          : await ErpController.instance.getProveedoresParaCompras();
      final movs = await ErpController.instance.getMovimientos(tipo: modo);

      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _productos = prods;
        _contactosFiltrados = contactos;
        _recientes = movs.take(6).toList();
        _loadError = null;

        final filtro = _filtroProdCtrl.text.trim().toLowerCase();
        final visibles = filtro.isEmpty ? _productos : _productos.where((p) => p.nombre.toLowerCase().contains(filtro));
        if (!visibles.any((p) => p.id == _productoId)) {
          _productoId = visibles.isEmpty ? null : visibles.first.id;
        }

        if (_contactoId != null && !_contactosFiltrados.any((c) => c.id == _contactoId)) {
          _contactoId = null;
        }
        _recalcularPrecioUnitario();
      });
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _loadError = e.toString());
    }
  }

  void _filtrarProductos(String value) {
    final filtro = value.trim().toLowerCase();
    final visibles = filtro.isEmpty
        ? _productos
        : _productos.where((p) => p.nombre.toLowerCase().contains(filtro)).toList();

    setState(() {
      if (!visibles.any((p) => p.id == _productoId)) {
        _productoId = visibles.isEmpty ? null : visibles.first.id;
        _recalcularPrecioUnitario();
      }
    });
  }

  void _cambiarModo(String nuevoModo) {
    if (_modo == nuevoModo) return;
    setState(() {
      _modo = nuevoModo;
      _contactoId = null;
      _feedback = null;
      _loadError = null;
    });
    _cargarDatos();
  }

  void _recalcularPrecioUnitario() {
    final p = _productoSeleccionado;
    if (p == null) {
      _importeUnitConIvaCtrl.text = '0,00';
      return;
    }
    if (_esVenta) {
      final esColab = _contactoSeleccionado?.esColaborador ?? false;
      final precioConIva = esColab ? p.colaboradorConIva : p.pvpConIva;
      _importeUnitConIvaCtrl.text = precioConIva.toStringAsFixed(2).replaceAll('.', ',');
    } else {
      _importeUnitConIvaCtrl.text = p.costeConIva.toStringAsFixed(2).replaceAll('.', ',');
    }
  }

  double get _unitConIva => parseEuro(_importeUnitConIvaCtrl.text);
  int get _cantidad => int.tryParse(_cantidadCtrl.text.trim()) ?? 0;
  double get _totalConIva => (_cantidad > 0 ? _cantidad : 0) * _unitConIva;
  double get _baseSinIva => sinIva(_totalConIva);
  double get _cuotaIva => ivaDeTotal(_totalConIva);

  Future<void> _registrarOperacion() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final prod = _productoSeleccionado;
    if (prod == null || prod.id == null) return;

    setState(() => _procesando = true);
    try {
      if (_esVenta) {
        final res = await ErpController.instance.registrarVenta(
          productoId: prod.id!,
          cantidad: _cantidad,
          precioUnitarioConIva: _unitConIva,
          estadoPago: _pagadoEnActo ? 'Pagado' : 'Pendiente',
          contactoId: _contactoId,
        );
        _feedback =
            'Venta registrada: ${res['nombre']} · Total ${fmtEuro(_totalConIva)} (IVA inc.) · Stock: ${res['nuevoStock']}';
      } else {
        final prov = _contactoSeleccionado;
        final res = await ErpController.instance.registrarCompra(
          productoId: prod.id!,
          cantidad: _cantidad,
          costeUnitarioConIva: _unitConIva,
          estadoPago: _pagadoEnActo ? 'Pagado' : 'Pendiente',
          proveedorId: prov?.id,
          proveedorNombre: prov?.nombre,
        );
        _feedback =
            'Compra registrada: ${res['nombre']} · Total ${fmtEuro(_totalConIva)} (IVA inc.) · Stock: ${res['nuevoStock']}';
      }

      _cantidadCtrl.text = '1';
      await _cargarDatos();
      widget.onChanged();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  void _dialogoNuevoContactoRapido() {
    final nomCtrl = TextEditingController();
    final telCtrl = TextEditingController();
    final notasCtrl = TextEditingController();
    String categoria = _esVenta ? 'Cliente' : 'Proveedor';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(_esVenta ? 'Nuevo Cliente / Colaborador' : 'Nuevo Proveedor'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nomCtrl,
                  decoration: uiInput(label: 'Nombre o empresa'),
                ),
                const SizedBox(height: 10),
                if (_esVenta)
                  InputDecorator(
                    decoration: uiInput(label: 'Tipo de contacto'),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        isDense: true,
                        value: categoria,
                        dropdownColor: AppColors.surface,
                        items: const [
                          DropdownMenuItem(value: 'Cliente', child: Text('Cliente (PVP IVA inc.)')),
                          DropdownMenuItem(value: 'Colaborador', child: Text('Colaborador (Tarifa especial IVA inc.)')),
                        ],
                        onChanged: (v) {
                          if (v != null) setDlg(() => categoria = v);
                        },
                      ),
                    ),
                  )
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.inputBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.amber),
                    ),
                    child: const Text(
                      'Categoría fijada: Proveedor',
                      style: TextStyle(color: AppColors.amber, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: telCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: uiInput(label: 'Teléfono (opcional)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notasCtrl,
                  decoration: uiInput(label: 'Notas (opcional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryBright, foregroundColor: Colors.white),
              onPressed: () async {
                if (nomCtrl.text.trim().isEmpty) return;
                final newId = await ErpController.instance.addContacto(
                  ContactModel(
                    nombre: nomCtrl.text.trim(),
                    categoria: categoria,
                    telefono: telCtrl.text.trim(),
                    notas: notasCtrl.text.trim(),
                  ),
                );
                if (!context.mounted) return;
                Navigator.pop(ctx);
                _contactoId = newId;
                await _cargarDatos();
                widget.onChanged();
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtro = _filtroProdCtrl.text.trim().toLowerCase();
    final productosVisibles = filtro.isEmpty
        ? _productos
        : _productos.where((p) => p.nombre.toLowerCase().contains(filtro)).toList();

    if (_productoId != null && !productosVisibles.any((p) => p.id == _productoId)) {
      if (productosVisibles.isNotEmpty) {
        _productoId = productosVisibles.first.id;
      }
    }

    final prodActual = _productoSeleccionado;
    final accentColor = _esVenta ? AppColors.teal : AppColors.amber;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        if (_loadError != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.danger.withValues(alpha: 0.5)),
            ),
            child: Text('Error al cargar los datos: $_loadError', style: const TextStyle(color: Colors.white)),
          ),
        Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Centro de Operaciones', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  Text('Todos los precios incluyen IVA 21%', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: accentColor.withValues(alpha: 0.5)),
              ),
              child: Text(
                _esVenta ? 'MODO VENTA' : 'MODO COMPRA',
                style: TextStyle(color: accentColor, fontWeight: FontWeight.w700, fontSize: 11),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(5),
          decoration: cardBox(color: AppColors.surfaceAlt, radius: 14),
          child: Row(
            children: [
              Expanded(
                child: _SegmentButton(
                  label: 'Nueva Venta',
                  subtitle: 'Clientes y Colaboradores',
                  icon: Icons.point_of_sale_rounded,
                  selected: _esVenta,
                  activeColor: AppColors.teal,
                  onTap: () => _cambiarModo('VENTA'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _SegmentButton(
                  label: 'Nueva Compra',
                  subtitle: 'Solo Proveedores',
                  icon: Icons.add_shopping_cart_rounded,
                  selected: !_esVenta,
                  activeColor: AppColors.amber,
                  onTap: () => _cambiarModo('COMPRA'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_feedback != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.emerald.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.emerald.withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: AppColors.emerald, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(_feedback!, style: const TextStyle(fontSize: 12, color: Colors.white))),
              ],
            ),
          ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: cardBox(),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _esVenta ? 'Cliente o Colaborador' : 'Proveedor',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    TextButton.icon(
                      onPressed: _dialogoNuevoContactoRapido,
                      icon: const Icon(Icons.person_add_alt_1, size: 16),
                      label: Text(_esVenta ? '+ Cliente/Colab.' : '+ Proveedor', style: const TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                InputDecorator(
                  decoration: uiInput(
                    label: _esVenta
                        ? 'Seleccionar Cliente / Colaborador (${_contactosFiltrados.length})'
                        : 'Seleccionar Proveedor (${_contactosFiltrados.length})',
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int?>(
                      isExpanded: true,
                      isDense: true,
                      value: _contactoId,
                      dropdownColor: AppColors.surface,
                      items: [
                        DropdownMenuItem<int?>(
                          value: null,
                          child: Text(
                            _esVenta ? 'Mostrador / Cliente general (PVP IVA inc.)' : 'Proveedor general / Sin asignar',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final c in _contactosFiltrados)
                          DropdownMenuItem<int?>(
                            value: c.id,
                            child: Text('${c.nombre} [${c.categoria}]', overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) {
                        setState(() {
                          _contactoId = v;
                          _recalcularPrecioUnitario();
                        });
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Producto', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    if (_productos.isEmpty)
                      TextButton(
                        onPressed: () => widget.onGoTab(2),
                        child: const Text('+ Crear producto en Stock', style: TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
                if (_productos.length > 5) ...[
                  TextField(
                    controller: _filtroProdCtrl,
                    onChanged: _filtrarProductos,
                    decoration: uiInput(
                      hint: 'Filtrar producto por nombre...',
                      prefixIcon: const Icon(Icons.search, size: 18),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                InputDecorator(
                  decoration: uiInput(label: 'Artículo (${productosVisibles.length} disponibles)'),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      isExpanded: true,
                      isDense: true,
                      value: productosVisibles.any((p) => p.id == _productoId) ? _productoId : null,
                      dropdownColor: AppColors.surface,
                      items: [
                        for (final p in productosVisibles)
                          DropdownMenuItem<int>(
                            value: p.id,
                            child: Text(
                              '${p.nombre} · Stock: ${p.stock} · PVP ${fmtEuro(p.pvpConIva)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        setState(() {
                          _productoId = v;
                          _recalcularPrecioUnitario();
                        });
                      },
                    ),
                  ),
                ),
                if (prodActual != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _InfoTag('Stock actual: ${prodActual.stock} uds',
                          prodActual.esStockBajo ? AppColors.danger : AppColors.emerald),
                      _InfoTag('PVP IVA inc.: ${fmtEuro(prodActual.pvpConIva)}', AppColors.primaryBright),
                      _InfoTag('Colab. IVA inc.: ${fmtEuro(prodActual.colaboradorConIva)}', AppColors.teal),
                      _InfoTag('Coste IVA inc.: ${fmtEuro(prodActual.costeConIva)}', AppColors.amber),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _cantidadCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: uiInput(label: 'Cantidad'),
                        validator: (v) {
                          final n = int.tryParse((v ?? '').trim()) ?? 0;
                          if (n <= 0) return 'Mín. 1';
                          if (_esVenta && prodActual != null && n > prodActual.stock) {
                            return 'Máx. ${prodActual.stock}';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        controller: _importeUnitConIvaCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                        decoration: uiInput(
                          label: _esVenta ? 'Precio Unit. (IVA 21% inc.)' : 'Coste Unit. (IVA 21% inc.)',
                        ),
                        validator: (v) => parseEuro(v ?? '') <= 0 ? 'Importe > 0' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.inputBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: SwitchListTile(
                    dense: true,
                    value: _pagadoEnActo,
                    activeThumbColor: accentColor,
                    onChanged: (v) => setState(() => _pagadoEnActo = v),
                    title: Text(
                      _pagadoEnActo
                          ? (_esVenta ? 'Cobrado al contado (Pagado)' : 'Pagado al proveedor')
                          : (_esVenta ? 'Pendiente de cobro' : 'Pendiente de pago'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: accentColor.withValues(alpha: 0.45)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Base imponible (sin IVA):', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                          Text(fmtEuro(_baseSinIva), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('IVA incluido (21%):', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                          Text(fmtEuro(_cuotaIva), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        ],
                      ),
                      const Divider(height: 16, color: AppColors.border),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _esVenta ? 'TOTAL VENTA (IVA inc.)' : 'TOTAL COMPRA (IVA inc.)',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                          ),
                          Text(
                            fmtEuro(_totalConIva),
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19, color: accentColor),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: (_procesando || prodActual == null) ? null : _registrarOperacion,
                    icon: Icon(_esVenta ? Icons.check_circle_outline : Icons.inventory_2_outlined),
                    label: Text(
                      _esVenta ? 'Confirmar Venta (IVA inc.)' : 'Confirmar Compra (IVA inc.)',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          _esVenta ? 'Últimas Ventas Registradas' : 'Últimas Compras Registradas',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (_recientes.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: cardBox(),
            child: Text(
              _esVenta ? 'Aún no hay ventas registradas.' : 'Aún no hay compras registradas.',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          )
        else
          for (final m in _recientes)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: cardBox(),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${m.productoNombre} (x${m.cantidad})',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${m.contactoNombre} · ${m.fechaCorta} · ${m.estadoPago}',
                          style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    fmtEuro(m.totalConIva),
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: accentColor),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class _SegmentButton extends StatelessWidget {
  final String label;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  const _SegmentButton({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? activeColor.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: selected ? activeColor : Colors.transparent),
        ),
        child: Row(
          children: [
            Icon(icon, size: 19, color: selected ? activeColor : AppColors.textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: selected ? Colors.white : AppColors.textMuted,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 10,
                      color: selected ? activeColor : AppColors.textMuted,
                    ),
                    overflow: TextOverflow.ellipsis,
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

class _InfoTag extends StatelessWidget {
  final String text;
  final Color color;

  const _InfoTag(this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}
