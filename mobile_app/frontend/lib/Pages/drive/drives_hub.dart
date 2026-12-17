import 'package:flutter/material.dart';
import 'package:vehnway/Pages/drive/drive_analyze_page.dart';
import 'package:vehnway/Pages/insights/insights_page.dart';
import 'package:vehnway/Pages/insights/insights_widgets.dart';

enum DrivesView { trips, insights }

/// The Drives tab: your trips, and Insights on them, behind one toggle.
class DrivesHub extends StatefulWidget {
  const DrivesHub({super.key, required this.tripsKey});
  final GlobalKey<DriveAnalyzePageState> tripsKey;

  @override
  State<DrivesHub> createState() => DrivesHubState();
}

class DrivesHubState extends State<DrivesHub> {
  DrivesView _view = DrivesView.trips;

  /// The filter button in the bar: always about trips.
  void showFilter() {
    if (_view != DrivesView.trips) {
      setState(() => _view = DrivesView.trips);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => widget.tripsKey.currentState?.showFilterSheet(),
      );
    } else {
      widget.tripsKey.currentState?.showFilterSheet();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: PillSelector<DrivesView>(
            options: const [
              (DrivesView.trips, 'Trips'),
              (DrivesView.insights, 'Insights'),
            ],
            selected: _view,
            onChanged: (v) => setState(() => _view = v),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _view.index,
            children: [
              DriveAnalyzePage(key: widget.tripsKey),
              const InsightsPage(),
            ],
          ),
        ),
      ],
    );
  }
}
