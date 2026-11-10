import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SaveMate')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.savings_outlined, size: 80, color: Colors.teal),
              const SizedBox(height: 16),
              const Text(
                'Welcome to SaveMate!',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text('Your savings, made simple.'),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => context.push('/plans'),
                icon: const Icon(Icons.list_alt),
                label: const Text('Manage saving plans'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
