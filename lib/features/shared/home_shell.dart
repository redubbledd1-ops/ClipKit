import 'package:flutter/material.dart';

import '../compress/compress_screen.dart';
import '../convert/convert_screen.dart';
import '../crop_resize/crop_resize_screen.dart';
import '../merge/merge_screen.dart';

/// One window, a few tools: a side rail switches between them.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  static const _screens = [
    ConvertScreen(),
    CompressScreen(),
    CropResizeScreen(),
    MergeScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (i) => setState(() => _selectedIndex = i),
            labelType: NavigationRailLabelType.all,
            destinations: const [
              NavigationRailDestination(
                icon: Icon(Icons.swap_horiz),
                label: Text('Convert'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.compress),
                label: Text('Compress'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.crop),
                label: Text('Crop'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.merge_type),
                label: Text('Merge'),
              ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            // IndexedStack keeps every screen's State alive (and with it
            // each tool's own job queue) when switching tabs, instead of
            // disposing and recreating it.
            child: IndexedStack(
              index: _selectedIndex,
              children: _screens,
            ),
          ),
        ],
      ),
    );
  }
}
