import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:pre_ui/manager/file_manager.dart';
import 'package:pre_ui/manager/version_view.dart';
import 'package:pre_ui/manager/manager_background.dart';
import 'package:pre_ui/utils/server.dart';
import 'package:share/version_data.dart';

class Manager extends StatefulWidget {
  const Manager({super.key});
  @override
  _ManagerState createState() => _ManagerState();
}

class _ManagerState extends State<Manager> {
  List<VersionData> fetchedVersions = [];
  void fetchVersions() async {
    final response = await postData('api/version', {'command': 'list'}, false);

    if (response != null && response.statusCode == 200) {
      final List<dynamic> jsonData = jsonDecode(response.body);
      setState(() {
        fetchedVersions = VersionData.fromJson(jsonData);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ManagerBackground(),
        Row(
          children: [
            Expanded(flex: 5, child: FileManager()),
            Expanded(
              flex: 2,
              child: Container(
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Text('Version View'),
                          IconButton(
                            icon: Icon(Icons.refresh_rounded),
                            onPressed: () {
                              fetchVersions();
                            },
                          ),
                        ],
                      ),
                      Expanded(child: VersionView(versions: fetchedVersions)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
