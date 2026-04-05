import 'package:flutter/foundation.dart';
import '../models/device_model.dart';
import '../services/wifi_direct_service.dart';

class AppProvider extends ChangeNotifier {
  final WifiDirectService _wifiService = WifiDirectService();

  List<WifiDevice> _devices = [];
  ConnectionStatus _connectionStatus = ConnectionStatus.disconnected;
  TransferProgress? _currentTransfer;
  bool _isHotspotMode = false;
  String _hotspotSsid = '';
  String _hotspotPassword = '';
  String _serverIp = '';

  List<WifiDevice> get devices => _devices;
  ConnectionStatus get connectionStatus => _connectionStatus;
  TransferProgress? get currentTransfer => _currentTransfer;
  bool get isHotspotMode => _isHotspotMode;
  String get hotspotSsid => _hotspotSsid;
  String get hotspotPassword => _hotspotPassword;
  String get serverIp => _serverIp;

  AppProvider() {
    _initStreams();
  }

  void _initStreams() {
    _wifiService.devicesStream.listen((devices) {
      _devices = devices;
      notifyListeners();
    });

    _wifiService.connectionStream.listen((status) {
      _connectionStatus = status;
      notifyListeners();
    });

    _wifiService.transferStream.listen((transfer) {
      _currentTransfer = transfer;
      notifyListeners();
    });
  }

  Future<void> initialize() async {
    await _wifiService.initialize();
  }

  Future<void> startDiscovery() async {
    await _wifiService.startDiscovery();
  }

  Future<void> stopDiscovery() async {
    await _wifiService.stopDiscovery();
  }

  Future<bool> connectToDevice(WifiDevice device) async {
    return await _wifiService.connectToDevice(device);
  }

  Future<void> disconnect() async {
    await _wifiService.disconnect();
  }

  Future<bool> startServer() async {
    final success = await _wifiService.startServer();
    if (success) {
      _serverIp = '192.168.49.1';
    }
    return success;
  }

  Future<bool> sendFile(dynamic file, String targetIp, int port) async {
    return await _wifiService.sendFile(file, targetIp, port);
  }

  Future<void> enableHotspot(String ssid, String password) async {
    _isHotspotMode = true;
    _hotspotSsid = ssid;
    _hotspotPassword = password;
    _serverIp = '192.168.43.1';
    notifyListeners();
  }

  Future<void> disableHotspot() async {
    _isHotspotMode = false;
    _hotspotSsid = '';
    _hotspotPassword = '';
    _serverIp = '';
    notifyListeners();
  }

  @override
  void dispose() {
    _wifiService.dispose();
    super.dispose();
  }
}
