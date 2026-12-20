import 'package:flutter/material.dart';

import 'clientes_view.dart';
import 'cobros_view.dart';
import 'dashboard_view.dart';
import 'form_screen.dart';
import 'generic_module_view.dart';
import 'kardex_view.dart';
import 'stock_view.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _tabIndex = 0;
  String _perfil = 'Administrador';
  String _operacionModo = 'VENTA';
  int _tick = 0;

  void _refreshAll() => setState(() => _tick++);
  void _goTab(int index) => setState(() => _tabIndex = index);

  void _abrirOperacion(String modo) {
    setState(() {
      _operacionModo = modo;
      _tabIndex = 1;
      _tick++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final esAdmin = _perfil == 'Administrador';
    final safeIndex = _tabIndex.clamp(0, 5);

    final pages = <Widget>[
      DashboardView(
        key: ValueKey('dash_$_tick'),
        perfil: _perfil,
        onPerfilChanged: (p) {
          setState(() {
            _perfil = p;
            if (p == 'Empleado' && _tabIndex > 2) _tabIndex = 0;
          });
        },
        onNavigateTab: _goTab,
        onQuickOperacion: _abrirOperacion,
        onRefresh: _refreshAll,
      ),
      FormScreen(
        key: ValueKey('form_${_operacionModo}_$_tick'),
        initialModo: _operacionModo,
        onChanged: _refreshAll,
        onGoTab: _goTab,
      ),
      StockView(
        key: ValueKey('stock_$_tick'),
        onChanged: _refreshAll,
        onGoTab: _goTab,
      ),
            if (esAdmin) ...[
        CobrosView(key: ValueKey('cobros_$_tick'), onChanged: _refreshAll),
        KardexView(key: ValueKey('kardex_$_tick'), onChanged: _refreshAll),
        ClientesView(key: ValueKey('clientes_$_tick')),
      ],
], 
    final activePage = safeIndex < pages.length ? pages[safeIndex] : pages.first;

    return Scaffold(
      body: SafeArea(child: activePage),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: safeIndex < pages.length ? safeIndex : 0,
        onTap: (i) {
          if (!esAdmin && i > 2) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Sección reservada para Administrador')),
            );
            return;
          }
          _goTab(i);
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: AppColors.navBg,
        selectedItemColor: AppColors.primaryBright,
        unselectedItemColor: AppColors.textMuted,
        selectedFontSize: 11,
        unselectedFontSize: 11,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Inicio'),
          BottomNavigationBarItem(icon: Icon(Icons.receipt_long_rounded), label: 'Operar'),
          BottomNavigationBarItem(icon: Icon(Icons.sell_rounded), label: 'Stock'),
          BottomNavigationBarItem(icon: Icon(Icons.schedule_rounded), label: 'Cobros'),
          BottomNavigationBarItem(icon: Icon(Icons.swap_vert_rounded), label: 'Kardex'),
          BottomNavigationBarItem(icon: Icon(Icons.people_alt_rounded), label: 'Clientes'),
        ],
      ),
    );
  }
}
