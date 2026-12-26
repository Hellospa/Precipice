import 'package:share/share.dart';

import '../models/download_stats.dart';
import 'api_client.dart';

/// `/api/downloads` 的客户端：只取下载活动与汇总，不扫版本库。
class DownloadRepository {
  DownloadRepository({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  Future<DownloadStats> state() async {
    final response = await _client.post(WireEndpoint.downloads, {
      WireKey.command: WireCommand.downloadsActive,
    }, authorize: true);
    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return DownloadStats.fromJson(data);
  }
}
