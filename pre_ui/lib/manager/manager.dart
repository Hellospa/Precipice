import 'package:flutter/material.dart';
import 'package:pre_ui/manager/file_manager.dart';
import 'package:pre_ui/manager/version_view.dart';
import 'package:pre_ui/utils/server.dart';

class Manager extends StatefulWidget {
  const Manager({super.key});
  @override
  _ManagerState createState() => _ManagerState();
}

class _ManagerState extends State<Manager> {
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        FileManager(),
        Container(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              children: [
                Row(
                  children: [
                    Text('Version View'),
                    IconButton(
                      icon: Icon(Icons.refresh_rounded),
                      onPressed: () {},
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

Widget _getVersionViewWindow() {
  return Container(
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Column(
        children: [
          Row(
            children: [
              Text('Version View'),
              IconButton(icon: Icon(Icons.refresh_rounded), onPressed: () {}),
            ],
          ),
        ],
      ),
    ),
  );
}
