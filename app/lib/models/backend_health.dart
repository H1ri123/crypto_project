class BackendHealth {
  const BackendHealth({
    required this.status,
    required this.cachedPairs,
    required this.wsConnected,
    required this.connectedClients,
  });

  final String status;
  final int cachedPairs;
  final bool wsConnected;
  final int connectedClients;

  bool get isHealthy => status.toLowerCase() == 'ok';

  static BackendHealth? tryFromJson(dynamic json) {
    if (json is! Map) return null;
    final map = json is Map<String, dynamic>
        ? json
        : Map<String, dynamic>.from(json);
    final rawStatus = map['status'];
    if (rawStatus is! String || rawStatus.trim().isEmpty) {
      return null;
    }

    return BackendHealth(
      status: rawStatus.trim(),
      cachedPairs: _parseInt(map['cachedPairs']) ?? 0,
      wsConnected: map['wsConnected'] == true,
      connectedClients: _parseInt(map['connectedClients']) ?? 0,
    );
  }

  Map<String, dynamic> toDisplayMap() => {
    'status': status,
    'cached_pairs': cachedPairs,
    'ws_connected': wsConnected,
    'connected_clients': connectedClients,
  };

  static int? _parseInt(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }
}
