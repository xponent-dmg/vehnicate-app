import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:vehnway/Widgets/brand/brand.dart';
import 'package:vehnway/Widgets/custom_snackbar.dart';
import 'package:vehnway/core/constants/app_gradients.dart';
import 'package:vehnway/utils/app_logger.dart';

/// Drive Wrapped cards to swipe through and share as pictures.
class WrappedPage extends StatefulWidget {
  const WrappedPage({super.key, required this.cards, this.onStartDrive});

  /// Each builds a card, given how far it has played in, from 0 to 1.
  final List<Widget Function(double progress)> cards;

  /// For a card that asks for a drive: shown as a button instead of Share.
  final VoidCallback? onStartDrive;

  @override
  State<WrappedPage> createState() => _WrappedPageState();
}

class _WrappedPageState extends State<WrappedPage>
    with SingleTickerProviderStateMixin {
  final _pages = PageController(viewportFraction: 0.86);
  late final _play = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  late final _keys = [for (final _ in widget.cards) GlobalKey()];
  int _current = 0;
  bool _sharing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_play.isAnimating && _play.value == 0) _replay();
  }

  @override
  void dispose() {
    _pages.dispose();
    _play.dispose();
    super.dispose();
  }

  void _replay() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _play.value = 1;
    } else {
      _play.forward(from: 0);
    }
  }

  Future<void> _share(BuildContext button) async {
    final box = button.findRenderObject() as RenderBox?;
    final from = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    setState(() => _sharing = true);
    try {
      // The picture shows the finished card, even if it was still playing.
      _play.value = 1;
      await WidgetsBinding.instance.endOfFrame;
      final card =
          _keys[_current].currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      final image = await card.toImage(pixelRatio: 3);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/drive-wrapped.png');
      await file.writeAsBytes(png!.buffer.asUint8List(), flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          sharePositionOrigin: from,
        ),
      );
    } catch (e, stack) {
      AppLogger.error('Could not share the card', e, stack);
      if (mounted) {
        CustomSnackBar.showError(context, "Couldn't make the picture");
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.darkBackground,
    body: BrandBackground(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 20, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.arrow_back_rounded, color: AppColors.text),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Drive Wrapped',
                      style: BrandText.display(size: 24),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: widget.cards.length,
                onPageChanged: (page) {
                  setState(() => _current = page);
                  _replay();
                },
                itemBuilder:
                    (context, i) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      child: FittedBox(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(28),
                          // Inside the rounding, so the picture has square
                          // corners and fills a story.
                          child: RepaintBoundary(
                            key: _keys[i],
                            child: AnimatedBuilder(
                              animation: _play,
                              builder:
                                  (context, _) => widget.cards[i](
                                    i == _current ? _play.value : 0,
                                  ),
                            ),
                          ),
                        ),
                      ),
                    ),
              ),
            ),
            if (widget.cards.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < widget.cards.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _current ? 18 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color:
                              i == _current
                                  ? AppColors.heroTeal
                                  : AppColors.borderStrong,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
              child:
                  widget.onStartDrive != null
                      ? BrandButton(
                        label: 'Start a drive',
                        icon: Icons.play_arrow_rounded,
                        onPressed: widget.onStartDrive,
                      )
                      : Builder(
                        builder:
                            (button) => BrandButton(
                              label: 'Share',
                              icon: Icons.ios_share_rounded,
                              loading: _sharing,
                              onPressed: () => _share(button),
                            ),
                      ),
            ),
          ],
        ),
      ),
    ),
  );
}
