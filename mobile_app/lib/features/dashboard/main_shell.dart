import 'package:material_ui/material_ui.dart';
import '../../core/localization/app_strings.dart';
import '../../core/services/app_update_service.dart';
import '../../core/theme/app_theme.dart';
import 'home_screen.dart';
import '../trips/trips_screen.dart';
import '../trips/add_trip_screen.dart';
import '../expenses/expenses_screen.dart';
import '../settings/more_screen.dart';

class MainShell extends StatefulWidget {
  final VoidCallback onLogout;
  const MainShell({super.key, required this.onLogout});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final isTamil = AppStringsScope.of(context).strings.isTamil;
      AppUpdateService.maybeShowUpdateDialog(context, isTamil: isTamil);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStringsScope.of(context).strings;

    final pages = [
      HomeScreen(onAddTrip: () => setState(() => _index = 2)),
      const TripsScreen(),
      const AddTripScreen(),
      const ExpensesScreen(),
      MoreScreen(onLogout: widget.onLogout),
    ];

    return Scaffold(
      body: pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: s.navHome,
          ),
          NavigationDestination(
            icon: const Icon(Icons.local_shipping_outlined),
            selectedIcon: const Icon(Icons.local_shipping_rounded),
            label: s.navTrips,
          ),
          NavigationDestination(
            icon: const Icon(Icons.add_circle_outline_rounded, color: AppColors.primaryBlue),
            selectedIcon: const Icon(Icons.add_circle_rounded, color: AppColors.primaryBlue),
            label: s.navAddTrip,
          ),
          NavigationDestination(
            icon: const Icon(Icons.receipt_long_outlined),
            selectedIcon: const Icon(Icons.receipt_long_rounded),
            label: s.navExpenses,
          ),
          NavigationDestination(
            icon: const Icon(Icons.menu_rounded),
            label: s.navMore,
          ),
        ],
      ),
    );
  }
}
