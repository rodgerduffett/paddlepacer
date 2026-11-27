import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../race/run_history.dart';
import '../race/run_share.dart';
import 'share_card.dart';

/// Shows the share image for one or more sets, with buttons to share it
/// (quick review in a chat) or the raw data files (for analysis).
class SharePreviewPage extends StatefulWidget {
  final List<List<RunSummary>> sets;

  const SharePreviewPage({super.key, required this.sets});

  @override
  State<SharePreviewPage> createState() => _SharePreviewPageState();
}

class _SharePreviewPageState extends State<SharePreviewPage> {
  final _cardKey = GlobalKey();
  bool _busy = false;

  List<RunSummary> get _allRuns => [for (final s in widget.sets) ...s];

  /// Renders the card to a PNG about 1080 px wide.
  Future<File> _renderPng() async {
    final boundary =
        _cardKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1080 / ShareCard.width);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = await getTemporaryDirectory();
    final first = widget.sets.first.first.startTime;
    final stamp =
        '${first.year}${first.month.toString().padLeft(2, '0')}'
        '${first.day.toString().padLeft(2, '0')}_'
        '${first.hour.toString().padLeft(2, '0')}'
        '${first.minute.toString().padLeft(2, '0')}';
    final file = File('${dir.path}/paddlepacer_$stamp.png');
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    return file;
  }

  Future<void> _shareImage() async {
    setState(() => _busy = true);
    try {
      final png = await _renderPng();
      final f = widget.sets.first.first;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(png.path, mimeType: 'image/png')],
          text: 'PaddlePacer · ${f.distanceM.round()} m session',
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareData() => shareRuns(_allRuns);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Share')),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: FittedBox(
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    elevation: 3,
                    child: RepaintBoundary(
                      key: _cardKey,
                      child: ShareCard(sets: widget.sets),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton.icon(
                    onPressed: _busy ? null : _shareImage,
                    icon: const Icon(Icons.image),
                    label: const Text('Share image'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _shareData,
                    icon: const Icon(Icons.description),
                    label: const Text('Share data files (for analysis)'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
