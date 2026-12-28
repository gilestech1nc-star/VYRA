import 'package:flutter/material.dart';

class DiscoverScreen extends StatelessWidget {
  const DiscoverScreen({super.key});

  static const _topics = [
    ('Creative', Icons.palette_outlined),
    ('Technology', Icons.memory_rounded),
    ('Learning', Icons.lightbulb_outline_rounded),
    ('Culture', Icons.public_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 120),
      children: [
        Text('Discover something new.',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w900, letterSpacing: -1,
                )),
        const SizedBox(height: 8),
        Text('Ideas, creators and stories worth exploring.',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 15)),
        const SizedBox(height: 22),
        const TextField(
          decoration: InputDecoration(
            hintText: 'Search creators and topics',
            prefixIcon: Icon(Icons.search_rounded),
          ),
        ),
        const SizedBox(height: 26),
        Text('Explore topics',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: _topics.map((topic) => Chip(
            avatar: Icon(topic.$2, size: 18),
            label: Text(topic.$1),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
            side: BorderSide(color: colors.outlineVariant.withValues(alpha: .4)),
            backgroundColor: colors.surface.withValues(alpha: .8),
          )).toList(),
        ),
        const SizedBox(height: 28),
        Text('Creator spotlight',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(22),
          height: 220,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2169F5), Color(0xFF7825E8), Color(0xFFEF329B)],
            ),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(Icons.play_circle_outline_rounded, color: Colors.white, size: 34),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your next favourite creator is out there.',
                      style: TextStyle(color: Colors.white, fontSize: 22, height: 1.15, fontWeight: FontWeight.w900)),
                  SizedBox(height: 8),
                  Text('Discover fresh perspectives from the VYRA community.',
                      style: TextStyle(color: Colors.white70)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
