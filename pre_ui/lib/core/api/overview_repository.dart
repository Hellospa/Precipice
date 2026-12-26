import 'package:share/share.dart';

import '../models/overview_stats.dart';
import 'api_client.dart';

/// `/api/overview` 的客户端。
class OverviewRepository {
  OverviewRepository({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  /// 服务端地址（`host:port`），仪表盘健康条用来展示/复制。
  String get address => _client.address;

  Future<OverviewStats> stats() async {
    final response = await _client.post(WireEndpoint.overview, {
      WireKey.command: WireCommand.overviewStats,
    }, authorize: true);
    final data = response.unwrapEnvelope() as Map<String, dynamic>;
    return OverviewStats.fromJson(data);
  }
}
