import 'package:flutter/material.dart';

import '../../core/library/media_library.dart';
import '../../core/queue/job_queue.dart';
import '../compress/compress_screen.dart';
import '../convert/convert_screen.dart';
import '../crop_resize/crop_resize_screen.dart';
import '../merge/merge_screen.dart';
import '../trim/trim_screen.dart';

/// One window, a few tools: a side rail switches between them.
///
/// Convert/Compress/Crop/Trim share one file library and one job queue,
/// so a file dropped once can be queued through more than one of them
/// without dropping it again, and all their jobs run through a single
/// Start. Merge shares the same library (it can pull in the current
/// selection, off by default) but keeps its own queue -- it merges an
/// ordered set into one output, which doesn't fit "apply an action to a
/// file" the same way as the other four.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  final _library = MediaLibrary();
  final _queue = JobQueue();

  @override
  Widget build(BuildContext context) {
    final screens = [
      ConvertScreen(library: _library, queue: _queue),
      CompressScreen(library: _library, queue: _queue),
      CropResizeScreen(library: _library, queue: _queue),
      TrimScreen(library: _library, queue: _queue),
      MergeScreen(library: _library),
    ];

    return Scaffold(
      body: Row(
        children: [
          _SideRail(
            selectedIndex: _selectedIndex,
            onSelected: (i) => setState(() => _selectedIndex = i),
            items: const [
              _SideRailItem(Icons.swap_horiz, 'Convert'),
              _SideRailItem(Icons.compress, 'Compress'),
              _SideRailItem(Icons.crop, 'Crop'),
              _SideRailItem(Icons.content_cut, 'Trim'),
              _SideRailItem(Icons.merge_type, 'Merge'),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            // IndexedStack keeps every screen's State alive when
            // switching tabs, instead of disposing and recreating it.
            child: IndexedStack(
              index: _selectedIndex,
              children: screens,
            ),
          ),
        ],
      ),
    );
  }
}

class _SideRailItem {
  final IconData icon;
  final String label;

  const _SideRailItem(this.icon, this.label);
}

/// A simple vertical nav list with an explicit, equal gap between every
/// item, top-aligned -- unlike [NavigationRail], whose own spacing isn't
/// guaranteed to be even once more destinations are added than its
/// default layout was sized for.
class _SideRail extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<_SideRailItem> items;

  const _SideRail({
    required this.selectedIndex,
    required this.onSelected,
    required this.items,
  });

  static const _itemGap = 12.0;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: 88,
      color: colorScheme.surface,
      child: Column(
        children: [
          const SizedBox(height: _itemGap),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: _itemGap),
            _buildItem(context, i, items[i], colorScheme),
          ],
        ],
      ),
    );
  }

  Widget _buildItem(
    BuildContext context,
    int index,
    _SideRailItem item,
    ColorScheme colorScheme,
  ) {
    final selected = index == selectedIndex;
    return InkWell(
      onTap: () => onSelected(index),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? colorScheme.secondaryContainer : null,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                item.icon,
                color: selected
                    ? colorScheme.onSecondaryContainer
                    : colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              item.label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: selected
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
