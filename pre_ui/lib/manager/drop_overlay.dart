import 'package:flutter/material.dart';
import 'package:dotted_border/dotted_border.dart';
import 'dart:ui' as ui;

class DropOverlay extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Stack(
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
                      'Drag and drop a file here',
                      style: TextStyle(
                        fontSize: 24,
                        color: const Color.fromARGB(255, 39, 55, 63),
                      ),
                    ),
                    Text(
                      'Upload any file type here. More than 100MB files are not supported.',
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
    );
  }
}
