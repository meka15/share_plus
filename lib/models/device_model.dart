class WifiDevice {
  final String name;
  final String macAddress;
  final bool isGroupOwner;
  final int port;
  String? ipAddress;

  WifiDevice({
    required this.name,
    required this.macAddress,
    this.isGroupOwner = false,
    this.port = 8888,
    this.ipAddress,
  });

  factory WifiDevice.fromMap(Map<dynamic, dynamic> map) {
    return WifiDevice(
      name: map['deviceName'] ?? 'Unknown',
      macAddress: map['macAddress'] ?? '',
      isGroupOwner: map['isGroupOwner'] ?? false,
      port: map['port'] ?? 8888,
    );
  }
}

enum ConnectionStatus {
  disconnected,
  discovering,
  connecting,
  connected,
  error,
}

enum TransferStatus { idle, transferring, completed, failed }

class TransferProgress {
  final String fileName;
  final int totalBytes;
  final int transferredBytes;
  final TransferStatus status;

  TransferProgress({
    required this.fileName,
    required this.totalBytes,
    required this.transferredBytes,
    required this.status,
  });

  double get progress => totalBytes > 0 ? transferredBytes / totalBytes : 0;
}
