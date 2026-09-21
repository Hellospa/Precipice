import 'package:flutter/material.dart';
import 'package:dotted_border/dotted_border.dart';
import 'package:pre_ui/l10n/app_localizations.dart';
import 'dart:ui' as ui;

class DropOverlay extends StatefulWidget {
  const DropOverlay({super.key});

  @override
  _DropOverlayState createState() => _DropOverlayState();
}

class _DropOverlayState extends State<DropOverlay> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      setState(() {
        _visible = true;
      });
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AnimatedOpacity(
      opacity: _visible ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
      child: Stack(
        children: [
          SizedBox.expand(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 5.0, sigmaY: 5.0),
              child: Container(color: Colors.white60),
            ),
          ),
          SizedBox.expand(
            child: IgnorePointer(
              child: DottedBorder(
                options: RoundedRectDottedBorderOptions(
                  borderPadding: EdgeInsets.all(64),
                  padding: EdgeInsets.all(32),
                  radius: Radius.circular(32),
                  color: Color.fromARGB(255, 180, 201, 232),
                  strokeWidth: 4.0,
                  strokeCap: StrokeCap.round,
                  dashPattern: [10, 8],
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 10,
                    children: [
                      Image.asset(
                        'assets/images/manager/upload_file.png',
                        scale: 1.2,
                      ),
                      Text(
                        l10n.dropOverlayTitle,
                        style: TextStyle(
                          fontSize: 24,
                          color: const Color.fromARGB(255, 39, 55, 63),
                        ),
                      ),
                      Text(
                        l10n.dropOverlayHint,
                        style: TextStyle(
                          fontSize: 14,
                          color: const Color.fromARGB(255, 109, 134, 148),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
