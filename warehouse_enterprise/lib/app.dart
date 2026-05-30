import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'config/theme.dart';
import 'screens/home/home_screen.dart';
import 'screens/stock_in/stock_in_screen.dart';
import 'screens/stock_out/stock_out_screen.dart';
import 'screens/damage/damage_screen.dart';
import 'screens/expiry/expiry_screen.dart';
import 'screens/ledger/ledger_screen.dart';
import 'screens/transfer/transfer_screen.dart';
import 'screens/import/import_screen.dart';
import 'screens/check/inventory_check_screen.dart';
import 'screens/store/store_management_screen.dart';
import 'screens/product_edit_screen.dart';
import 'screens/backup/backup_screen.dart';
import 'screens/settings/settings_screen.dart';

class WarehouseApp extends StatelessWidget {
  const WarehouseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '酒水库管',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [
        Locale('zh', 'CN'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      initialRoute: '/',
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case '/':
            return MaterialPageRoute(
              builder: (_) => const HomeScreen(),
              settings: settings,
            );
          case '/stock-in':
            return MaterialPageRoute(
              builder: (_) => const StockInScreen(),
              settings: settings,
            );
          case '/stock-out':
            return MaterialPageRoute(
              builder: (_) => const StockOutScreen(),
              settings: settings,
            );
          case '/damage':
            return MaterialPageRoute(
              builder: (_) => const DamageScreen(),
              settings: settings,
            );
          case '/expiry':
            return MaterialPageRoute(
              builder: (_) => const ExpiryScreen(),
              settings: settings,
            );
          case '/ledger':
            return MaterialPageRoute(
              builder: (_) => const LedgerScreen(),
              settings: settings,
            );
          case '/transfer':
            return MaterialPageRoute(
              builder: (_) => const TransferScreen(),
              settings: settings,
            );
          case '/import':
            return MaterialPageRoute(
              builder: (_) => const ImportScreen(),
              settings: settings,
            );
          case '/check':
            return MaterialPageRoute(
              builder: (_) => const InventoryCheckScreen(),
              settings: settings,
            );
          case '/store-management':
            return MaterialPageRoute(
              builder: (_) => const StoreManagementScreen(),
              settings: settings,
            );
          case '/product/edit':
            final productId = settings.arguments as String?;
            return MaterialPageRoute(
              builder: (_) => ProductEditScreen(productId: productId),
              settings: settings,
            );
          case '/backup':
            return MaterialPageRoute(
              builder: (_) => const BackupScreen(),
              settings: settings,
            );
          case '/settings':
            return MaterialPageRoute(
              builder: (_) => const SettingsScreen(),
              settings: settings,
            );
          default:
            return MaterialPageRoute(
              builder: (_) => const HomeScreen(),
              settings: settings,
            );
        }
      },
    );
  }
}
