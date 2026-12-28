import 'package:flutter/material.dart';

import '../models/money.dart';
import '../models/product.dart';
import '../models/sale_line_item.dart';
import 'generic_module_view.dart';

class VentaCarritoSection extends StatelessWidget {
  final List<Product> productos;
  final List<SaleLineItem> items;
  final bool esColaborador;
  final VoidCallback onAddLinea;
  final ValueChanged<int> onRemoveLinea;
  final void Function(int index, Product producto) onChangeProducto;
  final void Function(int index, int cantidad) onChangeCantidad;

  const VentaCarritoSection({
    super.key,
    required this.productos,
    required this.items,
    required this.esColaborador,
    required this.onAddLinea,
    required this.onRemoveLinea,
    required this.onChangeProducto,
    required this.onChangeCantidad,
  });

  double _precioDe(Product p) => esColaborador ? p.colaboradorConIva : p.pvpConIva;

  @override
  Widget build(BuildContext context) {
    double totalConIva = 0;
    int totalUnidades = 0;
    for (final item in items) {
      totalConIva += item.subtotalConIva;
      totalUnidades += item.cantidad;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Productos de la venta',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
            TextButton.icon(
              onPressed: productos.isEmpty ? null : onAddLinea,
              icon: const Icon(Icons.add_circle_outline, size: 18),
              label: const Text('Añadir producto'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (int i = 0; i < items.length; i++) ...[
          _LineaCard(
            index: i,
            item: items[i],
            productos: productos,
            precioUnitario: _precioDe(items[i].product),
            canRemove: items.length > 1,
            onRemove: () => onRemoveLinea(i),
            onChangeProducto: (prod) => onChangeProducto(i, prod),
            onChangeCantidad: (qty) => onChangeCantidad(i, qty),
          ),
          const SizedBox(height: 8),
        ],
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: cardBox(color: AppColors.surfaceAlt, radius: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${items.length} líneas · $totalUnidades uds',
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
              Text(
                'Total (IVA 21%): ${fmtEuro(totalConIva)}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: AppColors.teal,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LineaCard extends StatelessWidget {
  final int index;
  final SaleLineItem item;
  final List<Product> productos;
  final double precioUnitario;
  final bool canRemove;
  final VoidCallback onRemove;
  final ValueChanged<Product> onChangeProducto;
  final ValueChanged<int> onChangeCantidad;

  const _LineaCard({
    required this.index,
    required this.item,
    required this.productos,
    required this.precioUnitario,
    required this.canRemove,
    required this.onRemove,
    required this.onChangeProducto,
    required this.onChangeCantidad,
  });

  @override
  Widget build(BuildContext context) {
    Product? currentValue;
    for (final producto in productos) {
      if (producto.id == item.product.id) {
        currentValue = producto;
        break;
      }
    }
    currentValue ??= productos.isEmpty ? null : productos.first;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: cardBox(radius: 14),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<Product>(
                  value: currentValue,
                  isExpanded: true,
                  decoration: uiInput(hint: 'Producto ${index + 1}'),
                  items: [
                    for (final p in productos)
                      DropdownMenuItem<Product>(
                        value: p,
                        child: Text(
                          '${p.nombre} (Stock: ${p.stock})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (p) {
                    if (p != null) onChangeProducto(p);
                  },
                ),
              ),
              if (canRemove)
                IconButton(
                  tooltip: 'Quitar línea',
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                onPressed: item.cantidad > 1
                    ? () => onChangeCantidad(item.cantidad - 1)
                    : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text(
                '${item.cantidad} ud',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              IconButton(
                onPressed: () => onChangeCantidad(item.cantidad + 1),
                icon: const Icon(Icons.add_circle_outline),
              ),
              const Spacer(),
              Text(
                fmtEuro(item.cantidad * precioUnitario),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
