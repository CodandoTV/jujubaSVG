import 'package:flutter/material.dart';
import 'package:jujuba_svg/core/commander/command.dart';
import 'package:jujuba_svg/core/commander/jujuba_commander.dart';
import 'package:jujuba_svg/core/jujuba_widget.dart';
import 'package:jujuba_svg/core/page_load_failure.dart';
import 'package:jujuba_svg/model/node_info.dart';
import 'package:sampleapp/components/random_colors_generator.dart';
import 'package:sampleapp/components/bottom_sheet_elements_generator.dart';
import 'package:jujuba_svg/util/asset_helper.dart';
import 'package:sampleapp/widgets/bottom_sheet_ui_model.dart';
import 'package:sampleapp/widgets/commands_bottom_sheet_widget.dart';

class SampleApp extends StatefulWidget {
  final JujubaCommander commander = JujubaCommander();

  SampleApp({super.key});

  @override
  State<SampleApp> createState() => _SampleAppState();
}

class _SampleAppState extends State<SampleApp> {
  String? _svgText;
  Object? _loadError;
  bool _isPageReady = false;
  PageLoadFailure? _pageFailure;

  /// Bumped by a retry, so the widget is remounted with a fresh WebView.
  int _renderAttempt = 0;

  List<BottomSheetUiModel> bottomSheetUiModels = [];

  @override
  void initState() {
    super.initState();

    _loadSvgSample();
  }

  Future<void> _loadSvgSample() async {
    try {
      final brazilSvgText =
          await AssetHelper.loadAssetContent('svg/brazil.svg');

      if (!mounted) return;
      setState(() {
        _svgText = brazilSvgText;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Todo list',
      home: Scaffold(
        bottomSheet: CommandsBottomSheetWidget(
          uiModels: bottomSheetUiModels,
          onSelectCommand: (uiModel) => _onTriggerCommand(uiModel),
        ),
        body: Center(
          child: _buildSvgContent(),
        ),
      ),
    );
  }

  Widget _buildSvgContent() {
    final loadError = _loadError;
    if (loadError != null) {
      return _ErrorSurface(
        title: 'Could not load the sample SVG',
        message: '$loadError',
        onRetry: _retryLoadSvg,
      );
    }

    final svgText = _svgText;
    if (svgText == null) {
      return const _LoadingIndicator(label: 'Loading SVG…');
    }

    final pageFailure = _pageFailure;
    return Stack(
      children: [
        JujubaSVGWidget(
          key: ValueKey(_renderAttempt),
          commander: widget.commander,
          svgText: svgText,
          onElementClick: (nodeInfo) => {_updateSelectedNode(nodeInfo)},
          onPageReady: _onPageReady,
          onPageError: _onPageError,
        ),
        if (pageFailure != null)
          Positioned.fill(
            child: _ErrorSurface(
              title: 'Could not render the SVG',
              message: _describeFailure(pageFailure),
              detail: pageFailure.error?.toString(),
              onRetry: _retryRender,
            ),
          )
        else if (!_isPageReady)
          const Positioned.fill(
            // The WebView paints its own blank surface until the SVG is ready,
            // so this covers it instead of letting the screen look stuck.
            child: IgnorePointer(
              child: _LoadingIndicator(label: 'Rendering SVG…'),
            ),
          ),
      ],
    );
  }

  void _onPageReady() {
    if (!mounted) return;
    setState(() {
      _isPageReady = true;
      _pageFailure = null;
    });
  }

  void _onPageError(PageLoadFailure failure) {
    if (!mounted) return;
    setState(() {
      _isPageReady = false;
      _pageFailure = failure;
    });
  }

  /// Remounts the widget, which recreates its WebView controller and reloads
  /// the document, so a stuck WebView gets a clean start.
  void _retryRender() {
    setState(() {
      _isPageReady = false;
      _pageFailure = null;
      _renderAttempt++;
    });
  }

  Future<void> _retryLoadSvg() async {
    setState(() {
      _loadError = null;
      _pageFailure = null;
      _isPageReady = false;
      _svgText = null;
    });
    await _loadSvgSample();
  }

  String _describeFailure(PageLoadFailure failure) => switch (failure.reason) {
        PageLoadFailureReason.loadFailed =>
          'The SVG document could not be loaded into the WebView.',
        PageLoadFailureReason.timedOut =>
          'The SVG document did not finish rendering in time.',
      };

  _updateSelectedNode(NodeInfo nodeInfo) {
    setState(() {
      bottomSheetUiModels = BottomSheetElementsGenerator.generate(nodeInfo);
    });
  }

  _onTriggerCommand(CommandUiModel uiModel) {
    final randomColorInHex = RandomColorsGenerator.getRandomRainbowColor();

    switch (uiModel.type) {
      case CommandType.changeElementBackgroundColor:
        widget.commander.execute(
          UpdateBackgroundColor(
            id: uiModel.nodeId,
            colorHex: randomColorInHex,
          ),
        );
        break;
      case CommandType.changeRootBackgroundColor:
        widget.commander.execute(
          UpdateRootBackgroundColor(colorInHex: randomColorInHex),
        );
        break;
      case CommandType.addRoundedImage:
        widget.commander.execute(
          AddRoundedImage(
            elementId: uiModel.nodeId,
            imageId: 'nasa',
            imageUrl: 'https://i.imgur.com/LQIsf.jpeg',
            widthInPx: 100,
            heightInPx: 100,
            elementPosition: uiModel.elementPosition,
          ),
        );
        break;
      case CommandType.removeElement:
        widget.commander.execute(
          RemoveNode(
            id: uiModel.nodeId,
          ),
        );
        break;
      case CommandType.customCommand:
        widget.commander.execute(
          CustomCommand(
            jsCode: "updateBackgroundColor('${uiModel.nodeId}', '#000000');",
          ),
        );
        break;
    }
  }
}

/// A plain loading state: an opaque surface so the WebView's white background
/// never reads as a broken screen, with a spinner and what is being awaited.
class _LoadingIndicator extends StatelessWidget {
  const _LoadingIndicator({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(label),
          ],
        ),
      ),
    );
  }
}

/// An action-oriented error state, so a failure never leaves the screen on a
/// spinner that will not go away.
class _ErrorSurface extends StatelessWidget {
  const _ErrorSurface({
    required this.title,
    required this.message,
    required this.onRetry,
    this.detail,
  });

  final String title;
  final String message;
  final String? detail;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
              if (detail != null) ...[
                const SizedBox(height: 8),
                Text(
                  detail!,
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onRetry,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
