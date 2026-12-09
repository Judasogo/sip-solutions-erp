import 'package:flutter/material.dart';

import '../controllers/erp_controller.dart';
import '../models/transaction_model.dart';
import 'generic_module_view.dart';

class ClientesView extends StatefulWidget {
  const ClientesView({super.key});

  @override
  State<ClientesView> createState() => _ClientesViewState();
}

class _ClientesViewState extends State<ClientesView> {
  String _categoria = 'Todos';
  String _query = '';
  List<ContactModel> _contactos = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final rows = await ErpController.instance.getContactosAgenda(categoria: _categoria, query: _query);
    if (!mounted) return;
    setState(() => _contactos = rows);
  }

  void _dialogoNuevoContacto() {
    final nomCtrl = TextEditingController();
    final telCtrl = TextEditingController();
    final notasCtrl = TextEditingController();
    String cat = 'Cliente';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('Nuevo Contacto'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nomCtrl, decoration: uiInput(label: 'Nombre o razón social')),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: cat,
                  dropdownColor: AppColors.surface,
                  decoration: uiInput(label: 'Categoría'),
                  items: const [
                    DropdownMenuItem(value: 'Cliente', child: Text('Cliente')),
                    DropdownMenuItem(value: 'Colaborador', child: Text('Colaborador')),
                    DropdownMenuItem(value: 'Proveedor', child: Text('Proveedor')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlg(() => cat = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: telCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: uiInput(label: 'Teléfono'),
                ),
                const SizedBox(height: 10),
                TextField(controller: notasCtrl, decoration: uiInput(label: 'Notas')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryBright, foregroundColor: Colors.white),
              onPressed: () async {
                final nombre = nomCtrl.text.trim();
                if (nombre.isEmpty) return;
                await ErpController.instance.addContacto(
                  ContactModel(
                    nombre: nombre,
                    categoria: cat,
                    telefono: telCtrl.text.trim(),
                    notas: notasCtrl.text.trim(),
                  ),
                );
                if (!context.mounted) return;
                Navigator.pop(ctx);
                await _cargar();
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
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Agenda comercial', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryBright, foregroundColor: Colors.white),
                onPressed: _dialogoNuevoContacto,
                icon: const Icon(Icons.person_add, size: 17),
                label: const Text('Agregar'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final c in const ['Todos', 'Cliente', 'Colaborador', 'Proveedor']) ...[
                  ChoiceChip(
                    label: Text(c, style: const TextStyle(fontSize: 12)),
                    selected: _categoria == c,
                    onSelected: (_) {
                      setState(() => _categoria = c);
                      _cargar();
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            onChanged: (v) {
              _query = v;
              _cargar();
            },
            decoration: uiInput(hint: 'Buscar contacto...', prefixIcon: const Icon(Icons.search, size: 18)),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView.builder(
              itemCount: _contactos.length,
              itemBuilder: (ctx, i) {
                final c = _contactos[i];
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: cardBox(),
                  child: ListTile(
                    title: Text(c.nombre, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      '${c.categoria} · ${c.telefono.isEmpty ? 'Sin teléfono' : c.telefono}',
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                    ),
                    trailing: c.id == null
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.delete_outline, color: AppColors.textMuted),
                            onPressed: () async {
                              await ErpController.instance.removeContacto(c.id!);
                              await _cargar();
                            },
                          ),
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
