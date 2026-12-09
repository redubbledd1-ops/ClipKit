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
                icon: Icon(Icons.content_cut),
                label: Text('Trim'),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.merge_type),
                label: Text('Merge'),
              ),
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
