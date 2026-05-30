import 'package:flutter/material.dart';

class BackupScreen extends StatelessWidget {
  const BackupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('数据备份')),
      body: const Center(
        child: Text('数据备份', style: TextStyle(fontSize: 16)),
      ),
    );
  }
}
