import 'package:flutter/material.dart';

import 'happy_edu_ar_form_page.dart';
import 'southland_water_soa_form_page.dart';
import 'philam_soa_form_page.dart';

class PdfServicesPage extends StatelessWidget {
  const PdfServicesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('PDF Services'),
      ),
      body: ListView(
        children: [
          _PdfServiceTile(
            title: 'Statement of Account',
            subtitle: 'Generate tenant statement of account',
            icon: Icons.receipt_long,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const _PlaceholderPage(
                    title: 'Statement of Account',
                  ),
                ),
              );
            },
          ),
          _PdfServiceTile(
            title: 'Happy Edu – Acknowledgement Receipt',
            subtitle: 'Generate acknowledgement receipt',
            icon: Icons.assignment_turned_in,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const HappyEduArFormPage(),
                ),
              );
            },
          ),
          _PdfServiceTile(
            title: 'Southland Water SOA',
            subtitle: 'Generate water & STP statement of account',
            icon: Icons.water_drop,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const SouthlandWaterSoaFormPage(),
                ),
              );
            },
          ),
          _PdfServiceTile(
            title: 'Philam Electricity & Water SOA',
            subtitle: 'Generate electricity & water statement of account',
            icon: Icons.flash_on,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const PhilamSoaFormPage(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PdfServiceTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const _PdfServiceTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

class _PlaceholderPage extends StatelessWidget {
  final String title;

  const _PlaceholderPage({required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
      ),
      body: Center(
        child: Text(
          '$title form goes here',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
    );
  }
}
