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
  int _loadGeneration = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final generation = ++_loadGeneration;
    try {
      final rows = await ErpController.instance.getContactosAgenda(categoria: _categoria, query: _query);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _contactos = rows;
        _error = null;
      });
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _error = e.toString());
    }
  }

  Color _badgeColor(String categoria) {
    if (categoria == 'Proveedor') return AppColors.amber;
    if (categoria == 'Colaborador') return AppColors.teal;
    return AppColors.primaryBright;
  }

  void _dialogoContacto({ContactModel? existente}) {
    final isEdit = existente != null;
    final nomCtrl = TextEditingController(text: existente?.nombre ?? '');
    final telCtrl = TextEditingController(text: existente?.telefono ?? '');
    final notasCtrl = TextEditingController(text: existente?.notas ?? '');
    String cat = existente?.categoria ?? 'Cliente';
    if (!const ['Cliente', 'Colaborador', 'Proveedor'].contains(cat)) {
      cat = 'Cliente';
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlg) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(isEdit ? 'Editar Contacto' : 'Nuevo Contacto'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nomCtrl,
                  decoration: uiInput(label: 'Nombre o razón social'),
                ),
                const SizedBox(height: 10),
                InputDecorator(
                  decoration: uiInput(label: 'Categoría'),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      isDense: true,
                      value: cat,
                      dropdownColor: AppColors.surface,
                      items: const [
                        DropdownMenuItem(value: 'Cliente', child: Text('Cliente')),
                        DropdownMenuItem(value: 'Colaborador', child: Text('Colaborador')),
                        DropdownMenuItem(value: 'Proveedor', child: Text('Proveedor')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDlg(() => cat = v);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: telCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: uiInput(label: 'Teléfono'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notasCtrl,
                  decoration: uiInput(label: 'Notas'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBright,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final nombre = nomCtrl.text.trim();
                if (nombre.isEmpty) return;

                try {
                  if (isEdit && existente.id != null) {
                    await ErpController.instance.editContacto(
                      ContactModel(
                        id: existente.id,
                        nombre: nombre,
                        categoria: cat,
                        telefono: telCtrl.text.trim(),
                        notas: notasCtrl.text.trim(),
                        rol: existente.rol,
                      ),
                    );
                  } else {
                    await ErpController.instance.addContacto(
                      ContactModel(
                        nombre: nombre,
                        categoria: cat,
                        telefono: telCtrl.text.trim(),
                        notas: notasCtrl.text.trim(),
                      ),
                    );
                  }
                } catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    SnackBar(
                      content: Text(e.toString()),
                      backgroundColor: AppColors.danger,
                    ),
                  );
                  return;
                }

                if (!context.mounted) return;
                Navigator.pop(ctx);
                await _cargar();
                if (!mounted) return;
                ScaffoldMessenger.of(this.context).showSnackBar(
                  SnackBar(
                    content: Text(isEdit ? 'Contacto actualizado: $nombre' : 'Contacto guardado: $nombre'),
                    backgroundColor: AppColors.emerald,
                  ),
                );
              },
              child: Text(isEdit ? 'Actualizar' : 'Guardar', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      nomCtrl.dispose();
      telCtrl.dispose();
      notasCtrl.dispose();
    });
  }

  Future<void> _eliminarContacto(ContactModel contacto) async {
    final id = contacto.id;
    if (id == null) return;
    try {
      await ErpController.instance.removeContacto(id);
      await _cargar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          backgroundColor: AppColors.danger,
        ),
      );
    }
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
                onPressed: () => _dialogoContacto(),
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
            child: _error != null
                ? Center(child: Text('Error al cargar contactos: $_error'))
                : _contactos.isEmpty
                ? const Center(
                    child: Text('No hay contactos en esta categoría.', style: TextStyle(color: AppColors.textMuted)),
                  )
                : ListView.builder(
                    itemCount: _contactos.length,
                    itemBuilder: (ctx, i) {
                      final c = _contactos[i];
                      final badgeColor = _badgeColor(c.categoria);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: cardBox(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    c.nombre,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: badgeColor.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: badgeColor.withValues(alpha: 0.6)),
                                  ),
                                  child: Text(
                                    c.categoria,
                                    style: TextStyle(color: badgeColor, fontSize: 11, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              c.telefono.isEmpty ? 'Sin teléfono' : 'Tel: ${c.telefono}',
                              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                            ),
                            if (c.notas.trim().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                c.notas,
                                style: const TextStyle(color: Colors.white70, fontSize: 12),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.primaryBright,
                                    side: const BorderSide(color: AppColors.border),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: () => _dialogoContacto(existente: c),
                                  icon: const Icon(Icons.edit_outlined, size: 16),
                                  label: const Text('Editar', style: TextStyle(fontSize: 12)),
                                ),
                                if (c.id != null) ...[
                                  const SizedBox(width: 8),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.delete_outline, color: AppColors.danger, size: 20),
                                    onPressed: () => _eliminarContacto(c),
                                  ),
                                ],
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
